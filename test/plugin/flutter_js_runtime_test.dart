import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/plugin/flutter_js_runtime.dart';
import 'package:translate_lite/plugin/js_translate_provider.dart';
import 'package:translate_lite/plugin/plugin_loader.dart';
import 'package:translate_lite/plugin/plugin_manifest.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';

PluginManifest manifestWith(List<String> network) => PluginManifest.parse(
  jsonEncode(<String, Object>{
    'id': 'net',
    'entry': 'index.js',
    'permissions': <String, Object>{'network': network, 'timeoutMs': 4000},
  }),
  directoryName: 'net',
);

HostFetch stubFetch(String body) => HostFetch(
  transport: (request) async =>
      HttpTransportResponse(statusCode: 200, body: body),
);

JsTranslateProvider providerWith(
  String source, {
  List<String> network = const <String>[],
  HostFetch? fetch,
}) => JsTranslateProvider(
  manifest: manifestWith(network),
  source: source,
  runtime: FlutterJsRuntime(),
  fetch: fetch ?? stubFetch('{}'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('沙箱能 evaluate 并调用导出函数', () async {
    final sandbox = await FlutterJsRuntime().createSandbox(
      pluginId: 'probe',
      globals: <String, Object?>{},
    );
    await sandbox.evaluate('function echo(text) { return text + "!"; }');
    expect(await sandbox.call('echo', <Object?>['hi']), 'hi!');
    await sandbox.close();
  });

  test('真实加载 plugins/example-echo 并翻译', () async {
    final loader = PluginLoader(
      runtime: FlutterJsRuntime(),
      fetch: HostFetch(),
    );
    final manifests = await loader.scan('assets/plugins');
    expect(manifests.map((m) => m.id), contains('example-echo'));

    final provider = await loader.load(
      'assets/plugins',
      manifests.firstWhere((m) => m.id == 'example-echo'),
    );
    final result = await provider.translate(
      const TranslateRequest(text: 'hi', to: 'zh-CN'),
    );
    expect(result.text, 'echo: hi');
    expect(provider.logs, isNotEmpty);
    await provider.dispose();
  });

  test('插件 async 函数可 await 宿主 fetchText', () async {
    final provider = providerWith(
      'async function translate(text) {'
      '  const body = await fetchText("https://api.example.com/v1");'
      '  return { text: body };'
      '}',
      network: <String>['api.example.com'],
      fetch: stubFetch('{"ok":true}'),
    );
    await provider.init(const ProviderConfig());
    final result = await provider.translate(const TranslateRequest(text: 'x'));
    expect(result.text, '{"ok":true}');
    await provider.dispose();
  });

  test('未授权域名在 JS 侧被 reject，拿不到数据', () async {
    final provider = providerWith(
      'async function translate(text) {'
      '  try { await fetchText("https://evil.example.com/x"); return { text: "leaked" }; }'
      '  catch (e) { return { text: "blocked" }; }'
      '}',
      fetch: stubFetch('secret'),
    );
    await provider.init(const ProviderConfig());
    final result = await provider.translate(const TranslateRequest(text: 'x'));
    expect(result.text, 'blocked');
    await provider.dispose();
  });

  test('插件抛错时给出 js_error', () async {
    final provider = providerWith(
      'function translate() { throw new Error("boom"); }',
    );
    await provider.init(const ProviderConfig());
    expect(
      () => provider.translate(const TranslateRequest(text: 'x')),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'js_error'),
      ),
    );
    await provider.dispose();
  });

  test('沙箱内没有 require / process / fetch 等系统能力', () async {
    final sandbox = await FlutterJsRuntime().createSandbox(
      pluginId: 'probe2',
      globals: <String, Object?>{},
    );
    await sandbox.evaluate(
      'function probe() {'
      '  return [typeof require, typeof process, typeof fetch, typeof eval];'
      '}',
    );
    final result = await sandbox.call('probe', <Object?>[]);
    expect(result, <Object?>[
      'undefined',
      'undefined',
      'undefined',
      'function',
    ]);
    await sandbox.close();
  });
}
