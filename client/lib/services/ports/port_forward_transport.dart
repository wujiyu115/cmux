import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

import 'port_channels.dart';

/// Thrown for a failed forward request (invalid config, busy port, refused
/// remote binding, …). Technical message only — the UI localizes its own text.
class PortForwardException implements Exception {
  const PortForwardException(this.message);

  final String message;

  @override
  String toString() => 'PortForwardException: $message';
}

/// A started forward. [boundPort] is the port actually bound (local port for
/// `forwardLocal`, remote port for `forwardRemote`).
abstract interface class PortForwardHandle {
  int get boundPort;

  bool get isClosed;

  Future<void> close();
}

/// Transport that owns the SSH connection(s) used for port forwarding.
///
/// Abstract so `PortForwardManager` and the UI can be exercised with a fake in
/// tests — no real SSH connection is ever created by unit tests.
abstract interface class PortForwardTransport {
  /// `ssh -L`: listen on [localHost]:[localPort] locally, relay to
  /// [remoteHost]:[remotePort] through the transport.
  Future<PortForwardHandle> forwardLocal({
    required String localHost,
    required int localPort,
    required String remoteHost,
    required int remotePort,
  });

  /// `ssh -R`: ask the remote host to listen on [remoteHost]:[remotePort] and
  /// relay inbound connections to [localHost]:[localPort].
  Future<PortForwardHandle> forwardRemote({
    required String remoteHost,
    required int remotePort,
    required String localHost,
    required int localPort,
  });

  /// Emits once when the underlying connection drops.
  Stream<Object?> get connectionLost;

  Future<void> dispose();
}

/// A bound local listening socket abstraction (seam over `dart:io`).
abstract interface class PortLocalListener {
  int get port;

  Stream<PortByteChannel> get connections;

  Future<void> close();
}

typedef PortLocalListenerBinder =
    Future<PortLocalListener> Function(String host, int port);

typedef PortLocalConnector =
    Future<PortByteChannel> Function(String host, int port);

/// A remote (server-side) port binding returned by `forwardRemote`.
abstract interface class SshRemoteForwardBinding {
  int get boundPort;

  Stream<PortByteChannel> get connections;

  Future<void> close();
}

/// dartssh2 seam used by [SshPortForwardTransport]: `forwardLocal` opens one
/// channel, `forwardRemote` binds a remote port and streams connections.
abstract interface class SshForwardDriver {
  Future<PortByteChannel> openLocalChannel({
    required String remoteHost,
    required int remotePort,
    required String localHost,
    required int localPort,
  });

  Future<SshRemoteForwardBinding> openRemoteForward({
    required String remoteHost,
    required int remotePort,
  });

  /// Completes when the SSH connection is gone.
  Future<void> get connectionClosed;
}

/// [PortByteChannel] over a dartssh2 [SSHForwardChannel].
class SshForwardByteChannel implements PortByteChannel {
  SshForwardByteChannel(this._channel);

  final SSHForwardChannel _channel;

  @override
  Stream<List<int>> get stream => _channel.stream;

  @override
  void add(List<int> data) => _channel.sink.add(data);

  @override
  Future<void> close() => _channel.close();
}

/// [PortByteChannel] over a `dart:io` [Socket].
class IoPortByteChannel implements PortByteChannel {
  IoPortByteChannel(this._socket);

  final Socket _socket;
  bool _closed = false;

  @override
  Stream<List<int>> get stream => _socket;

  @override
  void add(List<int> data) {
    if (_closed) return;
    try {
      _socket.add(data);
    } catch (_) {
      // Socket already torn down.
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _socket.close();
    } catch (_) {
      // Ignore teardown errors.
    }
  }
}

class _IoPortLocalListener implements PortLocalListener {
  _IoPortLocalListener(this._server);

  final ServerSocket _server;

  @override
  int get port => _server.port;

  @override
  Stream<PortByteChannel> get connections =>
      _server.map<PortByteChannel>(IoPortByteChannel.new);

  @override
  Future<void> close() => _server.close();
}

/// Default [SshForwardDriver] over a real dartssh2 [SSHClient]
/// (`forwardLocal` / `forwardRemote`).
class DartSshForwardDriver implements SshForwardDriver {
  DartSshForwardDriver(this._client);

  final SSHClient _client;

  @override
  Future<PortByteChannel> openLocalChannel({
    required String remoteHost,
    required int remotePort,
    required String localHost,
    required int localPort,
  }) async {
    final channel = await _client.forwardLocal(
      remoteHost,
      remotePort,
      localHost: localHost,
      localPort: localPort,
    );
    return SshForwardByteChannel(channel);
  }

