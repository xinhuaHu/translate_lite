import 'models.dart';

class _Entry {
  _Entry(this.result, this.storedAt);

  final TranslateResult result;
  final DateTime storedAt;
}

/// 相同文本 + 语言 + provider + 模型 + prompt 命中缓存直接返回。
/// 内存 LRU + TTL，不做磁盘持久化。
class TranslateCache {
  TranslateCache({
    this.maxEntries = 256,
    this.ttl = const Duration(hours: 12),
    DateTime Function()? clock,
  })  : assert(maxEntries > 0),
        _clock = clock ?? DateTime.now;

  final int maxEntries;
  final Duration ttl;
  final DateTime Function() _clock;
  final Map<String, _Entry> _entries = <String, _Entry>{};

  int _hits = 0;
  int _misses = 0;

  int get hits => _hits;
  int get misses => _misses;
  int get length => _entries.length;
  double get hitRate => (_hits + _misses) == 0 ? 0 : _hits / (_hits + _misses);

  TranslateResult? get(String key) {
    final entry = _entries[key];
    if (entry == null) {
      _misses++;
      return null;
    }
    if (_clock().difference(entry.storedAt) > ttl) {
      _entries.remove(key);
      _misses++;
      return null;
    }
    // LRU：命中后移到队尾
    _entries
      ..remove(key)
      ..[key] = entry;
    _hits++;
    return entry.result;
  }

  void put(String key, TranslateResult result) {
    _entries
      ..remove(key)
      ..[key] = _Entry(result, _clock());
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void clear() {
    _entries.clear();
    _hits = 0;
    _misses = 0;
  }
}
