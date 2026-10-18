import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/app/plugin_seeder.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('ftl_seed_'));
  tearDown(() => root.deleteSync(recursive: true));

  Future<ByteData> fakeLoader(String key) async {
    // 资源键形如 assets/plugins/example-echo/index.js
    final body = key.endsWith('index.js')
        ? 'function translate(t){return t;}'
        : '{"id":"example-echo"}';
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(body)));
  }

  test('首次启动把内置插件铺到用户目录', () async {
    final written = await PluginSeeder(loadAsset: fakeLoader).seed(root.path);
    expect(written, 2);
    expect(
      File('${root.path}/example-echo/manifest.json').existsSync(),
      isTrue,
    );
    expect(File('${root.path}/example-echo/index.js').existsSync(), isTrue);
  });

  test('已存在就不覆盖（用户改过的插件不会被冲掉）', () async {
    final dir = Directory('${root.path}/example-echo')
      ..createSync(recursive: true);
    File('${dir.path}/index.js').writeAsStringSync('// 用户自己改的');

    final written = await PluginSeeder(loadAsset: fakeLoader).seed(root.path);
    expect(written, 0);
    expect(File('${dir.path}/index.js').readAsStringSync(), '// 用户自己改的');
  });

  test('目录不存在会自动创建', () async {
    final nested = '${root.path}/a/b/plugins';
    await PluginSeeder(loadAsset: fakeLoader).seed(nested);
    expect(Directory('$nested/example-echo').existsSync(), isTrue);
  });
}
