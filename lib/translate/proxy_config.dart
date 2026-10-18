import 'dart:io';

/// 宿主级代理配置。
///
/// dart:io 的 HttpClient 只支持 HTTP 代理（PROXY 指令），
/// 不支持 socks5，所以 socks 地址会被忽略。
class ProxyConfig {
  const ProxyConfig({
    required this.host,
    required this.port,
    this.bypassLocalhost = true,
  });

  final String host;
  final int port;
  final bool bypassLocalhost;

  /// 从环境变量识别：HTTPS_PROXY / https_proxy / HTTP_PROXY / ALL_PROXY ...
  static ProxyConfig? detect([Map<String, String>? environment]) {
    final env = environment ?? Platform.environment;
    for (final key in const <String>[
      'HTTPS_PROXY',
      'https_proxy',
      'HTTP_PROXY',
      'http_proxy',
      'ALL_PROXY',
      'all_proxy',
    ]) {
      final parsed = parse(env[key] ?? '');
      if (parsed != null) return parsed;
    }
    return null;
  }

  static ProxyConfig? parse(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return null;
    if (!value.contains('://')) value = 'http://$value';
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return null;
    const unsupported = <String>{'socks', 'socks4', 'socks5', 'socks5h'};
    if (unsupported.contains(uri.scheme)) return null;
    return ProxyConfig(host: uri.host, port: uri.hasPort ? uri.port : 8080);
  }

  String get url => 'http://$host:$port';

  String directiveFor(Uri uri) {
    if (bypassLocalhost &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1')) {
      return 'DIRECT';
    }
    return 'PROXY $host:$port';
  }

  @override
  String toString() => 'ProxyConfig($url)';
}
