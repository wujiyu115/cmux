/// Short-lived cache for CLI executable lookups.
///
/// Locating a CLI spawns `where`/`which` (and maybe login shells). Those
/// lookups are expensive and repeated for every spawn, so successes are cached
/// and failures are cached only briefly so a freshly installed CLI is picked up
/// quickly.
class CliLocatorCache {
  CliLocatorCache({
    this.successTtl = const Duration(minutes: 5),
    this.failureTtl = const Duration(seconds: 15),
    DateTime Function()? clock,
    this.maxEntries = 64,
  }) : _clock = clock ?? DateTime.now;

  final Duration successTtl;
  final Duration failureTtl;
  final int maxEntries;
  final DateTime Function() _clock;
  final Map<String, _CliLocatorEntry> _entries = {};
  final Map<String, Future<String?>> _inFlight = {};

  /// Returns the cached value for [key] or runs [lookup] once, sharing the
  /// in-flight future between concurrent callers with the same key.
  ///
  /// [isValid] lets callers drop a cached hit whose target disappeared (for
  /// example a deleted binary) without waiting for the TTL.
  Future<String?> resolve(
    String key,
    Future<String?> Function() lookup, {
    bool Function(String value)? isValid,
  }) {
    final entry = _entries[key];
    if (entry != null) {
      final expired = !entry.expiresAt.isAfter(_clock());
      final invalidTarget =
          entry.value != null && isValid != null && !isValid(entry.value!);
      if (!expired && !invalidTarget) return Future.value(entry.value);
      _entries.remove(key);
    }
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final future = _load(key, lookup);
    _inFlight[key] = future;
    return future;
  }

  Future<String?> _load(String key, Future<String?> Function() lookup) async {
    String? value;
    try {
      value = await lookup();
    } on Object {
      value = null;
    } finally {
      _inFlight.remove(key);
    }
    _store(key, value);
    return value;
  }

  void _store(String key, String? value) {
    final now = _clock();
    final ttl = value == null ? failureTtl : successTtl;
    _entries[key] = _CliLocatorEntry(value, now.add(ttl));
    if (_entries.length > maxEntries) {
      _entries.removeWhere((_, entry) => !entry.expiresAt.isAfter(now));
      while (_entries.length > maxEntries) {
        _entries.remove(_entries.keys.first);
      }
    }
  }

  /// Drops every entry whose key contains [fragment] (all entries when null).
  void invalidate({String? fragment}) {
    if (fragment == null) {
      _entries.clear();
      return;
    }
    _entries.removeWhere((key, _) => key.contains(fragment));
  }

  void clear() => invalidate();
}

class _CliLocatorEntry {
  const _CliLocatorEntry(this.value, this.expiresAt);

  final String? value;
  final DateTime expiresAt;
}
