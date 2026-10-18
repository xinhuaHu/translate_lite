import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/host_fetch.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/providers/ai_translate_provider.dart';
import 'package:translate_lite/translate/providers/bing_translate_provider.dart';
import 'package:translate_lite/translate/providers/google_translate_provider.dart';

HostFetch fakeFetch(String body, {int statusCode = 200}) => HostFetch(
  transport: (request) async =>
      HttpTransportResponse(statusCode: statusCode, body: body),
);

void main() {
  const request = TranslateRequest(text: 'Hello', from: 'en', to: 'zh-CN');

  test('Google 解析多段译文', () async {
    final provider = GoogleTranslateProvider(
      fetch: fakeFetch('[[["你好","Hello",null,null,10]],null,"en"]'),
    );
    final result = await provider.translate(request);
    expect(result.text, '你好');
    expect(result.detectedSource, 'en');
  });

  test('Bing 需要 apiKey', () async {
    final provider = BingTranslateProvider(fetch: fakeFetch('[]'));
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

  test('Bing 解析译文与检测语言', () async {
    final provider = BingTranslateProvider(
      fetch: fakeFetch(
        '[{"detectedLanguage":{"language":"en"},"translations":[{"text":"你好","to":"zh-CN"}]}]',
      ),
    );
    await provider.init(
      const ProviderConfig(<String, String>{
        'apiKey': 'k',
        'region': 'eastasia',
      }),
    );
    final result = await provider.translate(request);
    expect(result.text, '你好');
    expect(result.detectedSource, 'en');
  });

  test('AI max_tokens 被限制在 1500 以内', () async {
    late Map<String, dynamic> sent;
    final provider = AiTranslateProvider(
      fetch: HostFetch(
        transport: (r) async {
          sent = <String, dynamic>{'body': r.body};
          return const HttpTransportResponse(
            statusCode: 200,
            body: '{"choices":[{"message":{"content":" 你好 "}}]}',
          );
        },
      ),
    );
    await provider.init(
      const ProviderConfig(<String, String>{
        'apiKey': 'k',
        'maxTokens': '9999',
      }),
    );
    final result = await provider.translate(request);
    expect(result.text, '你好');
    expect(sent['body'], contains('"max_tokens":1500'));
    expect(sent['body'], contains('"model":"gpt-4o-mini"'));
  });

  test('非 2xx 抛异常', () async {
    final provider = GoogleTranslateProvider(
      fetch: fakeFetch('oops', statusCode: 429),
    );
    expect(
      () => provider.translate(request),
      throwsA(
        isA<TranslateException>().having((e) => e.code, 'code', 'http_429'),
      ),
    );
  });
}
