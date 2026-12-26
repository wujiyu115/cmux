import 'dart:collection';

/// Byte- and entry-budgeted LRU cache for decoded image frames.
///
/// Insertion order is the recency order: a read moves the entry to the end, and
/// eviction always takes from the front. [onEvict] runs synchronously for every
/// removed value so the pipeline can dispose the underlying `ui.Image` handle.
class ChatImageLruCache<V extends Object> {
  ChatImageLruCache({
    required this.maxBytes,
    required this.maxEntries,
    this.onEvict,
  }) : assert(maxBytes >= 0),
       assert(maxEntries >= 0);

  final int maxBytes;
  final int maxEntries;
  final void Function(V value)? onEvict;

  final LinkedHashMap<String, _Entry<V>> _entries = LinkedHashMap();

  int _byteLength = 0;
  int _hits = 0;
  int _misses = 0;
  int _evictions = 0;

  int get byteLength => _byteLength;
  int get length => _entries.length;
  bool get isEmpty => _entries.isEmpty;
  bool get isNotEmpty => _entries.isNotEmpty;
  int get hits => _hits;
  int get misses => _misses;
  int get evictions => _evictions;

  bool containsKey(String key) => _entries.containsKey(key);

  V? operator [](String key) {
    final entry = _entries.remove(key);
    if (entry == null) {
      _misses++;
      return null;
    }
    _hits++;
    _entries[key] = entry; // re-insert: most recently used
    return entry.value;
  }

  /// Reads without changing recency. Used for peeking at ownership state.
  V? peek(String key) => _entries[key]?.value;

  /// Stores [value] under [key], evicting least-recently-used entries until
  /// both budgets hold. When the value itself cannot fit (`cost > maxBytes` or
  /// a zero-entry cache) it is not stored, [onEvict] is not called, and the
  /// caller keeps ownership. Otherwise the cache owns [value] until it is
  /// evicted, replaced, removed or cleared.
  bool put(String key, V value, {required int cost}) {
    _remove(key);
    if (cost > maxBytes || maxEntries == 0) return false;
    _entries[key] = _Entry(value, cost);
    _byteLength += cost;
    _trim();
    return _entries.containsKey(key);
  }

  /// Drops [key], handing the value to [onEvict].
  V? remove(String key) => _remove(key);

  void clear() {
    final values = _entries.values.map((e) => e.value).toList(growable: false);
    _entries.clear();
    _byteLength = 0;
    for (final value in values) {
      onEvict?.call(value);
    }
  }

  V? _remove(String key) {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    _byteLength -= entry.cost;
    onEvict?.call(entry.value);
    return entry.value;
  }

  void _trim() {
    while (_entries.isNotEmpty &&
        (_byteLength > maxBytes || _entries.length > maxEntries)) {
      final oldest = _entries.keys.first;
      final entry = _entries.remove(oldest)!;
      _byteLength -= entry.cost;
      _evictions++;
      onEvict?.call(entry.value);
    }
  }
}

class _Entry<V> {
  _Entry(this.value, this.cost);
  final V value;
  final int cost;
}
