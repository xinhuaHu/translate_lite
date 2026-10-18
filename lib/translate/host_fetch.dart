import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'proxy_config.dart';

/// 宿主受控 fetch 策略：超时 + 域名白名单 + 返回大小限制。
class FetchPolicy {
  const FetchPolicy({
    this.allowedHosts = const <String>{},
    this.timeout = const Duration(seconds: 10),
    this.maxBytes = 512 * 1024,
  });

  final Set<String> allowedHosts;
  final Duration timeout;
  final int maxBytes;

  /// 空白名单表示不限制（仅用于本地调试）。
  bool allowsHost(String host) =>
      allowedHosts.isEmpty || allowedHosts.contains(host);
}

class FetchResponse {
  const FetchResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;

  bool get isOk => statusCode >= 200 && statusCode < 300;

  Map<String, dynamic> decodeJsonMap() {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) return decoded;
    throw TranslateException(
      '期望 JSON 对象，实际为 ${decoded.runtimeType}',
      code: 'bad_json',
    );
  }

  List<dynamic> decodeJsonList() {
    final decoded = jsonDecode(body);
    if (decoded is List) return decoded;
    throw TranslateException(
      '期望 JSON 数组，实际为 ${decoded.runtimeType}',
      code: 'bad_json',
    );
  }
}

class HttpTransportRequest {
  const HttpTransportRequest({
    required this.url,
    required this.method,
    required this.headers,
    this.body,
  });

  final Uri url;
  final String method;
  final Map<String, String> headers;
  final String? body;
}

class HttpTransportResponse {
  const HttpTransportResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

typedef HttpTransport = Future<HttpTransportResponse> Function(
  HttpTransportRequest request,
);

/// 受控网络出口。provider 与 JS 插件都只能通过它发请求。
class HostFetch {
  HostFetch({FetchPolicy? policy, this.proxy, HttpTransport? transport})
    : policy = policy ?? const FetchPolicy(),
      _customTransport = transport;

  /// 白名单可随配置变化重建（比如用户把 AI 端点换成别家）。
  FetchPolicy policy;

  /// 宿主级代理。设置面板改完直接生效，不需要重建 service。
  ProxyConfig? proxy;

  final HttpTransport? _customTransport;

  late final HttpTransport _transport = _customTransport ?? _ioTransport();

  HttpTransport _ioTransport() {
    return (HttpTransportRequest request) async {
      final client = HttpClient();
      final activeProxy = proxy;
      if (activeProxy != null) {
        client.findProxy = (uri) => activeProxy.directiveFor(uri);
      }
      try {
        final req = await client.openUrl(request.method, request.url);
        request.headers.forEach(req.headers.set);
        if (request.body != null) {
          // 必须写字节：HttpClientRequest.write 按 content-type 的 charset 编码，
          // 没写 charset 时默认 latin1，中文会直接抛 "Contains invalid characters"
          req.add(utf8.encode(request.body!));
        }
        final res = await req.close();
        final body = await res.transform(utf8.decoder).join();
        return HttpTransportResponse(statusCode: res.statusCode, body: body);
      } finally {
        client.close(force: true);
      }
    };
  }

  Future<FetchResponse> send({
    required Uri url,
    String method = 'GET',
    Map<String, String> headers = const <String, String>{},
    String? body,
  }) async {
    if (!policy.allowsHost(url.host)) {
      throw TranslateException(
        '域名不在白名单: ${url.host}',
        code: 'host_not_allowed',
      );
    }
    final HttpTransportResponse raw;
    try {
      raw = await _transport(
        HttpTransportRequest(
          url: url,
          method: method,
          headers: headers,
          body: body,
        ),
      ).timeout(policy.timeout);
    } on TimeoutException {
      throw TranslateException(
        '请求超时 ${policy.timeout.inSeconds}s: ${url.host}',
        code: 'timeout',
      );
    } on IOException catch (e) {
      throw TranslateException('网络错误: $e', code: 'network');
    }
    if (raw.body.length > policy.maxBytes) {
      throw TranslateException(
        '响应超过大小上限 ${policy.maxBytes} 字符',
        code: 'too_large',
      );
    }
    return FetchResponse(statusCode: raw.statusCode, body: raw.body);
  }

  Future<FetchResponse> postJson(
    Uri url,
    Object payload, {
    Map<String, String> headers = const <String, String>{},
  }) {
    return send(
      url: url,
      method: 'POST',
      headers: <String, String>{
        'content-type': 'application/json; charset=utf-8',
        ...headers,
      },
      body: jsonEncode(payload),
    );
  }
}
