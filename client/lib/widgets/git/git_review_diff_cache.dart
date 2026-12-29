// On-demand diff loading shared by the combined review dialog and the
// commit-history / branch-compare panel.
//
// A [GitDiffCache] keeps the unified diff text (or failure) for each logical
// entry, loads entries only when asked, and caps how many git subprocesses run
// at once so a long change list does not spawn a dozen `git diff` calls the
// moment the panel opens.

import 'package:flutter/foundation.dart';

import '../../services/git/git_service.dart' show GitException;

/// Loads the unified diff text for one entry.
typedef GitDiffLoader = Future<String> Function();

/// Localized failure raised by a loader when the diff cannot be produced.
class GitReviewDiffFailure implements Exception {
  GitReviewDiffFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Settled result for one cache entry.
@immutable
class GitDiffEntry {
  const GitDiffEntry.data(this.text) : error = null;

  const GitDiffEntry.error(this.error) : text = null;

  /// Unified diff text; null when [error] is set.
  final String? text;

  /// Human-readable failure message; null on success.
  final String? error;

  bool get isError => error != null;
}

/// Caches unified diffs keyed by caller-chosen strings (e.g. `staged:path`).
///
/// [onChanged] fires after an entry settles so owners can rebuild. Callers must
/// not call [ensure] from inside a build — schedule it post-frame.
class GitDiffCache {
  GitDiffCache({required this.onChanged, this.maxConcurrent = 2});

  /// Notifies the owner that an entry settled (or was invalidated).
  final VoidCallback onChanged;

  /// Maximum number of loaders in flight simultaneously.
  final int maxConcurrent;

  final Map<String, GitDiffEntry> _entries = {};
  final Map<String, GitDiffLoader> _loaders = {};
  final List<String> _queue = [];
  final Set<String> _inFlight = {};
  int _generation = 0;
  bool _disposed = false;

  /// Settled entry for [key], or null when it was never requested / is loading.
  GitDiffEntry? entry(String key) {
    final value = _entries.remove(key);
    if (value != null) _entries[key] = value;
    return value;
  }

  // A long session browsing hundreds of files should not retain every patch.
  void _settle(String key, GitDiffEntry entry) {
    _entries[key] = entry;
    while (_entries.length > 64) {
      _entries.remove(_entries.keys.first);
    }
    _loaders.remove(key);
    _inFlight.remove(key);
    onChanged();
  }

  /// True while [key] is queued, loading, or already settled.
  bool isKnown(String key) =>
      _loaders.containsKey(key) || _entries.containsKey(key);

  /// Queues a load for [key] unless it is already pending or settled.
  ///
  /// Returns true when the request was accepted.
  bool ensure(String key, GitDiffLoader loader) {
    if (_disposed) return false;
    if (_loaders.containsKey(key) || _entries.containsKey(key)) return false;
    _loaders[key] = loader;
    _queue.add(key);
    _pump();
    return true;
  }

  /// Drops the settled result for [key] and reloads it.
  void reload(String key, GitDiffLoader loader) {
    if (_disposed) return;
    _entries.remove(key);
    _loaders.remove(key);
    _queue.remove(key);
    _inFlight.remove(key);
    ensure(key, loader);
    onChanged();
  }

  /// Forgets every entry (status refresh, repo-root switch, base branch change).
  ///
  /// In-flight loads are abandoned by generation and never write back.
  void invalidateAll() {
    _generation++;
    _entries.clear();
    _loaders.clear();
    _queue.clear();
    _inFlight.clear();
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _entries.clear();
    _loaders.clear();
    _queue.clear();
    _inFlight.clear();
  }

  void _pump() {
    while (!_disposed &&
        _inFlight.length < maxConcurrent &&
        _queue.isNotEmpty) {
      final key = _queue.removeAt(0);
      final loader = _loaders[key];
      if (loader == null) continue;
      _inFlight.add(key);
      final generation = _generation;
      () async {
        try {
          final text = await loader();
          if (_disposed || generation != _generation || _loaders[key] != loader)
            return;
          _settle(key, GitDiffEntry.data(text));
        } catch (e) {
          if (_disposed || generation != _generation || _loaders[key] != loader)
            return;
          _settle(key, GitDiffEntry.error(_describe(e)));
        }
        if (!_disposed && generation == _generation) _pump();
      }();
    }
  }

  static String _describe(Object error) {
    if (error is GitException) return error.message;
    return error.toString();
  }
}
