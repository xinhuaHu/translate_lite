import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/providers/ai_translate_provider.dart';
import 'package:translate_lite/translate/proxy_config.dart';

/// 真实 AI 调用。key 从应用配置里读，**不落仓库、不打印**。
///
/// 跑法：
///   FTL_LIVE_AI=1 flutter test test/integration/live_ai_test.dart
/// 可用 FTL_APP_CONFIG 指定配置文件路径（默认取 macOS 沙箱容器里的那份）。
void main() {
  final enabled = Platform.environment['FTL_LIVE_AI'] == '1';
  final skipReason = enabled ? null : '实时 AI 测试，设置 FTL_LIVE_AI=1 才跑';

  Map<String, String> loadAiConfig() {
    final home = Platform.environment['HOME'] ?? '.';
    final path =
        Platform.environment['FTL_APP_CONFIG'] ??
        '$home/Library/Containers/com.lan.translate.flutterTranslateLite/Data/'
            'Library/Application Support/translate_lite/config.json';
    final file = File(path);
    if (!file.existsSync()) return <String, String>{};
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map<String, dynamic>) return <String, String>{};
    final providers = decoded['providerConfig'];
    if (providers is! Map) return <String, String>{};
    final ai = providers['ai'];
    if (ai is! Map) return <String, String>{};
    return ai.map((key, value) => MapEntry('$key', '$value'));
  }

  test('真实 AI 翻译：对话式引擎跑通中英双向', () async {
    final config = loadAiConfig();
    expect(config['apiKey']?.isNotEmpty, isTrue, reason: '应用配置里没有 ai.apiKey');

    final fetch = HostFetch(
      policy: const FetchPolicy(
        timeout: Duration(seconds: 40),
        maxBytes: 1024 * 1024,
      ),
      proxy: ProxyConfig.detect(),
    );
    final provider = AiTranslateProvider(fetch: fetch);
    await provider.init(ProviderConfig(config));

    // 只打印非敏感信息
    // ignore: avoid_print
    print('AI 端点: ${config['baseUrl']} | 模型: ${config['model']}');
    // ignore: avoid_print
    print('需要 Key: ${provider.requiresApiKey}');

    final watch = Stopwatch()..start();
    final toEnglish = await provider.translate(
      const TranslateRequest(text: '今天天气不错，我们出去走走吧', to: 'en'),
    );
    watch.stop();
    // ignore: avoid_print
    print('中->英 (${watch.elapsedMilliseconds}ms): ${toEnglish.text}');
    expect(toEnglish.text, isNotEmpty);
    expect(
      RegExp(r'[\u4e00-\u9fff]').hasMatch(toEnglish.text),
      isFalse,
      reason: '译成英文后不该还有汉字：${toEnglish.text}',
    );

    final toChinese = await provider.translate(
      const TranslateRequest(
        text: 'Good morning, have a nice day.',
        to: 'zh-CN',
      ),
    );
    // ignore: avoid_print
    print('英->中: ${toChinese.text}');
    expect(toChinese.text, isNotEmpty);
  }, skip: skipReason);
}
