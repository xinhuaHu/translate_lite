import 'dart:io';

import '../translate/host_fetch.dart';
import '../translate/models.dart';
import 'js_runtime.dart';
import 'js_translate_provider.dart';
import 'plugin_manifest.dart';

/// 扫描 `plugins/<id>/manifest.json`，加载 index.js 并组装成 provider。
class PluginLoader {
  PluginLoader({required this.runtime, required this.fetch, this.logger});

  final JsRuntime runtime;
  final HostFetch fetch;
  final void Function(String message)? logger;

  /// 扫描插件目录。单个插件 manifest 损坏只记日志，不影响其他插件。
  Future<List<PluginManifest>> scan(String pluginsDir) async {
    final dir = Directory(pluginsDir);
    if (!dir.existsSync()) return const <PluginManifest>[];

    final manifests = <PluginManifest>[];
    final entries = dir.listSync()..sort((a, b) => a.path.compareTo(b.path));

    for (final entry in entries) {
      if (entry is! Directory) continue;
      final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final manifestFile = File('${entry.path}/manifest.json');
      if (!manifestFile.existsSync()) {
        logger?.call('跳过 $name：缺少 manifest.json');
        continue;
      }
      try {
        manifests.add(
          PluginManifest.parse(
            manifestFile.readAsStringSync(),
            directoryName: name,
          ),
        );
      } on TranslateException catch (e) {
        logger?.call('跳过 $name：${e.message}');
      } on FormatException catch (e) {
        logger?.call('跳过 $name：manifest JSON 解析失败 ${e.message}');
      }
    }
    return manifests;
  }

  /// 读取入口脚本并构造 provider。构造阶段不执行 JS。
  Future<JsTranslateProvider> load(
    String pluginsDir,
    PluginManifest manifest, {
    Map<String, String> config = const <String, String>{},
  }) async {
    final script = File('$pluginsDir/${manifest.id}/${manifest.entry}');
    if (!script.existsSync()) {
      throw TranslateException(
        '插件 ${manifest.id} 缺少入口文件 ${manifest.entry}',
        code: 'missing_entry',
      );
    }
    final provider = JsTranslateProvider(
      manifest: manifest,
      source: script.readAsStringSync(),
      runtime: runtime,
      fetch: fetch,
      logger: logger,
    );
    await provider.init(ProviderConfig(config));
    return provider;
  }
}
