import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/app/app_host.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/translate_provider.dart';
import 'package:translate_lite/translate/translate_service.dart';

class _FakeProvider extends TranslateProvider {
  _FakeProvider(this.id, {this.failWith});

  @override
  final String id;

  final String? failWith;
  int calls = 0;

  @override
  String get displayName => id;

  @override
  Future<TranslateResult> translate(TranslateRequest request) async {
    calls++;
    if (failWith != null) {
      throw TranslateException('模拟失败', code: failWith);
    }
    return TranslateResult(text: '[$id] ${request.text}', providerId: id);
  }
}

void main() {
  const request = TranslateRequest(text: '你好');

  test('主引擎可用时不会走备用', () async {
    final google = _FakeProvider('google');
    final ai = _FakeProvider('ai');
    final service = TranslateService(
      registry: ProviderRegistry()
        ..register(google)
        ..register(ai),
    );

    final result = await service.translateWithFallback(<String>[
      'google',
      'ai',
    ], request);
    expect(result.providerId, 'google');
    expect(ai.calls, 0);
  });

  test('主引擎失败自动降级到备用', () async {
    final google = _FakeProvider('google', failWith: 'timeout');
    final ai = _FakeProvider('ai');
    final service = TranslateService(
      registry: ProviderRegistry()
        ..register(google)
        ..register(ai),
    );

    final result = await service.translateWithFallback(<String>[
      'google',
      'ai',
    ], request);
    expect(result.providerId, 'ai');
    expect(result.text, '[ai] 你好');
    expect(google.calls, 1);
    expect(ai.calls, 1);
  });

  test('skip 掉的引擎不会被尝试', () async {
    final google = _FakeProvider('google', failWith: 'network');
    final ai = _FakeProvider('ai');
    final service = TranslateService(
      registry: ProviderRegistry()
        ..register(google)
        ..register(ai),
    );

    await expectLater(
      service.translateWithFallback(
        <String>['google', 'ai'],
        request,
        skip: (id) => id == 'ai',
      ),
      throwsA(isA<TranslateException>()),
    );
    expect(ai.calls, 0);
  });

  test('全部失败抛出最后一次错误', () async {
    final google = _FakeProvider('google', failWith: 'network');
    final ai = _FakeProvider('ai', failWith: 'http_500');
    final service = TranslateService(
      registry: ProviderRegistry()
        ..register(google)
        ..register(ai),
    );

    expect(
      () => service.translateWithFallback(<String>['google', 'ai'], request),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'http_500'),
      ),
    );
  });

  test('链条里全是没注册的引擎时报 no_provider', () async {
    final service = TranslateService(registry: ProviderRegistry());
    expect(
      () => service.translateWithFallback(<String>['nope'], request),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'no_provider'),
      ),
    );
  });

  test('默认放行域名包含 Google / Bing / 各 AI 预设', () {
    final hosts = AppHost.defaultAllowedHosts();
    expect(hosts, contains('translate.googleapis.com'));
    expect(hosts, contains('api.cognitive.microsofttranslator.com'));
    expect(hosts, contains('api.deepseek.com'));
    expect(hosts, contains('api.openai.com'));
    expect(hosts, contains('open.bigmodel.cn'));
    expect(hosts, contains('127.0.0.1'));
  });
}
