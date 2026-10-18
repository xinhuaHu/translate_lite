import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/plugin/plugin_loader.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';

import 'fake_js_runtime.dart';

String manifestJson({required String id, String entry = 'index.js'}) =>
    jsonEncode(<String, Object>{
      'id': id,
      'name': id,
      'entry': entry,
      'permissions': <String, Object>{'network': <String>[]},
    });

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('ftl_plugins_');
    final good = Directory('${root.path}/good')..createSync();
    File('${good.path}/manifest.json')
        .writeAsStringSync(manifestJson(id: 'good'));
    File('${good.path}/index.js')
        .writeAsStringSync('function translate(t) { return t; }');

    final broken = Directory('${root.path}/broken')..createSync();
    File('${broken.path}/manifest.json')
        .writeAsStringSync(manifestJson(id: 'mismatch'));

    Directory('${root.path}/empty').createSync();
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('扫描跳过 id 不一致与缺 manifest 的目录', () async {
    final logs = <String>[];
    final loader = PluginLoader(
      runtime: FakeJsRuntime((f, a, g) async => 'x'),
      fetch: HostFetch(),
      logger: logs.add,
    );
    final manifests = await loader.scan(root.path);
    expect(manifests.map((m) => m.id), <String>['good']);
    expect(logs.length, 2);
  });

  test('目录不存在返回空列表', () async {
    final loader = PluginLoader(
      runtime: FakeJsRuntime((f, a, g) async => 'x'),
      fetch: HostFetch(),
    );
    expect(await loader.scan('${root.path}/nope'), isEmpty);
  });

  test('加载后可当普通 provider 翻译', () async {
    final loader = PluginLoader(
      runtime: FakeJsRuntime(
        (f, a, g) async => <String, Object?>{'text': 'translated'},
      ),
      fetch: HostFetch(),
    );
    final manifests = await loader.scan(root.path);
    final provider = await loader.load(root.path, manifests.single);
    final result = await provider.translate(const TranslateRequest(text: 'hi'));
    expect(result.text, 'translated');
    expect(result.providerId, 'good');
  });

  test('入口文件缺失报 missing_entry', () async {
    File('${root.path}/good/index.js').deleteSync();
    final loader = PluginLoader(
      runtime: FakeJsRuntime((f, a, g) async => 'x'),
      fetch: HostFetch(),
    );
    final manifests = await loader.scan(root.path);
    expect(
      () => loader.load(root.path, manifests.single),
      throwsA(
        isA<TranslateException>().having(
          (e) => e.code,
          'code',
          'missing_entry',
        ),
      ),
    );
  });
}
