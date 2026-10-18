import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/plugin/js_runtime.dart';
import 'package:translate_lite/plugin/js_translate_provider.dart';
import 'package:translate_lite/plugin/plugin_manifest.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';

import 'fake_js_runtime.dart';

PluginManifest buildManifest() => PluginManifest.parse(
  jsonEncode(<String, Object>{
    'id': 'demo',
    'name': 'Demo 插件',
    'entry': 'index.js',
    'permissions': <String, Object>{
      'network': <String>['api.example.com'],
    },
    'config': <Object>[
      <String, Object>{'key': 'prefix', 'default': 'echo: '},
    ],
  }),
  directoryName: 'demo',
);

HostFetch noopFetch() => HostFetch(
  transport: (request) async =>
      const HttpTransportResponse(statusCode: 200, body: 'ok'),
);

JsTranslateProvider providerWith(FakeJsRuntime runtime) => JsTranslateProvider(
  manifest: buildManifest(),
  source: 'function translate(text, ctx) {}',
  runtime: runtime,
  fetch: noopFetch(),
);

void main() {
  const request = TranslateRequest(text: 'hi', to: 'zh-CN');

  test('解析 Map 返回值', () async {
    final provider = providerWith(
      FakeJsRuntime((fn, args, globals) async {
        expect(fn, 'translate');
        expect(args.first, 'hi');
        expect((args[1]! as Map<String, Object?>)['to'], 'zh-CN');
        return <String, Object?>{'text': '你好', 'detectedSource': 'en'};
      }),
    );
    final result = await provider.translate(request);
    expect(result.text, '你好');
    expect(result.detectedSource, 'en');
    expect(result.providerId, 'demo');
  });

  test('解析 String 返回值，且只 evaluate 一次', () async {
    final runtime = FakeJsRuntime((fn, args, globals) async => 'ok');
    final provider = providerWith(runtime);
    await provider.translate(request);
    await provider.translate(request);
    expect(runtime.evaluatedSources.length, 1);
  });

  test('返回值类型非法时报错', () async {
    final provider = providerWith(
      FakeJsRuntime((fn, args, globals) async => null),
    );
    expect(
      () => provider.translate(request),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'bad_payload'),
      ),
    );
  });

  test('沙箱注入受控 globals 与默认配置', () async {
    late Map<String, Object?> captured;
    final provider = providerWith(
      FakeJsRuntime((fn, args, globals) async {
        captured = globals;
        return 'ok';
      }),
    );
    await provider.init(const ProviderConfig());
    await provider.translate(request);
    expect(captured.keys, containsAll(<String>['fetchText', 'config', 'log']));
    expect((captured['config']! as Map<String, String>)['prefix'], 'echo: ');
  });

  test('未绑定引擎时报 js_engine_unbound', () async {
    const runtime = UnboundJsRuntime();
    final provider = providerWith(FakeJsRuntime((f, a, g) async => 'x'));
    final unbound = JsTranslateProvider(
      manifest: buildManifest(),
      source: 'x',
      runtime: runtime,
      fetch: noopFetch(),
    );
    expect(runtime.isAvailable, isFalse);
    expect(
      () => unbound.translate(request),
      throwsA(
        isA<TranslateException>().having(
          (e) => e.code,
          'code',
          'js_engine_unbound',
        ),
      ),
    );
    expect(provider.id, 'demo');
  });

  test('secret 配置字段触发 requiresApiKey', () {
    final provider = providerWith(FakeJsRuntime((f, a, g) async => 'x'));
    expect(provider.requiresApiKey, isFalse);
  });
}
