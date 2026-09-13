import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';

void main() {
  test('白名单外域名被拒绝', () async {
    final fetch = HostFetch(
      policy: const FetchPolicy(allowedHosts: <String>{'translate.googleapis.com'}),
      transport: (request) async => const HttpTransportResponse(statusCode: 200, body: '{}'),
    );
    expect(
      () => fetch.send(url: Uri.https('evil.example.com', '/')),
      throwsA(isA<TranslateException>().having((e) => e.code, 'code', 'host_not_allowed')),
    );
  });

  test('响应超过大小上限被拒绝', () async {
    final fetch = HostFetch(
      policy: const FetchPolicy(maxBytes: 16),
      transport: (request) async => HttpTransportResponse(statusCode: 200, body: 'x' * 64),
    );
    expect(
      () => fetch.send(url: Uri.https('a.com', '/')),
      throwsA(isA<TranslateException>().having((e) => e.code, 'code', 'too_large')),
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
      throwsA(isA<TranslateException>().having((e) => e.code, 'code', 'timeout')),
    );
  });
}
