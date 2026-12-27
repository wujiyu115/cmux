import 'dart:async';

/// Minimal bidirectional byte stream used by forward relays.
///
/// Implemented by thin adapters over dartssh2's `SSHForwardChannel` and
/// `dart:io` `Socket`, so the piping logic is unit-testable with fakes (no
/// sockets, no SSH).
abstract interface class PortByteChannel {
  Stream<List<int>> get stream;

  void add(List<int> data);

  Future<void> close();
}

/// Copies bytes in both directions until either side closes/errors, then closes
/// both channels. Never throws — teardown errors are swallowed.
Future<void> pipeByteChannels(PortByteChannel a, PortByteChannel b) async {
  final done = Completer<void>();
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  final subA = a.stream.listen(
    b.add,
    onError: (_) => finish(),
    onDone: finish,
    cancelOnError: false,
  );
  final subB = b.stream.listen(
    a.add,
    onError: (_) => finish(),
    onDone: finish,
    cancelOnError: false,
  );
  await done.future;
  await _cancelQuietly(subA);
  await _cancelQuietly(subB);
  await _closeQuietly(a);
  await _closeQuietly(b);
}

Future<void> _cancelQuietly(StreamSubscription<Object?>? sub) async {
  if (sub == null) return;
  try {
    await sub.cancel();
  } catch (_) {
    // Ignore teardown errors.
  }
}

Future<void> _closeQuietly(PortByteChannel channel) async {
  try {
    await channel.close();
  } catch (_) {
    // Ignore teardown errors.
  }
}

/// Accepts inbound connections (each surfaced as a [PortByteChannel]) and
/// relays every one of them through a freshly dialed [dial] channel.
///
/// The SSH/local-socket specifics live in the transport that constructs the
/// relay; this class owns the accept → dial → pipe → cleanup lifecycle.
class PortForwardRelay {
  PortForwardRelay({required this.incoming, required this.dial});

  /// Each inbound connection (local accepted socket or remote forwarded
  /// channel) to relay.
  final Stream<PortByteChannel> incoming;

  /// Opens the matching outbound leg for one inbound connection.
  final Future<PortByteChannel> Function() dial;

  final List<PortByteChannel> _channels = <PortByteChannel>[];
  StreamSubscription<PortByteChannel>? _subscription;
  bool _closed = false;

  /// Number of connections currently being relayed.
  int get activeConnections => _channels.length ~/ 2;

  bool get isClosed => _closed;

  void start() {
    if (_closed || _subscription != null) return;
    _subscription = incoming.listen(
      _onIncoming,
      onError: (_) {},
      cancelOnError: false,
    );
  }

  Future<void> _onIncoming(PortByteChannel inbound) async {
    if (_closed) {
      await _closeQuietly(inbound);
      return;
    }
    PortByteChannel outbound;
    try {
      outbound = await dial();
    } catch (_) {
      await _closeQuietly(inbound);
      return;
    }
    if (_closed) {
      await _closeQuietly(inbound);
      await _closeQuietly(outbound);
      return;
    }
    _channels
      ..add(inbound)
      ..add(outbound);
    unawaited(
      pipeByteChannels(inbound, outbound).whenComplete(() {
        _channels.remove(inbound);
        _channels.remove(outbound);
      }),
    );
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final sub = _subscription;
    _subscription = null;
    await _cancelQuietly(sub);
    final active = List<PortByteChannel>.of(_channels);
    _channels.clear();
    for (final channel in active) {
      await _closeQuietly(channel);
    }
  }
}
