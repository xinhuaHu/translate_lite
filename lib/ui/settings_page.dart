import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../app/app_host.dart';
import '../app/hotkey_spec.dart';
import '../translate/ai_presets.dart';
import '../translate/languages.dart';
import 'app_widgets.dart';

/// 设置面板：通用、快捷键、各 provider 的 apiKey 等。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.host});

  final AppHost host;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _proxy = TextEditingController();
  String _targetLanguage = 'zh-CN';
  String _aiPresetId = 'custom';
  String _alternateLanguage = 'en';
  final Map<String, Map<String, TextEditingController>> _fields =
      <String, Map<String, TextEditingController>>{};
  final Set<String> _revealed = <String>{};
  bool _autoSwitch = true;
  bool _saving = false;
  /// 正在录制哪个快捷键：null 表示没在录。
  String? _recording;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final config = widget.host.config;
    _proxy.text = config.proxyUrl ?? '';
    _targetLanguage = config.targetLanguage;
    _alternateLanguage = config.alternateLanguage;
    final aiBaseUrl = config.providerConfigs['ai']?['baseUrl'] ?? '';
    _aiPresetId = presetForBaseUrl(aiBaseUrl)?.id ?? 'custom';
    _autoSwitch = config.autoSwitchLanguage;
    for (final provider in widget.host.registry.all) {
      if (provider.configFields.isEmpty) continue;
      final saved = config.providerConfigs[provider.id] ?? const <String, String>{};
      _fields[provider.id] = <String, TextEditingController>{
        for (final field in provider.configFields)
          field.key: TextEditingController(text: saved[field.key] ?? ''),
      };
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _proxy.dispose();
    for (final group in _fields.values) {
      for (final controller in group.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _closeOrBack() async {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    await windowManager.hide();
  }

  Future<void> _startRecording(String target) async {
    // 录制期间先注销，否则按到旧组合键会顺手触发一次翻译
    await widget.host.suspendHotkeys();
    setState(() => _recording = target);
  }

  Future<void> _cancelRecording() async {
    setState(() => _recording = null);
    await widget.host.registerHotKeys();
  }

  Future<void> _onHotKeyRecorded(HotKey hotKey) async {
    final target = _recording;
    setState(() => _recording = null);
    await widget.host.updateHotkey(
      HotkeySpec.fromHotKey(hotKey).label,
      ocr: target == 'ocr',
    );
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    for (final entry in _fields.entries) {
      await widget.host.saveProviderConfig(entry.key, <String, String>{
        for (final item in entry.value.entries) item.key: item.value.text.trim(),
      });
    }
    await widget.host.saveSettings(
      targetLanguage: _targetLanguage,
      proxyUrl: _proxy.text.trim(),
      autoSwitchLanguage: _autoSwitch,
      alternateLanguage: _alternateLanguage,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('设置已保存'), duration: Duration(seconds: 1)),
    );
  }

  /// 选预设就把 baseUrl / model 填进去，剩下的用户自己改 key。
  void _applyAiPreset(String presetId) {
    final preset = presetById(presetId);
    setState(() {
      _aiPresetId = presetId;
      if (preset == null || preset.baseUrl.isEmpty) return;
      _fields['ai']?['baseUrl']?.text = preset.baseUrl;
      _fields['ai']?['model']?.text = preset.model;
    });
  }

  /// 一行快捷键：标签 + 当前组合 + 修改按钮。
  Widget _hotkeyRow({
    required String label,
    required ValueListenable<String> listenable,
    required VoidCallback onEdit,
    double bottomGap = 12,
  }) {
    final theme = Theme.of(context);
    return LabeledField(
      label: label,
      bottomGap: bottomGap,
      trailing: OutlinedButton(
        onPressed: onEdit,
        style: smallOutlinedButton(),
        child: const Text('修改'),
      ),
      child: ValueListenableBuilder<String>(
        valueListenable: listenable,
        builder: (context, value, _) => FilledBox(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text(value, style: theme.textTheme.bodyMedium),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final providers = widget.host.registry.all
        .where((provider) => provider.configFields.isNotEmpty)
        .toList(growable: false);

    return Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              children: <Widget>[
                PageHeader(
                  leading: IconAction(
                    icon: Icons.arrow_back,
                    tooltip: '返回',
                    onTap: _closeOrBack,
                  ),
                  title: '设置',
                  actions: <Widget>[
                    TextButton(
                      onPressed: _saving ? null : _save,
                      style: smallTextButton(),
                      child: const Text('保存'),
                    ),
                    IconAction(
                      icon: Icons.close,
                      tooltip: '隐藏到托盘（Esc）',
                      onTap: () => windowManager.hide(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.only(bottom: 14),
                    children: <Widget>[
                      SectionCard(
                        title: '通用',
                        children: <Widget>[
                          LabeledField(
                            label: '默认目标语言',
                            child: Container(
                              decoration: boxDecoration(scheme),
                              child: CompactSelect<String>(
                                value: _targetLanguage,
                                items: kLanguages.map((l) => l.code).toList(),
                                labelOf: languageLabel,
                                onSelected: (value) =>
                                    setState(() => _targetLanguage = value),
                              ),
                            ),
                          ),
                          LabeledField(
                            label: '网络代理（留空为直连）',
                            child: TextField(
                              controller: _proxy,
                              style: theme.textTheme.bodyMedium,
                              decoration: filledInput(scheme, hint: 'http://127.0.0.1:7897'),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      const Text(
                                        '自动换向翻译',
                                        style: TextStyle(fontSize: 13),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '源语言与目标语言相同时换到备用语言',
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Transform.scale(
                                  scale: 0.7,
                                  child: Switch(
                                    value: _autoSwitch,
                                    onChanged: (value) => setState(() => _autoSwitch = value),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          LabeledField(
                            label: '备用语言（命中目标语言时使用）',
                            child: Container(
                              decoration: boxDecoration(scheme),
                              child: CompactSelect<String>(
                                value: _alternateLanguage,
                                items: kLanguages.map((l) => l.code).toList(),
                                labelOf: languageLabel,
                                onSelected: (value) =>
                                    setState(() => _alternateLanguage = value),
                              ),
                            ),
                          ),
                        ],
                      ),
                      SectionCard(
                        title: '快捷键',
                        children: <Widget>[
                          if (_recording != null) ...<Widget>[
                            Text(
                              _recording == 'ocr' ? '按下截图翻译的组合键' : '按下划词翻译的组合键',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            HotKeyRecorder(
                              initalHotKey: widget.host.currentHotKey(ocr: _recording == 'ocr'),
                              onHotKeyRecorded: _onHotKeyRecorded,
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: _cancelRecording,
                                style: smallTextButton(),
                                child: const Text('取消'),
                              ),
                            ),
                          ] else ...<Widget>[
                            _hotkeyRow(
                              label: '划词翻译',
                              listenable: widget.host.hotkeyLabel,
                              onEdit: () => _startRecording('selection'),
                            ),
                            _hotkeyRow(
                              label: '截图翻译',
                              listenable: widget.host.ocrHotkeyLabel,
                              onEdit: () => _startRecording('ocr'),
                              bottomGap: 0,
                            ),
                          ],
                        ],
                      ),
                      for (final provider in providers)
                        SectionCard(
                          title: '${provider.displayName}（${provider.id}）'
                              '${widget.host.providerNeedsConfig(provider.id) ? ' · 未配置' : ''}',
                          children: <Widget>[
                            if (provider.id == 'ai')
                              LabeledField(
                                label: '服务商预设',
                                child: Container(
                                  decoration: boxDecoration(scheme),
                                  child: CompactSelect<String>(
                                    value: _aiPresetId,
                                    items: kAiPresets.map((p) => p.id).toList(),
                                    labelOf: (id) => presetById(id)?.label ?? id,
                                    onSelected: _applyAiPreset,
                                  ),
                                ),
                              ),
                            for (final field in provider.configFields)
                              LabeledField(
                                label: field.label,
                                child: TextField(
                                  controller: _fields[provider.id]?[field.key],
                                  style: theme.textTheme.bodyMedium,
                                  obscureText: field.secret &&
                                      !_revealed.contains('${provider.id}.${field.key}'),
                                  decoration: filledInput(
                                    scheme,
                                    hint: field.hint,
                                    suffixIcon: field.secret
                                        ? IconButton(
                                            iconSize: 18,
                                            icon: Icon(
                                              _revealed.contains('${provider.id}.${field.key}')
                                                  ? Icons.visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                            ),
                                            onPressed: () => setState(() {
                                              final id = '${provider.id}.${field.key}';
                                              if (!_revealed.remove(id)) _revealed.add(id);
                                            }),
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      SectionCard(
                        title: '配置文件',
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  widget.host.config.file.path,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () => widget.host.revealConfigFile(),
                                icon: const Icon(Icons.folder_open, size: 15),
                                label: const Text('打开配置'),
                                style: smallOutlinedButton(),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton.icon(
                                onPressed: () => widget.host.revealLogFile(),
                                icon: const Icon(Icons.receipt_long, size: 15),
                                label: const Text('打开日志'),
                                style: smallOutlinedButton(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
    );
  }
}
