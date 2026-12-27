import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/ports/ports.dart';

import 'support/port_test_fakes.dart';

void main() {
  group('SshPortForwardTransport with fake driver', () {
    late FakeForwardDriver driver;
    late List<FakeLocalListener> listeners;
    late List<String> connectedTargets;
    late List<FakeByteChannel> connectedChannels;
    late SshPortForwardTransport transport;

    setUp(() {
      driver = FakeForwardDriver();
      listeners = <FakeLocalListener>[];
      connectedTargets = <String>[];
      connectedChannels = <FakeByteChannel>[];
      transport = SshPortForwardTransport.withDriver(
        driver,
        bindLocal: (host, port) async {
          final listener = FakeLocalListener(port == 0 ? 18090 : port);
          listeners.add(listener);
          return listener;
        },
        connectLocal: (host, port) async {
          connectedTargets.add('$host:$port');
          final channel = FakeByteChannel();
          connectedChannels.add(channel);
          return channel;
        },
      );
    });

    tearDown(() async {
      await transport.dispose();
      if (!driver.closed.isCompleted) driver.closed.complete();
    });

    test('forwardLocal binds a listener and relays inbound traffic', () async {
      final handle = await transport.forwardLocal(
        localHost: '127.0.0.1',
        localPort: 18080,
        remoteHost: 'example.com',
        remotePort: 80,
      );

      expect(handle.boundPort, 18080);
      expect(handle.isClosed, isFalse);
      expect(listeners, hasLength(1));

      final inbound = FakeByteChannel();
      listeners.single.accept(inbound);
      await pumpEventQueue();

      expect(driver.dialCalls, ['example.com:80@127.0.0.1:18080']);
      expect(driver.dialed, hasLength(1));

      inbound.emit([1, 2, 3]);
      await pumpEventQueue();
      expect(driver.dialed.single.received, [1, 2, 3]);

      driver.dialed.single.emit([4]);
      await pumpEventQueue();
      expect(inbound.received, [4]);

      await handle.close();
      expect(handle.isClosed, isTrue);
      expect(listeners.single.closed, isTrue);
      expect(driver.dialed.single.closed, isTrue);
      // Closing twice is a no-op.
      await handle.close();
    });

    test('forwardLocal with port 0 reports the bound port', () async {
      final handle = await transport.forwardLocal(
        localHost: '127.0.0.1',
        localPort: 0,
        remoteHost: 'example.com',
        remotePort: 443,
      );
      expect(handle.boundPort, 18090);
    });

    test(
      'forwardRemote relays remote connections to the local target',
      () async {
        final handle = await transport.forwardRemote(
          remoteHost: '0.0.0.0',
          remotePort: 0,
          localHost: '127.0.0.1',
          localPort: 5432,
        );

        expect(handle.boundPort, 22000);
        expect(driver.bindings, hasLength(1));

        final remoteInbound = FakeByteChannel();
        driver.bindings.single.accept(remoteInbound);
        await pumpEventQueue();

        expect(connectedTargets, ['127.0.0.1:5432']);
        remoteInbound.emit([5, 6]);
        await pumpEventQueue();
        expect(connectedChannels.single.received, [5, 6]);
        connectedChannels.single.emit([7]);
        await pumpEventQueue();
        expect(remoteInbound.received, [7]);

        await handle.close();
        expect(driver.bindings.single.closed, isTrue);
        expect(remoteInbound.closed, isTrue);
      },
    );

    test('forwardRemote surfaces a refused remote binding', () async {
      driver.openRemoteError = const PortForwardException('refused');
      await expectLater(
        transport.forwardRemote(
          remoteHost: '0.0.0.0',
          remotePort: 15432,
          localHost: '127.0.0.1',
          localPort: 5432,
        ),
        throwsA(isA<PortForwardException>()),
      );
    });

    test('emits connectionLost when the SSH connection closes', () async {
      final events = <Object?>[];
      final sub = transport.connectionLost.listen(events.add);
      addTearDown(sub.cancel);

      driver.closed.complete();
      await pumpEventQueue();

      expect(events, ['SSH connection closed']);
    });

    test('dispose closes tracked handles', () async {
      final handle = await transport.forwardLocal(
        localHost: '127.0.0.1',
        localPort: 18080,
        remoteHost: 'example.com',
        remotePort: 80,
      );

      await transport.dispose();
      expect(handle.isClosed, isTrue);
      expect(listeners.single.closed, isTrue);
      await expectLater(
        transport.forwardLocal(
          localHost: '127.0.0.1',
          localPort: 18081,
          remoteHost: 'example.com',
          remotePort: 80,
        ),
        throwsA(isA<StateError>()),
      );
    });
  });
}
