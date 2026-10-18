import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/chunker.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/translate_provider.dart';
import 'package:translate_lite/translate/translate_service.dart';

/// 记录调用次数的假 provider，用于验证缓存与分块编排。
class _EchoProvider extends TranslateProvider {
  int calls = 0;

  @override
  String get id => 'echo';

  @override
  String get displayName => 'Echo';

  @override
  Future<void> init(ProviderConfig config) async {}

  @override
  Future<TranslateResult> translate(TranslateRequest request) async {
    calls++;
    return TranslateResult(text: '[${request.text}]', providerId: id);
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  test('第二次相同请求命中缓存，不再调用 provider', () async {
    final provider = _EchoProvider();
    final registry = ProviderRegistry()..register(provider);
    final service = TranslateService(registry: registry);

    final first = await service.translate(
      'echo',
      const TranslateRequest(text: 'hi'),
    );
    final second = await service.translate(
      'echo',
      const TranslateRequest(text: 'hi'),
    );

    expect(first.text, '[hi]');
    expect(first.fromCache, isFalse);
    expect(second.fromCache, isTrue);
    expect(provider.calls, 1);
  });

  test('长文本分块后逐块调用并合并', () async {
    final provider = _EchoProvider();
    final registry = ProviderRegistry()..register(provider);
    final service = TranslateService(
      registry: registry,
      chunker: const TextChunker(maxChars: 50, minChars: 10),
    );

    final result = await service.translate(
      'echo',
      TranslateRequest(text: '句子一。' * 25),
    );

    expect(result.chunkCount, greaterThan(1));
    expect(provider.calls, result.chunkCount);
  });

  test('未注册 provider 报错', () async {
    final service = TranslateService(registry: ProviderRegistry());
    expect(
      () => service.translate('nope', const TranslateRequest(text: 'hi')),
      throwsA(
        isA<TranslateException>().having(
          (e) => e.code,
          'code',
          'unknown_provider',
        ),
      ),
    );
  });

  test('空文本直接返回，不调用 provider', () async {
    final provider = _EchoProvider();
    final service = TranslateService(
      registry: ProviderRegistry()..register(provider),
    );
    final result = await service.translate(
      'echo',
      const TranslateRequest(text: '   '),
    );
    expect(result.text, isEmpty);
    expect(provider.calls, 0);
  });

  test('OCR 行内硬换行并成一行，空行保留为段落', () async {
    final provider = _EchoProvider();
    final service = TranslateService(
      registry: ProviderRegistry()..register(provider),
    );
    final wrapped = await service.translateOcr('echo', 'Hello   \u200b\nWorld');
    expect(wrapped.text, '[Hello World]');
    final paragraph = await service.translateOcr('echo', 'Hello\n\n\nWorld');
    expect(paragraph.text, '[Hello\nWorld]');
  });
}
