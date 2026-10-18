import 'dart:convert';
import 'dart:io';

import '../translate/proxy_config.dart';

/// 宿主配置存储：JSON 文件落在 Application Support。
/// 首次启动没有文件时，自动探测环境变量里的代理。
class HostConfig {
  HostConfig({
    required this.file,
    this.proxyUrl,
    this.providerId = 'google',
    this.sourceLanguage = 'auto',
    this.targetLanguage = 'zh-CN',
    this.hotkey = 'meta+shift+T',
    this.ocrHotkey = 'meta+shift+O',
    this.autoSwitchLanguage = true,
    this.aiEnabled = false,
    this.alternateLanguage = 'en',
    Map<String, Map<String, String>>? providerConfigs,
  }) : providerConfigs = providerConfigs ?? <String, Map<String, String>>{};

  final File file;
  String? proxyUrl;
  String providerId;
  String sourceLanguage;
  String targetLanguage;
  String hotkey;

  /// 截图 OCR 翻译的快捷键。
  String ocrHotkey;

  /// AI 优先开关：关着就只用 Google，打开才用 AI。
  bool aiEnabled;

  /// 源语言与目标语言一致时自动换向（中文 -> 英语）。
  bool autoSwitchLanguage;

  /// 命中目标语言后改用的语言。
  String alternateLanguage;

  /// providerId -> {apiKey, region, model ...}
  final Map<String, Map<String, String>> providerConfigs;

  ProxyConfig? get proxy => ProxyConfig.parse(proxyUrl ?? '');

  static File defaultFile() {
    final home = Platform.environment['HOME'] ?? '.';
    return File('$home/Library/Application Support/translate_lite/config.json');
  }

  static HostConfig load([File? file]) {
    final target = file ?? defaultFile();
    if (target.existsSync()) {
      try {
        final decoded = jsonDecode(target.readAsStringSync());
        if (decoded is Map<String, dynamic>) {
          return HostConfig(
            file: target,
            proxyUrl: decoded['proxy'] as String?,
            providerId: (decoded['provider'] as String?) ?? 'google',
            aiEnabled: (decoded['aiEnabled'] as bool?) ?? false,
            sourceLanguage: (decoded['sourceLanguage'] as String?) ?? 'auto',
            targetLanguage: (decoded['targetLanguage'] as String?) ?? 'zh-CN',
            hotkey: (decoded['hotkey'] as String?) ?? 'meta+shift+T',
            ocrHotkey: (decoded['ocrHotkey'] as String?) ?? 'meta+shift+O',
            autoSwitchLanguage: (decoded['autoSwitch'] as bool?) ?? true,
            alternateLanguage: (decoded['alternate'] as String?) ?? 'en',
            providerConfigs: _decodeProviderConfigs(decoded['providerConfig']),
          );
        }
      } on FormatException {
        // 配置损坏时回落默认值，不阻塞启动
      }
    }
    return HostConfig(file: target, proxyUrl: ProxyConfig.detect()?.url);
  }

  static Map<String, Map<String, String>> _decodeProviderConfigs(Object? raw) {
    if (raw is! Map) return <String, Map<String, String>>{};
    final result = <String, Map<String, String>>{};
    raw.forEach((key, value) {
      if (key is String && value is Map) {
        result[key] = value.map((k, v) => MapEntry('$k', '$v'));
      }
    });
    return result;
  }

  /// 目标语言下拉：'auto' 表示自动选择（按识别结果换向），其余是写死的目标语言。
  void setTargetMode(String mode) {
    if (mode == 'auto') {
      autoSwitchLanguage = true;
    } else {
      autoSwitchLanguage = false;
      targetLanguage = mode;
    }
  }

  /// 交换翻译方向。自动检测没法当目标，交换后源语言回到自动检测。
  void swapLanguages() {
    final source = sourceLanguage;
    final target = autoSwitchLanguage ? 'auto' : targetLanguage;
    sourceLanguage = target == 'auto' ? 'auto' : target;
    setTargetMode(source == 'auto' ? 'auto' : source);
  }

  void save() {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'proxy': proxyUrl,
        'provider': providerId,
        'aiEnabled': aiEnabled,
        'sourceLanguage': sourceLanguage,
        'targetLanguage': targetLanguage,
        'hotkey': hotkey,
        'ocrHotkey': ocrHotkey,
        'autoSwitch': autoSwitchLanguage,
        'alternate': alternateLanguage,
        'providerConfig': providerConfigs,
      }),
    );
  }
}
