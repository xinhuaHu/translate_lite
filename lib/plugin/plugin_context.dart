import '../translate/host_fetch.dart';
import '../translate/models.dart';
import 'plugin_manifest.dart';

class PluginLogEntry {
  const PluginLogEntry(this.pluginId, this.message);

  final String pluginId;
  final String message;

  @override
  String toString() => '[$pluginId] $message';
}

/// 宿主注入插件沙箱的能力对象。
/// 插件只能拿到这里暴露的东西：受控网络、只读配置、日志。
class PluginContext {
  PluginContext({
    required this.manifest,
    required this._fetch,
    Map<String, String> config = const <String, String>{},
    this._logger,
  }) : _config = Map<String, String>.unmodifiable(config);

  final PluginManifest manifest;
  final HostFetch _fetch;
  final Map<String, String> _config;
  final void Function(String message)? _logger;
  final List<PluginLogEntry> _logs = <PluginLogEntry>[];

  List<PluginLogEntry> get logs => List<PluginLogEntry>.unmodifiable(_logs);

  List<String> get logMessages =>
      _logs.map((entry) => entry.message).toList(growable: false);

  /// 暴露给沙箱的全局对象。
  Map<String, Object?> get globals => <String, Object?>{
    'fetchText': fetchTextCall,
    'config': _config,
    'log': log,
    'pluginId': manifest.id,
  };

  /// 位置参数版本，供 JS 沙箱桥接调用：fetchText(url, { method, headers, body })。
  Future<String> fetchTextCall(String url, Map<String, Object?> options) {
    final rawHeaders = options['headers'];
    return fetchText(
      url,
      method: options['method'] as String? ?? 'GET',
      headers: rawHeaders is Map
          ? rawHeaders.map((key, value) => MapEntry('$key', '$value'))
          : const <String, String>{},
      body: options['body'] as String?,
    );
  }

  /// 受控网络出口：插件白名单 + 宿主白名单 + 取更小超时。
  Future<String> fetchText(
    String url, {
    String method = 'GET',
    Map<String, String> headers = const <String, String>{},
    String? body,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      throw TranslateException(
        '插件 ${manifest.id} 传入了非法 URL: $url',
        code: 'bad_url',
      );
    }
    if (!uri.isScheme('https') && !uri.isScheme('http')) {
      throw TranslateException(
        '插件只允许 http(s): ${uri.scheme}',
        code: 'bad_scheme',
      );
    }
    if (!manifest.permission.networkHosts.contains(uri.host)) {
      throw TranslateException(
        '插件 ${manifest.id} 未获授权访问 ${uri.host}',
        code: 'host_not_allowed',
      );
    }

    final timeout = manifest.permission.timeout < _fetch.policy.timeout
        ? manifest.permission.timeout
        : _fetch.policy.timeout;

    final response = await _fetch
        .send(url: uri, method: method, headers: headers, body: body)
        .timeout(
          timeout,
          onTimeout: () => throw TranslateException(
            '插件请求超时 ${timeout.inMilliseconds}ms',
            code: 'timeout',
          ),
        );

    if (response.body.length > manifest.permission.maxResponseChars) {
      throw TranslateException(
        '响应超过插件上限 ${manifest.permission.maxResponseChars} 字符',
        code: 'too_large',
      );
    }
    return response.body;
  }

  void log(String message) {
    _logs.add(PluginLogEntry(manifest.id, message));
    _logger?.call('[${manifest.id}] $message');
  }
}
