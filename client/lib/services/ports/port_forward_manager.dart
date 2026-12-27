import 'dart:async';
import 'dart:io';

import '../../models/port_forward.dart';
import 'port_forward_transport.dart';

/// Resolves whether a local `host:port` is free to bind. Injectable so tests
/// never bind real sockets.
typedef PortAvailabilityProbe = Future<bool> Function(String host, int port);

/// Default probe: tries a loopback-class `ServerSocket.bind` and closes it.
Future<bool> probeLocalPortAvailable(String host, int port) async {
  if (port < PortForwardConfig.minPort || port > PortForwardConfig.maxPort) {
    return false;
  }
  ServerSocket? socket;
  try {
    socket = await ServerSocket.bind(host, port, shared: false);
    return true;
  } catch (_) {
    return false;
  } finally {
    try {
      await socket?.close();
    } catch (_) {
      // Ignore teardown errors.
    }
  }
}

/// Owns the lifecycle of every requested port forward.
///
/// * `start` / `stop` / `remove` / `dispose` are serialized on an internal
///   queue, so concurrent requests never interleave transport calls.
/// * `localPort == 0` lets the transport pick a port; a busy requested port is
///   re-allocated from the next free port (bounded scan) and retried.
/// * When the transport reports connection loss, every active handle is closed
///   and its entry marked [PortForwardStatus.failed].
class PortForwardManager {
  PortForwardManager({
    required PortForwardTransport transport,
    PortAvailabilityProbe? isPortAvailable,
    int maxPortScan = 20,
    DateTime Function()? now,
  }) : _transport = transport,
       _isPortAvailable = isPortAvailable ?? probeLocalPortAvailable,
       _maxPortScan = maxPortScan < 1 ? 1 : maxPortScan,
       _now = now ?? DateTime.now {
    _connectionSub = _transport.connectionLost.listen(
      _onConnectionLost,
      onError: _onConnectionLost,
    );
  }

  final PortForwardTransport _transport;
  final PortAvailabilityProbe _isPortAvailable;
  final int _maxPortScan;
  final DateTime Function() _now;

  final Map<String, PortForwardEntry> _entries = <String, PortForwardEntry>{};
  final Map<String, PortForwardHandle> _handles = <String, PortForwardHandle>{};
  final StreamController<List<PortForwardEntry>> _entriesController =
      StreamController<List<PortForwardEntry>>.broadcast();

  StreamSubscription<Object?>? _connectionSub;
  Future<void> _queue = Future<void>.value();
  int _sequence = 0;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  /// Snapshot of every known entry (insertion order, includes stopped/failed).
  List<PortForwardEntry> get entries =>
      List<PortForwardEntry>.unmodifiable(_entries.values);

  /// Emits after every entry mutation.
  Stream<List<PortForwardEntry>> get entriesStream => _entriesController.stream;

  int get activeCount => _entries.values
      .where(
        (entry) =>
            entry.status == PortForwardStatus.active ||
            entry.status == PortForwardStatus.starting,
      )
      .length;

  /// Starts a forward and returns its resulting entry.
  ///
  /// A transport/bind failure is reported as an entry with
  /// [PortForwardStatus.failed] and a technical [PortForwardEntry.error] —
  /// this method only throws [StateError] when the manager is disposed.
  Future<PortForwardEntry> start(PortForwardConfig config) {
    return _serialize(() async {
      if (_disposed) {
        throw StateError('PortForwardManager is disposed');
      }
      final validation = config.validationError;
      if (validation != null) {
        throw PortForwardException('Invalid forward config: $validation');
      }
      final id = 'fwd-${++_sequence}';
      var entry = PortForwardEntry(
        id: id,
        config: config,
        status: PortForwardStatus.starting,
      );
      _put(entry);
      try {
        final candidates = await _localPortCandidates(config);
        PortForwardHandle? handle;
        int? boundPort;
        Object? lastError;
        for (final candidate in candidates) {
          try {
            handle = await _openHandle(config, candidate);
            boundPort = handle.boundPort;
            break;
          } catch (error) {
            lastError = error;
          }
        }
        if (handle == null) {
          throw PortForwardException(
            _describeError(lastError ?? 'forward could not be started'),
          );
        }
        _handles[id] = handle;
        entry = entry.copyWith(
          status: PortForwardStatus.active,
          boundLocalPort: boundPort,
          startedAt: _now(),
          clearError: true,
        );
        _put(entry);
        return entry;
      } on Object catch (error) {
        final failed = entry.copyWith(
          status: PortForwardStatus.failed,
          error: _describeError(error),
        );
        _put(failed);
        return failed;
      }
    });
  }

