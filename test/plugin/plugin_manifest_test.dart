import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/plugin/plugin_manifest.dart';

String manifest({
  String id = 'demo',
  String entry = 'index.js',
  List<String> network = const <String>[],
}) {
  return jsonEncode(<String, Object>{
    'id': id,
    'name': 'Demo',
    'version': '1.0.0',
    'entry': entry,
    'permissions': <String, Object>{
      'network': network,
      'timeoutMs': 5000,
      'maxResponseChars': 1024,
    },
    'config': <Object>[
      <String, Object>{'key': 'apiKey', 'label': 'API Key', 'secret': true},
    ],
  });
}

void main() {
  test('正常 manifest 解析出权限与配置字段', () {
    final parsed = PluginManifest.parse(
      manifest(network: <String>['api.example.com']),
      directoryName: 'demo',
    );
    expect(parsed.id, 'demo');
    expect(parsed.entry, 'index.js');
    expect(parsed.permission.networkHosts, <String>{'api.example.com'});
    expect(parsed.permission.timeout, const Duration(seconds: 5));
    expect(parsed.permission.maxResponseChars, 1024);
    expect(parsed.configFields.single.secret, isTrue);
    expect(parsed.translateFunction, 'translate');
  });

  test('id 与目录名不一致直接拒绝', () {
    expect(
      () => PluginManifest.parse(manifest(id: 'other'), directoryName: 'demo'),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'bad_manifest'),
      ),
    );
  });

  test('entry 不允许带路径', () {
    expect(
      () => PluginManifest.parse(
        manifest(entry: '../evil.js'),
        directoryName: 'demo',
      ),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'bad_manifest'),
      ),
    );
  });

  test('network 白名单不允许带 scheme 或路径', () {
    expect(
      () => PluginManifest.parse(
        manifest(network: <String>['https://a.com/x']),
        directoryName: 'demo',
      ),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'bad_manifest'),
      ),
    );
  });
}
