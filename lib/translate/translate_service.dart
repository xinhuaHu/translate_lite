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
  }) : fetch = fetch ?? HostFetch(),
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
      throw TranslateException(
        '未注册的 provider: $providerId',
        code: 'unknown_provider',
      );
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

  /// 按优先级依次尝试多个 provider，前一个失败（网络/超时/端点不可达）就换下一个。
  ///
  /// [skip] 用来跳过没配好的引擎（比如 AI 没填 key），不会把它算成失败。
  Future<TranslateResult> translateWithFallback(
    List<String> chain,
    TranslateRequest request, {
    bool useCache = true,
    bool Function(String providerId)? skip,
  }) async {
    TranslateException? lastError;
    final tried = <String>[];

    for (final providerId in chain) {
      if (registry.byId(providerId) == null) continue;
      if (skip != null && skip(providerId)) continue;
      tried.add(providerId);
      try {
        return await translate(providerId, request, useCache: useCache);
      } on TranslateException catch (e) {
        // 配置类错误（缺 key）不该拿来说"服务不可用"，但也不该中断链条
        if (e.code == 'missing_api_key') continue;
        lastError = e;
      }
    }

    if (lastError != null) throw lastError;
    throw TranslateException(
      tried.isEmpty ? '没有可用的翻译引擎（请先在设置里配置）' : '所有翻译引擎都失败了：${tried.join(' → ')}',
      code: 'no_provider',
    );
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
