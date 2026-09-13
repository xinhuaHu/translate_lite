import 'dart:io';
import 'dart:typed_data';

/// 把随包内置的示例插件铺到用户的插件目录。
///
/// 只在目标目录不存在时铺，用户在插件目录里改过的东西不会被覆盖。
class PluginSeeder {
  const PluginSeeder({required this.loadAsset});

  /// 读取 Flutter 资源。抽成参数是为了能在单测里注入假实现。
  final Future<ByteData> Function(String key) loadAsset;

  static const List<String> bundled = <String>['example-echo'];
  static const List<String> files = <String>['manifest.json', 'index.js'];

  /// 返回实际写入的文件数。
  Future<int> seed(String pluginsDir) async {
    final root = Directory(pluginsDir);
    if (!root.existsSync()) {
      root.createSync(recursive: true);
    }

    var written = 0;
    for (final id in bundled) {
      final dir = Directory('$pluginsDir/$id');
      if (dir.existsSync()) continue;
      dir.createSync(recursive: true);
      for (final name in files) {
        final data = await loadAsset('assets/plugins/$id/$name');
        File('${dir.path}/$name').writeAsBytesSync(data.buffer.asUint8List());
        written++;
      }
    }
    return written;
  }
}
