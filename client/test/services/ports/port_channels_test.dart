import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/ports/port_channels.dart';

import 'support/port_test_fakes.dart';

void main() {
  group('pipeByteChannels', () {
    test('copies bytes both ways and closes both sides on end', () async {
      final a = FakeByteChannel();
      final b = FakeByteChannel();
      final piping = pipeByteChannels(a, b);
      await pumpEventQueue();

      a.emit([1, 2]);
      await pumpEventQueue();
      expect(b.received, [1, 2]);

      b.emit([3, 4]);
      await pumpEventQueue();
      expect(a.received, [3, 4]);

      await a.end();
      await piping;
      expect(a.closed, isTrue);
      expect(b.closed, isTrue);
    });

    test('tears down when the second side closes first', () async {
      final a = FakeByteChannel();
      final b = FakeByteChannel();
      final piping = pipeByteChannels(a, b);
      await pumpEventQueue();

      await b.end();
      await piping;
      expect(a.closed, isTrue);
      expect(b.closed, isTrue);
    });

    test('close errors are swallowed', () async {
      final a = _ThrowingCloseChannel();
      final b = FakeByteChannel();
      final piping = pipeByteChannels(a, b);
      await pumpEventQueue();
      await a.end();
      await piping;
      expect(a.closed, isTrue);
      expect(b.closed, isTrue);
    });
  });

  group('PortForwardRelay', () {
    test('dials one channel per inbound connection and pipes bytes', () async {
      final incoming = StreamController<PortByteChannel>();
      final dialed = <FakeByteChannel>[];
      final relay = PortForwardRelay(
        incoming: incoming.stream,
        dial: () async {
          final channel = FakeByteChannel();
          dialed.add(channel);
          return channel;
        },
      );
      addTearDown(() async {
        await relay.close();
        await incoming.close();
      });
      relay.start();

      final inbound = FakeByteChannel();
      incoming.add(inbound);
      await pumpEventQueue();

      expect(dialed, hasLength(1));
      expect(relay.activeConnections, 1);

      inbound.emit([7, 8]);
      await pumpEventQueue();
      expect(dialed.single.received, [7, 8]);

      dialed.single.emit([9]);
      await pumpEventQueue();
      expect(inbound.received, [9]);

      await inbound.end();
      await pumpEventQueue();
      expect(relay.activeConnections, 0);
      expect(dialed.single.closed, isTrue);
    });

    test('closes the inbound channel when dialing fails', () async {
      final incoming = StreamController<PortByteChannel>();
      final relay = PortForwardRelay(
        incoming: incoming.stream,
        dial: () async => throw StateError('no route'),
      );
      addTearDown(() async {
        await relay.close();
        await incoming.close();
      });
      relay.start();

      final inbound = FakeByteChannel();
      incoming.add(inbound);
      await pumpEventQueue();

      expect(inbound.closed, isTrue);
      expect(relay.activeConnections, 0);
    });

    test('close stops accepting and closes active channels', () async {
      final incoming = StreamController<PortByteChannel>();
      final dialed = <FakeByteChannel>[];
      final relay = PortForwardRelay(
        incoming: incoming.stream,
        dial: () async {
          final channel = FakeByteChannel();
          dialed.add(channel);
          return channel;
        },
      );
      addTearDown(incoming.close);
      relay.start();

      final inbound = FakeByteChannel();
      incoming.add(inbound);
      await pumpEventQueue();

      await relay.close();
      expect(relay.isClosed, isTrue);
      expect(inbound.closed, isTrue);
      expect(dialed.single.closed, isTrue);
      expect(relay.activeConnections, 0);
      // Idempotent.
      await relay.close();
    });
  });
}

class _ThrowingCloseChannel extends FakeByteChannel {
  @override
  Future<void> close() async {
    closed = true;
    await end();
    throw StateError('close failed');
  }
}
