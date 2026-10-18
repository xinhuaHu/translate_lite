import 'dart:convert';

import '../translate/models.dart';

/// 插件被授予的能力上限。宿主侧还会再叠一层自己的策略。
class PluginPermission {
  const PluginPermission({
    this.networkHosts = const <String>{},
    this.timeout = const Duration(seconds: 8),
    this.maxResponseChars = 256 * 1024,
  });

  final Set<String> networkHosts;
  final Duration timeout;
  final int maxResponseChars;
}

/// 插件配置字段，与内置 provider 共用同一模型。
typedef PluginConfigField = ConfigField;

/// `plugins/<id>/manifest.json` 的解析结果。
class PluginManifest {
  const PluginManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.entry,
    required this.permission,
    this.configFields = const <PluginConfigField>[],
    this.translateFunction = 'translate',
  });

  final String id;
  final String name;
  final String version;

  /// 入口文件名，只能是文件名，不能带路径。
  final String entry;

  final PluginPermission permission;
  final List<PluginConfigField> configFields;

  /// 插件暴露的翻译函数名。
  final String translateFunction;

  static final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{1,63}$');

  /// 解析并校验 manifest。directoryName 必须与 id 一致，防止目录冒充。
  factory PluginManifest.parse(String raw, {required String directoryName}) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw TranslateException('manifest 必须是 JSON 对象', code: 'bad_manifest');
    }

    final id = decoded['id'];
    if (id is! String || !_idPattern.hasMatch(id)) {
      throw TranslateException('manifest id 非法: $id', code: 'bad_manifest');
    }
    if (id != directoryName) {
      throw TranslateException(
        'manifest id($id) 与目录名($directoryName) 不一致',
        code: 'bad_manifest',
      );
    }

    final entry = decoded['entry'];
    if (entry is! String ||
        entry.isEmpty ||
        entry.contains('/') ||
        entry.contains('\\') ||
        !entry.endsWith('.js')) {
      throw TranslateException(
        'entry 必须是单层 .js 文件名: $entry',
        code: 'bad_manifest',
      );
    }

    final permissions = decoded['permissions'];
    final hosts = <String>{};
    var timeout = const Duration(seconds: 8);
    var maxResponseChars = 256 * 1024;
    if (permissions is Map<String, dynamic>) {
      final rawHosts = permissions['network'];
      if (rawHosts is List) {
        for (final host in rawHosts) {
          if (host is! String ||
              host.isEmpty ||
              host.contains('/') ||
              host.contains('://')) {
            throw TranslateException(
              'network 白名单项非法: $host',
              code: 'bad_manifest',
            );
          }
          hosts.add(host);
        }
      }
      final rawTimeout = permissions['timeoutMs'];
      if (rawTimeout is int && rawTimeout > 0) {
        timeout = Duration(milliseconds: rawTimeout);
      }
      final rawMax = permissions['maxResponseChars'];
      if (rawMax is int && rawMax > 0) maxResponseChars = rawMax;
    }

    final fields = <PluginConfigField>[];
    final rawFields = decoded['config'];
    if (rawFields is List) {
      for (final field in rawFields) {
        if (field is Map<String, dynamic>) {
          fields.add(PluginConfigField.fromJson(field));
        }
      }
    }

    return PluginManifest(
      id: id,
      name: (decoded['name'] as String?) ?? id,
      version: (decoded['version'] as String?) ?? '0.0.0',
      entry: entry,
      permission: PluginPermission(
        networkHosts: hosts,
        timeout: timeout,
        maxResponseChars: maxResponseChars,
      ),
      configFields: fields,
      translateFunction:
          (decoded['translateFunction'] as String?) ?? 'translate',
    );
  }
}
