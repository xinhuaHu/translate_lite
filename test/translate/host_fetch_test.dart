import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';

void main() {
  test('postJson 声明 utf-8 并以字符串编码请求体', () async {
    String? contentType;
    String? body;
    final fetch = HostFetch(
      transport: (request) async {
        contentType = request.headers['content-type'];
        body = request.body;
        return const HttpTransportResponse(statusCode: 200, body: '{}');
      },
    );

    await fetch.postJson(
      Uri.parse('https://api.deepseek.com/v1/chat/completions'),
      <String, String>{'text': '中文'},
      headers: <String, String>{'authorization': 'Bearer k'},
    );

    expect(contentType, contains('charset=utf-8'));
    expect(body, contains('中文'));
  });

  test('白名单外域名被拒绝', () async {
    final fetch = HostFetch(
      policy: const FetchPolicy(
        allowedHosts: <String>{'translate.googleapis.com'},
      ),
      transport: (request) async =>
          const HttpTransportResponse(statusCode: 200, body: '{}'),
    );
    expect(
      () => fetch.send(url: Uri.https('evil.example.com', '/')),
      throwsA(
        isA<TranslateException>().having(
          (e) => e.code,
          'code',
          'host_not_allowed',
        ),
      ),
    );
  });

  test('响应超过大小上限被拒绝', () async {
    final fetch = HostFetch(
      policy: const FetchPolicy(maxBytes: 16),
      transport: (request) async =>
          HttpTransportResponse(statusCode: 200, body: 'x' * 64),
    );
    expect(
      () => fetch.send(url: Uri.https('a.com', '/')),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'too_large'),
      ),
    );
  });

  test('超时被拒绝', () async {
    final fetch = HostFetch(
      policy: const FetchPolicy(timeout: Duration(milliseconds: 20)),
      transport: (request) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return const HttpTransportResponse(statusCode: 200, body: '{}');
      },
    );
    expect(
      () => fetch.send(url: Uri.https('a.com', '/')),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'timeout'),
      ),
    );
  });
}
