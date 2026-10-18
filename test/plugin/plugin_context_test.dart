import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/plugin/plugin_context.dart';
import 'package:translate_lite/plugin/plugin_manifest.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';

PluginManifest buildManifest({
  List<String> network = const <String>[],
  int timeoutMs = 5000,
}) {
  return PluginManifest.parse(
    jsonEncode(<String, Object>{
      'id': 'demo',
      'entry': 'index.js',
      'permissions': <String, Object>{
        'network': network,
        'timeoutMs': timeoutMs,
        'maxResponseChars': 16,
      },
    }),
    directoryName: 'demo',
  );
}

HostFetch okFetch(
  String body, {
  Duration hostTimeout = const Duration(seconds: 30),
}) => HostFetch(
  policy: FetchPolicy(timeout: hostTimeout),
  transport: (request) async =>
      HttpTransportResponse(statusCode: 200, body: body),
);

void main() {
  test('未授权域名被拒绝', () async {
    final context = PluginContext(
      manifest: buildManifest(),
      fetch: okFetch('ok'),
    );
    expect(
      () => context.fetchText('https://api.example.com/v1'),
      throwsA(
        isA<TranslateException>().having(
          (e) => e.code,
          'code',
          'host_not_allowed',
        ),
      ),
    );
  });

  test('授权域名可访问', () async {
    final context = PluginContext(
      manifest: buildManifest(network: <String>['api.example.com']),
      fetch: okFetch('{"ok":true}'),
    );
    expect(
      await context.fetchText('https://api.example.com/v1'),
      '{"ok":true}',
    );
  });

  test('返回体超过插件上限被拒绝', () async {
    final context = PluginContext(
      manifest: buildManifest(network: <String>['api.example.com']),
      fetch: okFetch('x' * 64),
    );
    expect(
      () => context.fetchText('https://api.example.com/v1'),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'too_large'),
      ),
    );
  });

  test('非 http(s) 协议被拒绝', () async {
    final context = PluginContext(
      manifest: buildManifest(network: <String>['api.example.com']),
      fetch: okFetch('ok'),
    );
    expect(
      () => context.fetchText('file:///etc/passwd'),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'bad_scheme'),
      ),
    );
  });

  test('插件超时不超过宿主超时，取更小值', () async {
    final fetch = HostFetch(
      policy: const FetchPolicy(timeout: Duration(milliseconds: 40)),
      transport: (request) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return const HttpTransportResponse(statusCode: 200, body: 'late');
      },
    );
    final context = PluginContext(
      manifest: buildManifest(
        network: <String>['api.example.com'],
        timeoutMs: 60000,
      ),
      fetch: fetch,
    );
    expect(
      () => context.fetchText('https://api.example.com/v1'),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'timeout'),
      ),
    );
  });

  test('log 写入宿主日志缓冲', () {
    final context = PluginContext(
      manifest: buildManifest(),
      fetch: okFetch('ok'),
    );
    context.log('hello');
    expect(context.logMessages, <String>['hello']);
    expect(context.logs.single.pluginId, 'demo');
  });
}
