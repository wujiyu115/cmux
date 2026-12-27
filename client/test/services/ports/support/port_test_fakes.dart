import 'dart:async';

import 'package:teampilot/services/ports/ports.dart';

/// In-memory [PortByteChannel] for relay/pipe tests.
class FakeByteChannel implements PortByteChannel {
  final StreamController<List<int>> _inbound = StreamController<List<int>>();
  final List<int> received = <int>[];
  bool closed = false;

  @override
  Stream<List<int>> get stream => _inbound.stream;

  @override
  void add(List<int> data) => received.addAll(data);

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    if (!_inbound.isClosed) await _inbound.close();
  }

  /// Delivers bytes as if they arrived from the peer.
  void emit(List<int> data) {
    if (_inbound.isClosed) return;
    _inbound.add(data);
  }

  /// Simulates the peer closing its end.
  Future<void> end() async {
    if (!_inbound.isClosed) await _inbound.close();
  }
}

class FakeForwardHandle implements PortForwardHandle {
  FakeForwardHandle(this.boundPort);

  @override
  final int boundPort;

  bool _closed = false;
  int closeCalls = 0;
  Object? closeError;

  @override
  bool get isClosed => _closed;

  @override
  Future<void> close() async {
    closeCalls++;
    if (_closed) return;
    _closed = true;
    final error = closeError;
    if (error != null) throw error;
  }
}

/// Fake transport recording every call; optionally gated/failing.
class FakeForwardTransport implements PortForwardTransport {
  final List<String> calls = <String>[];
  final List<FakeForwardHandle> handles = <FakeForwardHandle>[];
  final StreamController<Object?> _lost = StreamController<Object?>.broadcast();

  int nextBoundPort = 18080;
  Object? failWith;

  /// When set, every forward call waits for this gate before answering.
  Completer<void>? gate;

  bool disposed = false;

  void loseConnection([Object? reason = 'connection reset']) {
    if (!_lost.isClosed) _lost.add(reason);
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
    calls.add('local:$localHost:$localPort->$remoteHost:$remotePort');
    return _open(localPort);
  }

  @override
  Future<PortForwardHandle> forwardRemote({
    required String remoteHost,
    required int remotePort,
    required String localHost,
    required int localPort,
  }) async {
    calls.add('remote:$remoteHost:$remotePort->$localHost:$localPort');
    return _open(remotePort == 0 ? nextBoundPort++ : remotePort);
  }

  Future<PortForwardHandle> _open(int requestedPort) async {
    final pending = gate;
    if (pending != null) await pending.future;
    final failure = failWith;
    if (failure != null) throw failure;
    final bound = requestedPort == 0 ? nextBoundPort++ : requestedPort;
    final handle = FakeForwardHandle(bound);
    handles.add(handle);
    return handle;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!_lost.isClosed) unawaited(_lost.close());
  }
}

/// Fake port availability probe (ports in [busy] are unavailable).
class FakePortProbe {
  FakePortProbe([Set<int>? busy]) : busy = busy ?? <int>{};

  final Set<int> busy;
  final List<int> probed = <int>[];

  Future<bool> call(String host, int port) async {
    probed.add(port);
    return !busy.contains(port);
  }
}

/// Fake dartssh2 driver seam for [SshPortForwardTransport].
class FakeForwardDriver implements SshForwardDriver {
  final Completer<void> closed = Completer<void>();
  final List<String> dialCalls = <String>[];
  final List<FakeByteChannel> dialed = <FakeByteChannel>[];
  final List<FakeRemoteBinding> bindings = <FakeRemoteBinding>[];
  Object? openRemoteError;

  @override
  Future<PortByteChannel> openLocalChannel({
    required String remoteHost,
    required int remotePort,
    required String localHost,
    required int localPort,
  }) async {
    dialCalls.add('$remoteHost:$remotePort@$localHost:$localPort');
    final channel = FakeByteChannel();
    dialed.add(channel);
    return channel;
  }

  @override
  Future<SshRemoteForwardBinding> openRemoteForward({
    required String remoteHost,
    required int remotePort,
  }) async {
    final error = openRemoteError;
    if (error != null) throw error;
    final binding = FakeRemoteBinding(
      remotePort == 0 ? 22000 + bindings.length : remotePort,
    );
    bindings.add(binding);
    return binding;
  }

  @override
  Future<void> get connectionClosed => closed.future;
}

class FakeRemoteBinding implements SshRemoteForwardBinding {
  FakeRemoteBinding(this.boundPort);

  @override
  final int boundPort;

  final StreamController<PortByteChannel> _connections =
      StreamController<PortByteChannel>.broadcast();
  bool closed = false;

  @override
  Stream<PortByteChannel> get connections => _connections.stream;

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    if (!_connections.isClosed) await _connections.close();
  }

  void accept(PortByteChannel channel) {
    if (!_connections.isClosed) _connections.add(channel);
  }
}

class FakeLocalListener implements PortLocalListener {
  FakeLocalListener(this.port);

  @override
  final int port;

  final StreamController<PortByteChannel> _connections =
      StreamController<PortByteChannel>.broadcast();
  bool closed = false;

  @override
  Stream<PortByteChannel> get connections => _connections.stream;

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    if (!_connections.isClosed) await _connections.close();
  }

  void accept(PortByteChannel channel) {
    if (!_connections.isClosed) _connections.add(channel);
  }
}
