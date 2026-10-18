import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/providers/ai_translate_provider.dart';
import 'package:translate_lite/translate/providers/google_translate_provider.dart';
import 'package:translate_lite/translate/proxy_config.dart';
import 'package:translate_lite/translate/translate_provider.dart';
import 'package:translate_lite/translate/translate_service.dart';

/// 真实回退验证：把 Google 的域名从白名单里去掉，模拟「Google 不可访问」，
/// 看是否真的降级到 AI 并发起一次真实请求。
///
///   FTL_LIVE_AI=1 flutter test test/integration/live_fallback_test.dart
void main() {
  final enabled = Platform.environment['FTL_LIVE_AI'] == '1';
  final skipReason = enabled ? null : '实时测试，设置 FTL_LIVE_AI=1 才跑';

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
    final ai = (decoded['providerConfig'] as Map?)?['ai'];
    if (ai is! Map) return <String, String>{};
    return ai.map((key, value) => MapEntry('$key', '$value'));
  }

  test('Google 不可访问时自动降级到 AI（真实请求）', () async {
    final aiConfig = loadAiConfig();
    expect(aiConfig['apiKey']?.isNotEmpty, isTrue, reason: '应用配置里没有 ai.apiKey');

    final aiHost = Uri.parse(aiConfig['baseUrl']!).host;
    // 白名单刻意不含 Google：让 google 引擎以 host_not_allowed 失败
    final fetch = HostFetch(
      policy: FetchPolicy(
        allowedHosts: <String>{aiHost},
        timeout: const Duration(seconds: 40),
      ),
      proxy: ProxyConfig.detect(),
    );

    final registry = ProviderRegistry()
      ..register(GoogleTranslateProvider(fetch: fetch))
      ..register(
        AiTranslateProvider(fetch: fetch)..init(ProviderConfig(aiConfig)),
      );
    final service = TranslateService(registry: registry, fetch: fetch);

    final result = await service.translateWithFallback(<String>[
      'google',
      'ai',
    ], const TranslateRequest(text: '今天天气不错，我们出去走走吧', to: 'en'));

    // ignore: avoid_print
    print('实际出结果的是: ${result.providerId}');
    // ignore: avoid_print
    print('译文: ${result.text}');
    expect(result.providerId, 'ai', reason: 'Google 被挡住后应该由 AI 接手');
    expect(result.text, isNotEmpty);
    expect(RegExp(r'[\u4e00-\u9fff]').hasMatch(result.text), isFalse);
  }, skip: skipReason);

  test('Google 可访问时优先用 Google，不惊动 AI', () async {
    final fetch = HostFetch(
      policy: const FetchPolicy(
        allowedHosts: <String>{GoogleTranslateProvider.host},
        timeout: Duration(seconds: 30),
      ),
      proxy: ProxyConfig.detect(),
    );
    final registry = ProviderRegistry()
      ..register(GoogleTranslateProvider(fetch: fetch));
    final service = TranslateService(registry: registry, fetch: fetch);

    final result = await service.translateWithFallback(<String>[
      'google',
    ], const TranslateRequest(text: 'good morning', to: 'zh-CN'));
    // ignore: avoid_print
    print('主引擎结果: ${result.providerId} -> ${result.text}');
    expect(result.providerId, 'google');
  }, skip: skipReason);
}
