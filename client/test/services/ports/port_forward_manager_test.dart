import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/port_forward.dart';
import 'package:teampilot/services/ports/ports.dart';

import 'support/port_test_fakes.dart';

const _localConfig = PortForwardConfig(
  localPort: 18080,
  remoteHost: 'example.com',
  remotePort: 80,
);

PortForwardManager _manager(
  FakeForwardTransport transport, {
  FakePortProbe? probe,
  int maxPortScan = 20,
}) {
  final portProbe = probe ?? FakePortProbe();
  return PortForwardManager(
    transport: transport,
    isPortAvailable: (host, port) => portProbe(host, port),
    maxPortScan: maxPortScan,
    now: () => DateTime.utc(2024, 5, 6, 7, 8, 9),
  );
}

void main() {
  group('PortForwardManager.start', () {
    test('opens a local forward and marks it active', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      final entry = await manager.start(_localConfig);

      expect(entry.status, PortForwardStatus.active);
      expect(entry.boundLocalPort, 18080);
      expect(entry.effectiveLocalPort, 18080);
      expect(entry.error, isNull);
      expect(entry.startedAt, DateTime.utc(2024, 5, 6, 7, 8, 9));
      expect(entry.config, _localConfig);
      expect(transport.calls, ['local:127.0.0.1:18080->example.com:80']);
      expect(manager.entries, [entry]);
      expect(manager.activeCount, 1);
    });

    test('emits starting then active on entriesStream', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);
      final statuses = <PortForwardStatus>[];
      final sub = manager.entriesStream.listen((entries) {
        if (entries.isNotEmpty) statuses.add(entries.last.status);
      });
      addTearDown(sub.cancel);

      await manager.start(_localConfig);
      await pumpEventQueue();

      expect(statuses, [PortForwardStatus.starting, PortForwardStatus.active]);
    });

    test(
      'allocates the next free port when the requested one is busy',
      () async {
        final transport = FakeForwardTransport();
        final probe = FakePortProbe({18080});
        final manager = _manager(transport, probe: probe);
        addTearDown(manager.dispose);

        final entry = await manager.start(_localConfig);

        expect(entry.status, PortForwardStatus.active);
        expect(entry.boundLocalPort, 18081);
        expect(entry.config.localPort, 18080);
        // The manager pre-scans a bounded window of free candidates so a
        // transport bind failure can retry without re-probing.
        expect(probe.probed, [18080, 18081, 18082, 18083]);
        expect(transport.calls, ['local:127.0.0.1:18081->example.com:80']);
      },
    );

    test('retries the next candidate when the transport bind fails', () async {
      final transport = _FakeFlakyTransport();
      final probe = FakePortProbe({18080});
      final manager = PortForwardManager(
        transport: transport,
        isPortAvailable: probe.call,
      );
      addTearDown(manager.dispose);

      final entry = await manager.start(_localConfig);

      expect(entry.status, PortForwardStatus.active);
      expect(entry.boundLocalPort, 18082);
      expect(transport.attemptedPorts, [18081, 18082]);
    });

    test('fails when no free port is available in the scan window', () async {
      final transport = FakeForwardTransport();
      final probe = FakePortProbe({18080, 18081, 18082});
      final manager = _manager(transport, probe: probe, maxPortScan: 2);
      addTearDown(manager.dispose);

      final entry = await manager.start(_localConfig);

      expect(entry.status, PortForwardStatus.failed);
      expect(entry.error, contains('already in use'));
      expect(transport.calls, isEmpty);
      expect(manager.activeCount, 0);
    });

    test('localPort 0 lets the transport pick an ephemeral port', () async {
      final transport = FakeForwardTransport()..nextBoundPort = 41000;
      final probe = FakePortProbe();
      final manager = _manager(transport, probe: probe);
      addTearDown(manager.dispose);

      final entry = await manager.start(
        const PortForwardConfig(
          localPort: 0,
          remoteHost: 'example.com',
          remotePort: 443,
        ),
      );

      expect(probe.probed, isEmpty);
      expect(entry.status, PortForwardStatus.active);
      expect(entry.boundLocalPort, 41000);
      expect(entry.effectiveLocalPort, 41000);
      expect(transport.calls, ['local:127.0.0.1:0->example.com:443']);
    });

    test(
      'transport failure becomes a failed entry, not an exception',
      () async {
        final transport = FakeForwardTransport()
          ..failWith = const PortForwardException('bind refused');
        final manager = _manager(transport);
        addTearDown(manager.dispose);

        final entry = await manager.start(_localConfig);

        expect(entry.status, PortForwardStatus.failed);
        expect(entry.error, 'bind refused');
        expect(manager.activeCount, 0);
        expect(manager.entries.single.status, PortForwardStatus.failed);
      },
    );

    test('rejects an invalid config with PortForwardException', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      await expectLater(
        manager.start(
          const PortForwardConfig(
            localPort: 18080,
            remoteHost: 'example.com',
            remotePort: 0,
          ),
        ),
        throwsA(isA<PortForwardException>()),
      );
      expect(transport.calls, isEmpty);
      expect(manager.entries, isEmpty);
    });

    test('remoteToLocal forwards through forwardRemote', () async {
      final transport = FakeForwardTransport()..nextBoundPort = 22000;
      final probe = FakePortProbe();
      final manager = _manager(transport, probe: probe);
      addTearDown(manager.dispose);

      final entry = await manager.start(
        const PortForwardConfig(
          localPort: 5432,
          localHost: '127.0.0.1',
          remoteHost: '0.0.0.0',
          remotePort: 15432,
          direction: PortForwardDirection.remoteToLocal,
        ),
      );

      expect(entry.status, PortForwardStatus.active);
      expect(entry.boundLocalPort, 15432);
      expect(probe.probed, isEmpty);
      expect(transport.calls, ['remote:0.0.0.0:15432->127.0.0.1:5432']);
    });

    test('serializes concurrent starts', () async {
      final transport = FakeForwardTransport()..gate = Completer<void>();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      final first = manager.start(_localConfig);
      final second = manager.start(
        const PortForwardConfig(
          localPort: 19090,
          remoteHost: 'example.com',
          remotePort: 81,
        ),
      );

      await pumpEventQueue();
      expect(transport.calls, hasLength(1));

      transport.gate!.complete();
      final results = await Future.wait([first, second]);
      expect(results.map((e) => e.status), [
        PortForwardStatus.active,
        PortForwardStatus.active,
      ]);
      expect(transport.calls, hasLength(2));
    });
  });

  group('PortForwardManager.stop/remove', () {
    test('closes the handle and marks the entry stopped', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      final entry = await manager.start(_localConfig);
      final stopped = await manager.stop(entry.id);

      expect(stopped, isNotNull);
      expect(stopped!.status, PortForwardStatus.stopped);
      expect(transport.handles.single.isClosed, isTrue);
      expect(manager.activeCount, 0);
    });

    test('stop of an unknown id returns null', () async {
      final manager = _manager(FakeForwardTransport());
      addTearDown(manager.dispose);
      expect(await manager.stop('missing'), isNull);
    });

    test('stop is serialized after an in-flight start', () async {
      final transport = FakeForwardTransport()..gate = Completer<void>();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      final starting = manager.start(_localConfig);
      final stopping = manager.stop('fwd-1');
      await pumpEventQueue();
      expect(transport.calls, hasLength(1));

      transport.gate!.complete();
      final entry = await starting;
      final stopped = await stopping;
      expect(entry.status, PortForwardStatus.active);
      expect(stopped!.status, PortForwardStatus.stopped);
      expect(transport.handles.single.isClosed, isTrue);
    });

    test('remove closes and forgets the entry', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      final entry = await manager.start(_localConfig);
      await manager.remove(entry.id);

      expect(manager.entries, isEmpty);
      expect(transport.handles.single.isClosed, isTrue);
    });

    test('close errors during stop surface on the entry', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);
      final entry = await manager.start(_localConfig);
      transport.handles.single.closeError = StateError('socket stuck');

      final stopped = await manager.stop(entry.id);
      expect(stopped!.status, PortForwardStatus.stopped);
      expect(stopped.error, contains('socket stuck'));
    });
  });

  group('connection loss and dispose', () {
    test('connection loss closes handles and fails active entries', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      final first = await manager.start(_localConfig);
      final second = await manager.start(
        const PortForwardConfig(
          localPort: 19090,
          remoteHost: 'example.com',
          remotePort: 81,
        ),
      );

      transport.loseConnection('reset by peer');
      await pumpEventQueue();

      expect(transport.handles.every((h) => h.isClosed), isTrue);
      expect(manager.activeCount, 0);
      final entries = manager.entries;
      expect(entries.map((e) => e.id), [first.id, second.id]);
      for (final entry in entries) {
        expect(entry.status, PortForwardStatus.failed);
        expect(entry.error, contains('connection lost'));
        expect(entry.error, contains('reset by peer'));
      }
    });

    test('connection loss does not fail already stopped entries', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      addTearDown(manager.dispose);

      final entry = await manager.start(_localConfig);
      await manager.stop(entry.id);
      transport.loseConnection();
      await pumpEventQueue();

      expect(manager.entries.single.status, PortForwardStatus.stopped);
    });

    test('dispose closes handles, transport and stream', () async {
      final transport = FakeForwardTransport();
      final manager = _manager(transport);
      final entry = await manager.start(_localConfig);
      var streamDone = false;
      final sub = manager.entriesStream.listen(
        (_) {},
        onDone: () => streamDone = true,
      );
      addTearDown(sub.cancel);

      await manager.dispose();
      await pumpEventQueue();

      expect(manager.isDisposed, isTrue);
      expect(transport.handles.single.isClosed, isTrue);
      expect(transport.disposed, isTrue);
      expect(streamDone, isTrue);
      expect(
        manager.entries.singleWhere((e) => e.id == entry.id).status,
        PortForwardStatus.stopped,
      );
      // Disposing twice is a no-op.
      await manager.dispose();
    });

    test('start after dispose throws StateError', () async {
      final manager = _manager(FakeForwardTransport());
      await manager.dispose();
      await expectLater(
        manager.start(_localConfig),
        throwsA(isA<StateError>()),
      );
    });
  });
}

/// Transport whose first bind attempt fails to emulate a race after the probe.
class _FakeFlakyTransport extends FakeForwardTransport {
  final List<int> attemptedPorts = <int>[];

  @override
  Future<PortForwardHandle> forwardLocal({
    required String localHost,
    required int localPort,
    required String remoteHost,
    required int remotePort,
  }) async {
    attemptedPorts.add(localPort);
    if (attemptedPorts.length == 1) {
      throw const PortForwardException('address already in use');
    }
    return super.forwardLocal(
      localHost: localHost,
      localPort: localPort,
      remoteHost: remoteHost,
      remotePort: remotePort,
    );
  }
}
