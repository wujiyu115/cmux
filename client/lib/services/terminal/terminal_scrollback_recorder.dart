import 'dart:async';
import 'dart:typed_data';

import '../../utils/logging/logger.dart';
import 'terminal_scrollback_store.dart';

/// Captures one terminal pane's bounded raw PTY output stream and persists it
/// under its [key] so the pane's visible history survives app restart/crash.
///
/// Design notes:
/// - No timers: bytes accumulate in a [TerminalScrollbackBuffer] and a save is
///   triggered from [recordBytes] only once [flushThresholdBytes] have piled up,
///   plus explicit [flush]/[dispose] calls from the launch/session lifecycle.
/// - Writes are serialized on a single chain, so an older snapshot can never
///   overwrite a newer one, and store failures never propagate into the PTY hot
///   path.
/// - [loadSaved] seeds the accumulator with the restored bytes, so the first
///   flush after a restart writes the whole history instead of only the bytes
///   produced after launch.
final class TerminalScrollbackRecorder {
  TerminalScrollbackRecorder({
    required this.key,
    required this.store,
    int maxBytes = kDefaultScrollbackPersistBytes,
    int maxLines = kDefaultScrollbackPersistLines,
    int flushThresholdBytes = defaultFlushThresholdBytes,
  }) : _buffer = TerminalScrollbackBuffer(
         maxBytes: maxBytes,
         maxLines: maxLines,
       ),
       _flushThresholdBytes = flushThresholdBytes < 1 ? 1 : flushThresholdBytes;

  /// Bytes accumulated before an opportunistic background flush is queued.
  static const int defaultFlushThresholdBytes = 32 * 1024;

  final String key;
  final TerminalScrollbackStore store;
  final TerminalScrollbackBuffer _buffer;
  final int _flushThresholdBytes;

  Future<void> _writeChain = Future<void>.value();
  int _bytesSinceFlush = 0;
  bool _disposed = false;
  bool _loaded = false;
  bool _cleared = false;
  Uint8List? _savedSnapshot;

  /// Bounded bytes currently held in memory (not yet necessarily persisted).
  int get bufferedBytes => _buffer.length;

  bool get isDisposed => _disposed;

  /// Appends live PTY output. Safe to call after [dispose] (no-op).
  void recordBytes(List<int> data) {
    if (_disposed || data.isEmpty) return;
    _buffer.add(data);
    _bytesSinceFlush += data.length;
    if (_bytesSinceFlush >= _flushThresholdBytes) {
      unawaited(flush());
    }
  }

  /// Currently buffered bytes, for tests and flush snapshots.
  Uint8List snapshot() => _buffer.toBytes();

  /// Loads the previously persisted stream once and seeds the accumulator with
  /// it. Returns null when nothing usable is stored (absent or corrupt).
  Future<Uint8List?> loadSaved() async {
    if (_loaded) return _savedSnapshot;
    _loaded = true;
    try {
      final saved = await store.load(key);
      if (_cleared || _disposed || saved == null || saved.isEmpty) return null;
      _savedSnapshot = saved;
      if (_buffer.isEmpty) {
        _buffer.add(saved);
      }
      return saved;
    } on Object catch (error) {
      appLogger.w('[terminal] scrollback restore failed: $error');
      return null;
    }
  }

  /// Persists the current bounded snapshot. Never throws.
  Future<void> flush() {
    if (_bytesSinceFlush == 0) return _writeChain;
    _bytesSinceFlush = 0;
    final snapshot = _buffer.toBytes();
    if (snapshot.isEmpty) return _writeChain;
    return _enqueue(() => store.save(key, snapshot));
  }

  /// Drops the buffered stream and the persisted file. Subsequent output starts
  /// a fresh history.
  Future<void> clear() {
    // An in-flight load must not seed the next saved stream after a clear.
    _cleared = true;
    _buffer.clear();
    _bytesSinceFlush = 0;
    _savedSnapshot = null;
    _loaded = true;
    return _enqueue(() => store.delete(key));
  }

  /// Final flush. Idempotent; further [recordBytes] calls are ignored.
  Future<void> dispose() {
    if (_disposed) return _writeChain;
    _disposed = true;
    if (_bytesSinceFlush == 0) return _writeChain;
    return flush();
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _writeChain.then((_) async {
      try {
        await task();
      } on Object catch (error) {
        appLogger.w('[terminal] scrollback persist failed: $error');
      }
    });
    _writeChain = next;
    return next;
  }
}
