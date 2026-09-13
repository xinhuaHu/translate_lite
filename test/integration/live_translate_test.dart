import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/language_detector.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/providers/google_translate_provider.dart';
import 'package:translate_lite/translate/translate_provider.dart';
import 'package:translate_lite/translate/translate_service.dart';
import 'package:translate_lite/translate/proxy_config.dart';

/// 真实网络测试，默认跳过。跑法：
/// FTL_LIVE=1 flutter test test/integration/live_translate_test.dart
void main() {
  final enabled = Platform.environment['FTL_LIVE'] == '1';
  final skipReason = enabled ? null : '实时网络测试，设置 FTL_LIVE=1 才跑';

  HostFetch liveFetch() => HostFetch(
        policy: const FetchPolicy(
          allowedHosts: <String>{GoogleTranslateProvider.host},
          timeout: Duration(seconds: 20),
        ),
        proxy: ProxyConfig.detect(),
      );

  test('经代理访问 Google 翻译端点并解析结果', () async {
    final provider = GoogleTranslateProvider(fetch: liveFetch());
    final result = await provider.translate(
      const TranslateRequest(text: 'hello world', from: 'en', to: 'zh-CN'),
    );
    // ignore: avoid_print
    print('LIVE 英->中: ${result.text}');
    expect(result.text, isNotEmpty);
  }, skip: skipReason);

  test('中文文本自动换向译成英文（用户报的问题）', () async {
    const source = '今天天气不错，我们出去走走吧';
    final router = LanguageRouter(target: 'zh-CN');
    final decision = router.resolve(source);

    // ignore: avoid_print
    print('LIVE 路由: $decision');
    expect(decision.to, 'en', reason: '中文 + 目标中文 必须换向到英文');

    final registry = ProviderRegistry()..register(GoogleTranslateProvider(fetch: liveFetch()));
    final service = TranslateService(registry: registry, fetch: liveFetch());
    final result = await service.translate(
      'google',
      TranslateRequest(text: source, from: decision.from, to: decision.to),
    );

    // ignore: avoid_print
    print('LIVE 中->英: ${result.text}');
    expect(result.text, isNotEmpty);
    // 译文里不该再有汉字
    expect(RegExp(r'[\u4e00-\u9fff]').hasMatch(result.text), isFalse,
        reason: '换向后不该再输出中文：${result.text}');
  }, skip: skipReason);
}
