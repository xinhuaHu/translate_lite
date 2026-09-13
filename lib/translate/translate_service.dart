import 'chunker.dart';
import 'host_fetch.dart';
import 'models.dart';
import 'translate_cache.dart';
import 'translate_provider.dart';

/// 编排层：缓存 -> 分块 -> provider -> 合并。
/// 宿主侧唯一的翻译入口。
class TranslateService {
  TranslateService({
    required this.registry,
    HostFetch? fetch,
    TranslateCache? cache,
    TextChunker? chunker,
  })  : fetch = fetch ?? HostFetch(),
        cache = cache ?? TranslateCache(),
        chunker = chunker ?? const TextChunker();

  final ProviderRegistry registry;
  final HostFetch fetch;
  final TranslateCache cache;
  final TextChunker chunker;

  Future<TranslateResult> translate(
    String providerId,
    TranslateRequest request, {
    bool useCache = true,
  }) async {
    final provider = registry.byId(providerId);
    if (provider == null) {
      throw TranslateException('未注册的 provider: $providerId', code: 'unknown_provider');
    }
    if (request.text.trim().isEmpty) {
      return TranslateResult(text: '', providerId: providerId);
    }

    final key = '$providerId|${request.cacheKey}';
    if (useCache) {
      final hit = cache.get(key);
      if (hit != null) {
        return TranslateResult(
          text: hit.text,
          providerId: hit.providerId,
          detectedSource: hit.detectedSource,
          fromCache: true,
          chunkCount: hit.chunkCount,
        );
      }
    }

    final chunks = chunker.split(request.text);
    final parts = <String>[];
    String? detected;
    for (final chunk in chunks) {
      final result = await provider.translate(request.replaceText(chunk));
      parts.add(result.text);
      detected ??= result.detectedSource;
    }

    final merged = TranslateResult(
      text: chunker.merge(parts),
      providerId: providerId,
      detectedSource: detected,
      chunkCount: chunks.length,
    );
    if (useCache) cache.put(key, merged);
    return merged;
  }

  /// OCR 场景：先本地轻量纠错，再送 provider。
  Future<TranslateResult> translateOcr(
    String providerId,
    String text, {
    String from = 'auto',
    String to = 'zh-CN',
  }) {
    return translate(
      providerId,
      TranslateRequest(
        text: normalizeOcrText(text),
        from: from,
        to: to,
        scene: TranslateScene.ocr,
      ),
    );
  }

  /// 轻量纠错：去零宽字符、行内硬换行并成空格、空行保留为段落。
  static String normalizeOcrText(String text) {
    const paragraphMark = '\u0000';
    return text
        .replaceAll('\u200b', '')
        .replaceAll('\ufeff', '')
        .replaceAll(RegExp(r'\n{2,}'), paragraphMark)
        .replaceAll('\n', ' ')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(paragraphMark, '\n')
        .split('\n')
        .map((line) => line.trim())
        .join('\n')
        .trim();
  }
}