  /// Stops one forward (no-op for unknown ids). Returns the final entry state.
  Future<PortForwardEntry?> stop(String id) {
    return _serialize(() async {
      final entry = _entries[id];
      if (entry == null) return null;
      if (entry.status == PortForwardStatus.stopped ||
          entry.status == PortForwardStatus.stopping) {
        return entry;
      }
      _put(entry.copyWith(status: PortForwardStatus.stopping));
      final handle = _handles.remove(id);
      String? error;
      try {
        await handle?.close();
      } catch (caught) {
        error = _describeError(caught);
      }
      final stopped = entry.copyWith(
        status: PortForwardStatus.stopped,
        error: error,
        clearError: error == null,
      );
      _put(stopped);
      return stopped;
    });
  }

  /// Closes (if needed) and forgets one entry.
  Future<void> remove(String id) {
    return _serialize(() async {
      final handle = _handles.remove(id);
      if (handle != null) {
        try {
          await handle.close();
        } catch (_) {
          // Best effort cleanup.
        }
      }
      if (_entries.remove(id) != null) {
        _emitEntries();
      }
    });
  }

  /// Closes every handle and releases the stream. Idempotent.
  Future<void> dispose() {
    if (_disposed) return Future<void>.value();
    _disposed = true;
    return _serialize(() async {
      final sub = _connectionSub;
      _connectionSub = null;
      try {
        await sub?.cancel();
      } catch (_) {
        // Ignore teardown errors.
      }
      final handles = List<PortForwardHandle>.of(_handles.values);
      _handles.clear();
      for (final handle in handles) {
        try {
          await handle.close();
        } catch (_) {
          // Best effort cleanup.
        }
      }
      try {
        await _transport.dispose();
      } catch (_) {
        // Best effort cleanup.
      }
      for (final id in _entries.keys.toList(growable: false)) {
        final entry = _entries[id]!;
        if (!entry.status.isTerminal) {
          _entries[id] = entry.copyWith(
            status: PortForwardStatus.stopped,
            error: 'disposed',
          );
        }
      }
      _emitEntries();
      if (!_entriesController.isClosed) {
        // Broadcast stream close futures can stay pending while a canceled
        // listener is torn down; cleanup above is already awaited, so trigger
        // the close without blocking callers.
        unawaited(_entriesController.close());
      }
    });
  }

  Future<List<int>> _localPortCandidates(PortForwardConfig config) async {
    if (config.direction == PortForwardDirection.remoteToLocal) {
      // The local side is only a dial target; nothing is bound locally.
      return <int>[config.localPort];
    }
    final requested = config.localPort;
    if (requested == 0) {
      // Let the transport/OS pick an ephemeral port.
      return <int>[0];
    }
    if (await _safeIsAvailable(config.localHost, requested)) {
      return <int>[requested];
    }
    final candidates = <int>[];
    for (var step = 1; step <= _maxPortScan; step++) {
      final candidate = requested + step;
      if (candidate > PortForwardConfig.maxPort) break;
      if (await _safeIsAvailable(config.localHost, candidate)) {
        candidates.add(candidate);
        if (candidates.length >= 3) break;
      }
    }
    if (candidates.isEmpty) {
      throw PortForwardException(
        'Local port $requested is already in use and no free port was found',
      );
    }
    return candidates;
  }

  Future<bool> _safeIsAvailable(String host, int port) async {
    try {
      return await _isPortAvailable(host, port);
    } catch (_) {
      return false;
    }
  }

  Future<PortForwardHandle> _openHandle(
    PortForwardConfig config,
    int localPort,
  ) {
    switch (config.direction) {
      case PortForwardDirection.localToRemote:
        return _transport.forwardLocal(
          localHost: config.localHost,
          localPort: localPort,
          remoteHost: config.remoteHost,
          remotePort: config.remotePort,
        );
      case PortForwardDirection.remoteToLocal:
        return _transport.forwardRemote(
          remoteHost: config.remoteHost,
          remotePort: config.remotePort,
          localHost: config.localHost,
          localPort: localPort,
        );
    }
  }

  void _onConnectionLost(Object? reason) {
    if (_disposed) return;
    unawaited(_handleConnectionLost(reason));
  }

  Future<void> _handleConnectionLost(Object? reason) {
    return _serialize(() async {
      if (_disposed) return;
      final detail = 'connection lost: ${reason ?? 'unknown'}';
      final handles = List<PortForwardHandle>.of(_handles.values);
      _handles.clear();
      for (final handle in handles) {
        try {
          await handle.close();
        } catch (_) {
          // Best effort cleanup.
        }
      }
      var changed = false;
      for (final id in _entries.keys.toList(growable: false)) {
        final entry = _entries[id]!;
        if (!entry.status.isTerminal) {
          _entries[id] = entry.copyWith(
            status: PortForwardStatus.failed,
            error: detail,
          );
          changed = true;
        }
      }
      if (changed) _emitEntries();
    });
  }

  void _put(PortForwardEntry entry) {
    _entries[entry.id] = entry;
    _emitEntries();
  }

  void _emitEntries() {
    if (_entriesController.isClosed) return;
    _entriesController.add(
      List<PortForwardEntry>.unmodifiable(_entries.values),
    );
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  static String _describeError(Object error) {
    if (error is PortForwardException) return error.message;
    if (error is StateError) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }
}