  @override
  Future<SshRemoteForwardBinding> openRemoteForward({
    required String remoteHost,
    required int remotePort,
  }) async {
    final forward = await _client.forwardRemote(
      host: remoteHost,
      port: remotePort,
    );
    if (forward == null) {
      throw const PortForwardException('remote host refused the forward');
    }
    return _DartSshRemoteForwardBinding(forward);
  }

  @override
  Future<void> get connectionClosed => _client.done;
}

class _DartSshRemoteForwardBinding implements SshRemoteForwardBinding {
  _DartSshRemoteForwardBinding(this._forward);

  final SSHRemoteForward _forward;

  @override
  int get boundPort => _forward.port;

  @override
  Stream<PortByteChannel> get connections =>
      _forward.connections.map<PortByteChannel>(SshForwardByteChannel.new);

  @override
  Future<void> close() => _forward.close();
}

class _RelayForwardHandle implements PortForwardHandle {
  _RelayForwardHandle({
    required this.boundPort,
    required Future<void> Function() onClose,
  }) : _onClose = onClose;

  @override
  final int boundPort;

  final Future<void> Function() _onClose;
  bool _closed = false;

  @override
  bool get isClosed => _closed;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _onClose();
  }
}

/// [PortForwardTransport] that relays over a dartssh2 connection.
///
/// Local listeners, local target dialing and the dartssh2 driver are injectable
/// seams, so the relay lifecycle can be tested with fakes and no sockets.
class SshPortForwardTransport implements PortForwardTransport {
  factory SshPortForwardTransport(
    SSHClient client, {
    SshForwardDriver? driver,
    PortLocalListenerBinder? bindLocal,
    PortLocalConnector? connectLocal,
  }) {
    return SshPortForwardTransport.withDriver(
      driver ?? DartSshForwardDriver(client),
      bindLocal: bindLocal,
      connectLocal: connectLocal,
    );
  }

  SshPortForwardTransport.withDriver(
    this._driver, {
    PortLocalListenerBinder? bindLocal,
    PortLocalConnector? connectLocal,
  }) : _bindLocal = bindLocal ?? _bindIoListener,
       _connectLocal = connectLocal ?? _connectIoSocket {
    unawaited(
      _driver.connectionClosed.then(
        (_) => _notifyLost('SSH connection closed'),
        onError: (Object error) => _notifyLost(error),
      ),
    );
  }

  final SshForwardDriver _driver;
  final PortLocalListenerBinder _bindLocal;
  final PortLocalConnector _connectLocal;
  final _lost = StreamController<Object?>.broadcast();
  final List<PortForwardHandle> _handles = <PortForwardHandle>[];
  bool _disposed = false;

  static Future<PortLocalListener> _bindIoListener(
    String host,
    int port,
  ) async {
    return _IoPortLocalListener(await ServerSocket.bind(host, port));
  }

  static Future<PortByteChannel> _connectIoSocket(String host, int port) async {
    return IoPortByteChannel(await Socket.connect(host, port));
  }

  void _notifyLost(Object? reason) {
    if (_disposed || _lost.isClosed) return;
    _lost.add(reason);
  }

  @override
  Stream<Object?> get connectionLost => _lost.stream;

  @override
  Future<PortForwardHandle> forwardLocal({
    required String localHost,
    required int localPort,
    required String remoteHost,
    required int remotePort,
  }) async {
    if (_disposed) {
      throw StateError('SshPortForwardTransport is disposed');
    }
    final listener = await _bindLocal(localHost, localPort);
    final boundPort = listener.port;
    final relay = PortForwardRelay(
      incoming: listener.connections,
      dial: () => _driver.openLocalChannel(
        remoteHost: remoteHost,
        remotePort: remotePort,
        localHost: localHost,
        localPort: boundPort,
      ),
    )..start();
    final handle = _RelayForwardHandle(
      boundPort: boundPort,
      onClose: () async {
        await relay.close();
        await listener.close();
      },
    );
    _handles.add(handle);
    return handle;
  }

  @override
  Future<PortForwardHandle> forwardRemote({
    required String remoteHost,
    required int remotePort,
    required String localHost,
    required int localPort,
  }) async {
    if (_disposed) {
      throw StateError('SshPortForwardTransport is disposed');
    }
    final binding = await _driver.openRemoteForward(
      remoteHost: remoteHost,
      remotePort: remotePort,
    );
    final relay = PortForwardRelay(
      incoming: binding.connections,
      dial: () => _connectLocal(localHost, localPort),
    )..start();
    final handle = _RelayForwardHandle(
      boundPort: binding.boundPort,
      onClose: () async {
        await relay.close();
        await binding.close();
      },
    );
    _handles.add(handle);
    return handle;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final handles = List<PortForwardHandle>.of(_handles);
    _handles.clear();
    for (final handle in handles) {
      try {
        await handle.close();
      } catch (_) {
        // Best effort cleanup.
      }
    }
    if (!_lost.isClosed) unawaited(_lost.close());
  }
}
