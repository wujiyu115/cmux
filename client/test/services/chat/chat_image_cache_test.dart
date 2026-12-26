import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_image_cache.dart';

void main() {
  test('evicts by entry count and reports hits/misses', () {
    final evicted = <String>[];
    final cache = ChatImageLruCache<String>(
      maxBytes: 1000,
      maxEntries: 2,
      onEvict: evicted.add,
    );
    expect(cache.put('a', 'A', cost: 10), isTrue);
    expect(cache.put('b', 'B', cost: 10), isTrue);
    expect(cache.put('c', 'C', cost: 10), isTrue);
    expect(evicted, ['A']);
    expect(cache.length, 2);
    expect(cache['a'], isNull);
    expect(cache['b'], 'B');
    expect(cache.misses, 1);
    expect(cache.hits, 1);
    expect(cache.byteLength, 20);
  });

  test('evicts by byte budget in LRU order', () {
    final evicted = <String>[];
    final cache = ChatImageLruCache<String>(
      maxBytes: 25,
      maxEntries: 10,
      onEvict: evicted.add,
    );
    cache.put('a', 'A', cost: 10);
    cache.put('b', 'B', cost: 10);
    // Touch 'a' so 'b' becomes least recently used.
    expect(cache['a'], 'A');
    cache.put('c', 'C', cost: 10);
    expect(evicted, ['B']);
    expect(cache.containsKey('a'), isTrue);
    expect(cache.containsKey('b'), isFalse);
    expect(cache.byteLength, 20);
    cache.put('d', 'D', cost: 25);
    expect(cache.length, 1);
    expect(cache.containsKey('d'), isTrue);
    expect(cache.byteLength, 25);
    expect(evicted, ['B', 'A', 'C']);
  });

  test(
    'rejects a value larger than the whole byte budget without evicting',
    () {
      final evicted = <String>[];
      final cache = ChatImageLruCache<String>(
        maxBytes: 20,
        maxEntries: 4,
        onEvict: evicted.add,
      );
      cache.put('a', 'A', cost: 20);
      expect(cache.put('big', 'BIG', cost: 21), isFalse);
      expect(evicted, isEmpty);
      expect(cache['a'], 'A');
      expect(cache.containsKey('big'), isFalse);
    },
  );

  test('replacing a key keeps the byte total accurate', () {
    final cache = ChatImageLruCache<String>(maxBytes: 100, maxEntries: 10);
    cache.put('a', 'A', cost: 30);
    cache.put('a', 'A2', cost: 40);
    expect(cache.byteLength, 40);
    expect(cache.length, 1);
    expect(cache['a'], 'A2');
  });

  test('remove and clear run onEvict once per value', () {
    final evicted = <String>[];
    final cache = ChatImageLruCache<String>(
      maxBytes: 100,
      maxEntries: 10,
      onEvict: evicted.add,
    );
    cache.put('a', 'A', cost: 1);
    cache.put('b', 'B', cost: 1);
    cache.remove('a');
    expect(evicted, ['A']);
    expect(cache.byteLength, 1);
    cache.clear();
    expect(evicted, ['A', 'B']);
    expect(cache.byteLength, 0);
    expect(cache.isEmpty, isTrue);
  });

  test('peek does not change recency', () {
    final cache = ChatImageLruCache<String>(maxBytes: 100, maxEntries: 10);
    cache.put('a', 'A', cost: 1);
    cache.put('b', 'B', cost: 1);
    expect(cache.peek('a'), 'A');
    expect(cache.hits, 0);
    expect(cache.misses, 0);
  });
}
