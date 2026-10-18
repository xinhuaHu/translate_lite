import 'package:flutter_test/flutter_test.dart';
import 'package:translate_lite/translate/models.dart';
import 'package:translate_lite/translate/translate_cache.dart';

void main() {
  const result = TranslateResult(text: '你好', providerId: 'google');

  test('命中后返回缓存', () {
    final cache = TranslateCache();
    expect(cache.get('k'), isNull);
    cache.put('k', result);
    expect(cache.get('k')?.text, '你好');
    expect(cache.hits, 1);
    expect(cache.misses, 1);
  });

  test('超过 TTL 失效', () {
    var now = DateTime(2026, 1, 1);
    final cache = TranslateCache(
      ttl: const Duration(minutes: 5),
      clock: () => now,
    );
    cache.put('k', result);
    now = now.add(const Duration(minutes: 6));
    expect(cache.get('k'), isNull);
  });

  test('LRU 淘汰最旧条目', () {
    final cache = TranslateCache(maxEntries: 2);
    cache.put('a', result);
    cache.put('b', result);
    cache.get('a');
    cache.put('c', result);
    expect(cache.length, 2);
    expect(cache.get('b'), isNull);
    expect(cache.get('a'), isNotNull);
  });
}
