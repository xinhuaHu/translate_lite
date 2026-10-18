import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../app/app_host.dart';
import 'app_widgets.dart';
import 'language_bar.dart';
import 'settings_page.dart';

class TranslatePage extends StatefulWidget {
  const TranslatePage({super.key, required this.host});

  final AppHost host;

  @override
  State<TranslatePage> createState() => _TranslatePageState();
}

class _TranslatePageState extends State<TranslatePage> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _lastTranslated = '';
  bool _busy = false;
  bool _pinned = false;

  @override
  void initState() {
    super.initState();
    widget.host.input.addListener(_syncInput);
    widget.host.settingsRequested.addListener(_openSettingsFromHost);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.host.input.removeListener(_syncInput);
    widget.host.settingsRequested.removeListener(_openSettingsFromHost);
    _controller.dispose();
    super.dispose();
  }

  void _openSettingsFromHost() => unawaited(_openSettings());

  void _syncInput() {
    final value = widget.host.input.value;
    if (value == _controller.text) return;
    _controller
      ..text = value
      ..selection = TextSelection.collapsed(offset: value.length);

    if (widget.host.inputFromHost) {
      // 划词/截图已经由宿主翻译过了，别再触发一次
      widget.host.inputFromHost = false;
      _lastTranslated = value;
      _debounce?.cancel();
      return;
    }
    _scheduleTranslate();
  }

  /// 输入停顿后再翻，别每敲一个字就发请求。
  void _scheduleTranslate() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _translate);
  }

  Future<void> _translate() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _busy || text == _lastTranslated) return;

    if (widget.host.providerNeedsConfig(widget.host.selectedProviderId)) {
      widget.host.status.value =
          '${widget.host.selectedProviderId} 需要 API Key，请先配置';
      await _openSettings();
      return;
    }

    _lastTranslated = text;
    setState(() => _busy = true);
    await widget.host.translateText(text);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SettingsPage(host: widget.host)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _togglePin() async {
    final next = !_pinned;
    await windowManager.setAlwaysOnTop(next);
    if (mounted) setState(() => _pinned = next);
  }

  Future<void> _copy(String value, String label) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制$label'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            windowManager.hide(),
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _translate,
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            _translate,
      },
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PageHeader(
                leading: IconButton(
                  tooltip: _pinned ? '取消置顶' : '窗口置顶',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  icon: Icon(
                    Icons.push_pin_outlined,
                    color: _pinned
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  onPressed: _togglePin,
                ),
                actions: <Widget>[
                  IconAction(
                    icon: Icons.settings_outlined,
                    tooltip: '设置',
                    onTap: _openSettings,
                  ),
                  const SizedBox(width: 8),
                  IconAction(
                    icon: Icons.close,
                    tooltip: '隐藏到托盘（Esc）',
                    onTap: () => windowManager.hide(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FilledBox(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    TextField(
                      controller: _controller,
                      maxLines: 4,
                      minLines: 3,
                      onChanged: (_) => _scheduleTranslate(),
                      onSubmitted: (_) => _translate(),
                      style: theme.textTheme.bodyMedium,
                      decoration: borderlessInput(scheme, hint: '粘贴或输入要翻译的文本'),
                    ),
                    Row(
                      children: <Widget>[
                        IconAction(
                          icon: Icons.copy_rounded,
                          tooltip: '复制原文',
                          onTap: () => _copy(_controller.text.trim(), '原文'),
                        ),
                        IconAction(
                          icon: _busy
                              ? Icons.hourglass_top_rounded
                              : Icons.translate_rounded,
                          tooltip: '翻译（⌘↩）',
                          onTap: _busy ? null : _translate,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              LanguageBar(
                source: widget.host.sourceLanguage,
                target: widget.host.targetMode,
                onSourceChanged: (value) async {
                  await widget.host.setLanguages(source: value);
                  _lastTranslated = '';
                  if (mounted) setState(() {});
                },
                onTargetChanged: (value) async {
                  await widget.host.setLanguages(targetMode: value);
                  _lastTranslated = '';
                  if (mounted) setState(() {});
                },
                onSwap: () async {
                  await widget.host.swapLanguages();
                  _lastTranslated = '';
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<String?>(
                valueListenable: widget.host.hint,
                builder: (context, hint, _) => hint == null
                    ? const SizedBox.shrink()
                    : _HintCard(message: hint, onHowTo: _openSettings),
              ),
              Expanded(
                child: FilledBox(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: ValueListenableBuilder<String>(
                          valueListenable: widget.host.output,
                          builder: (context, value, _) => SingleChildScrollView(
                            child: SelectableText(
                              value.isEmpty ? '译文会出现在这里' : value,
                              style: value.isEmpty
                                  ? hintTextStyle(scheme)
                                  : theme.textTheme.bodyMedium,
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: <Widget>[
                          ValueListenableBuilder<String>(
                            valueListenable: widget.host.output,
                            builder: (context, value, _) => IconAction(
                              icon: Icons.description_outlined,
                              tooltip: '复制译文',
                              onTap: () => _copy(value, '译文'),
                            ),
                          ),
                          const Spacer(),
                          ValueListenableBuilder<String>(
                            valueListenable: widget.host.status,
                            builder: (context, value, _) => Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Text(
                                value,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _ProviderBar(
                options: widget.host.providerOptions,
                currentId: widget.host.selectedProviderId,
                aiEnabled: widget.host.aiEnabled,
                onAiToggle: (value) async {
                  await widget.host.setAiEnabled(value);
                  _lastTranslated = '';
                  if (mounted) setState(() {});
                },
                onSelected: (id) {
                  widget.host.selectedProviderId = id;
                  _lastTranslated = '';
                  setState(() {});
                  _translate();
                },
              ),
            ],
          ),
        ),
        backgroundColor: scheme.surface,
      ),
    );
  }
}

/// 底部引擎选择条。
class _ProviderBar extends StatelessWidget {
  const _ProviderBar({
    required this.options,
    required this.currentId,
    required this.onSelected,
    required this.aiEnabled,
    required this.onAiToggle,
  });

  final List<({String id, String label, bool needsConfig})> options;
  final String currentId;
  final ValueChanged<String> onSelected;
  final bool aiEnabled;
  final ValueChanged<bool> onAiToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    String labelOf(String id) =>
        options.where((option) => option.id == id).firstOrNull?.label ?? id;

    return Row(
      children: <Widget>[
        Expanded(
          child: Container(
            decoration: boxDecoration(scheme),
            child: CompactSelect<String>(
              value: currentId,
              items: options.map((option) => option.id).toList(growable: false),
              labelOf: labelOf,
              leading: Icon(
                Icons.auto_awesome_outlined,
                size: 16,
                color: scheme.primary,
              ),
              onSelected: onSelected,
              itemBuilder: (id) {
                final option = options.where((o) => o.id == id).firstOrNull;
                return Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        option?.label ?? id,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (option?.needsConfig ?? false)
                      Text('未配置', style: theme.textTheme.bodySmall),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        // AI 开关：关 = 只用 Google，开 = AI 优先
        Tooltip(
          message: aiEnabled ? '当前用 AI（点一下切回 Google）' : '当前用 Google（点一下切到 AI）',
          child: Container(
            height: 34,
            padding: const EdgeInsets.only(left: 10, right: 4),
            decoration: boxDecoration(scheme),
            child: Row(
              children: <Widget>[
                Text(
                  'AI',
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
                ),
                Transform.scale(
                  scale: 0.7,
                  child: Switch(value: aiEnabled, onChanged: onAiToggle),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 「提示 / 如何解决」卡片。
class _HintCard extends StatelessWidget {
  const _HintCard({required this.message, required this.onHowTo});

  final String message;
  final VoidCallback onHowTo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.lightbulb_outline, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                '提示',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(message, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onHowTo,
            icon: const Icon(Icons.help_outline, size: 15),
            label: const Text('如何解决'),
            style: smallOutlinedButton(),
          ),
        ],
      ),
    );
  }
}
