import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/ai_presets.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/providers/ai_translate_provider.dart';

/// 记录请求体、按脚本返回响应的假传输层。
class _Recorder {
  final List<Map<String, dynamic>> bodies = <Map<String, dynamic>>[];
  final List<Map<String, String>> headers = <Map<String, String>>[];
  final List<String> urls = <String>[];
  int calls = 0;
  String reply = '{"choices":[{"message":{"content":"你好"}}]}';
  int statusCode = 200;
  final List<int> statusQueue = <int>[];

  HostFetch get fetch => HostFetch(
    transport: (request) async {
      calls++;
      urls.add(request.url.toString());
      headers.add(request.headers);
      bodies.add(jsonDecode(request.body ?? '{}') as Map<String, dynamic>);
      final status = statusQueue.isEmpty ? statusCode : statusQueue.removeAt(0);
      return HttpTransportResponse(statusCode: status, body: reply);
    },
  );
}

void main() {
  const request = TranslateRequest(text: 'hello', from: 'en', to: 'zh-CN');

  test('默认请求体：模型、max_tokens、temperature、system 提示', () async {
    final recorder = _Recorder();
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(
      const ProviderConfig(<String, String>{'apiKey': 'sk-1'}),
    );
    final result = await provider.translate(request);

    expect(result.text, '你好');
    expect(recorder.urls.single, AiTranslateProvider.defaultBaseUrl);
    final body = recorder.bodies.single;
    expect(body['model'], 'gpt-4o-mini');
    expect(body['max_tokens'], 800);
    expect(body['temperature'], 0.2);

    final messages = body['messages'] as List<dynamic>;
    expect(messages.first['role'], 'system');
    expect(messages.first['content'] as String, contains('zh-CN'));
    expect(messages.last['role'], 'user');
    expect(messages.last['content'], 'hello');
    expect(recorder.headers.single['authorization'], 'Bearer sk-1');
  });

  test('推理模型改用 max_completion_tokens，且不发 system / temperature', () async {
    final recorder = _Recorder()
      ..reply = '{"choices":[{"message":{"content":"你好"}}]}';
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(
      const ProviderConfig(<String, String>{
        'apiKey': 'sk-1',
        'model': 'o3-mini',
      }),
    );
    await provider.translate(request);

    final body = recorder.bodies.single;
    expect(body.containsKey('max_tokens'), isFalse);
    expect(body['max_completion_tokens'], 800);
    expect(body.containsKey('temperature'), isFalse);
    final messages = body['messages'] as List<dynamic>;
    expect(messages.length, 1, reason: '推理模型不吃 system 角色');
  });

  test('max_tokens 上限 1500，temperature 夹在 0~1', () async {
    final recorder = _Recorder();
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(
      const ProviderConfig(<String, String>{
        'apiKey': 'k',
        'maxTokens': '9999',
        'temperature': '3',
      }),
    );
    await provider.translate(request);
    expect(recorder.bodies.single['max_tokens'], 1500);
    expect(recorder.bodies.single['temperature'], 1.0);
  });

  test('自定义 baseUrl 与 model 会带上', () async {
    final recorder = _Recorder();
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(
      const ProviderConfig(<String, String>{
        'apiKey': 'k',
        'baseUrl': 'https://api.deepseek.com/v1/chat/completions',
        'model': 'deepseek-chat',
      }),
    );
    await provider.translate(request);
    expect(recorder.urls.single, contains('api.deepseek.com'));
    expect(recorder.bodies.single['model'], 'deepseek-chat');
  });

  test('本地端点不需要 apiKey', () async {
    final recorder = _Recorder();
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(
      const ProviderConfig(<String, String>{
        'baseUrl': 'http://127.0.0.1:11434/v1/chat/completions',
        'model': 'qwen2.5:7b',
      }),
    );
    expect(provider.requiresApiKey, isFalse);
    await provider.translate(request);
    expect(recorder.calls, 1);
    expect(recorder.headers.single.containsKey('authorization'), isFalse);
  });

  test('远程端点缺 key 报 missing_api_key', () async {
    final provider = AiTranslateProvider(fetch: _Recorder().fetch);
    await provider.init(const ProviderConfig());
    expect(provider.requiresApiKey, isTrue);
    expect(
      () => provider.translate(request),
      throwsA(
        isA<TranslateException>().having(
          (e) => e.code,
          'code',
          'missing_api_key',
        ),
      ),
    );
  });

  test('OCR 场景的系统提示要求顺带纠错', () async {
    final recorder = _Recorder();
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(const ProviderConfig(<String, String>{'apiKey': 'k'}));
    await provider.translate(
      const TranslateRequest(
        text: 'he1lo',
        to: 'zh-CN',
        scene: TranslateScene.ocr,
      ),
    );
    final system =
        (recorder.bodies.single['messages'] as List<dynamic>).first['content']
            as String;
    expect(system.toLowerCase(), contains('ocr'));
  });

  test('清理模型加的外壳：代码围栏、译文前缀、整体引号', () async {
    for (final raw in <String>['```text\n你好\n```', '译文：你好', '"你好"', '“你好”']) {
      final recorder = _Recorder()
        ..reply = jsonEncode(<String, Object>{
          'choices': <Object>[
            <String, Object>{
              'message': <String, Object>{'content': raw},
            },
          ],
        });
      final provider = AiTranslateProvider(fetch: recorder.fetch);
      await provider.init(
        const ProviderConfig(<String, String>{'apiKey': 'k'}),
      );
      final result = await provider.translate(request);
      expect(result.text, '你好', reason: '原始返回：$raw');
    }
  });

  test('429 会重试一次', () async {
    final recorder = _Recorder()..statusQueue.addAll(<int>[429, 200]);
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(const ProviderConfig(<String, String>{'apiKey': 'k'}));
    final result = await provider.translate(request);
    expect(result.text, '你好');
    expect(recorder.calls, 2);
  });

  test('非 2xx 抛出带服务端错误信息的异常', () async {
    final recorder = _Recorder()
      ..statusCode = 401
      ..reply = '{"error":{"message":"Invalid API key"}}';
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(
      const ProviderConfig(<String, String>{'apiKey': 'bad'}),
    );
    expect(
      () => provider.translate(request),
      throwsA(
        isA<TranslateException>()
            .having((e) => e.code, 'code', 'http_401')
            .having((e) => e.message, 'message', contains('Invalid API key')),
      ),
    );
  });

  test('自定义用户模板可替换 {text} 与 {to}', () async {
    final recorder = _Recorder();
    final provider = AiTranslateProvider(fetch: recorder.fetch);
    await provider.init(
      const ProviderConfig(<String, String>{
        'apiKey': 'k',
        'userTemplate': '把 {text} 翻成 {to}',
      }),
    );
    await provider.translate(request);
    final messages = recorder.bodies.single['messages'] as List<dynamic>;
    expect(messages.last['content'], '把 hello 翻成 zh-CN');
  });

  test('预设表齐全且自定义项留空', () {
    expect(
      kAiPresets.map((p) => p.id),
      containsAll(<String>['openai', 'deepseek', 'ollama', 'custom']),
    );
    expect(presetById('custom')!.baseUrl, isEmpty);
    expect(
      presetForBaseUrl('https://api.deepseek.com/v1/chat/completions')?.id,
      'deepseek',
    );
    expect(
      presetForBaseUrl('https://unknown.example/v1/chat/completions'),
      isNull,
    );
    expect(presetById('ollama')!.needsKey, isFalse);
  });
}
