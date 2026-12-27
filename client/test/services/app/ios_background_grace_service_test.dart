import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/app/ios_background_grace_service.dart';

/// Deterministic stand-in for the native channel: records every call and lets
/// a test decide exactly when (and how) each reply resolves.
class _FakeChannel {
  final List<String> calls = <String>[];
  final List<Completer<Object?>> _replies = <Completer<Object?>>[];

  Future<Object?> handler(MethodCall call) {
    calls.add(call.method);
    final reply = Completer<Object?>();
    _replies.add(reply);
    return reply.future;
  }

  /// Waits until the channel has received at least [count] calls, so a reply is
  /// only resolved after the request really reached native.
  Future<void> waitForCalls(int count) async {
    while (calls.length < count) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void reply(int index, Object? value) => _replies[index].complete(value);

  void reject(int index, Object error) => _replies[index].completeError(error);
}

void main() {
  const channel = MethodChannel('teampilot/background_grace');

  IosBackgroundGraceService serviceWithHandler(
    Future<Object?>? Function(MethodCall call) handler,
  ) {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, handler);
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    return IosBackgroundGraceService(channel: channel, enabled: true);
  }

  IosBackgroundGraceService serviceWithFake(_FakeChannel fake) =>
      serviceWithHandler(fake.handler);

  test('begin invokes the channel once and marks the assertion held', () async {
    final calls = <MethodCall>[];
    final service = serviceWithHandler((call) async {
      calls.add(call);
      return 1;
    });

    await service.begin();
    expect(service.isHeld, isTrue);
    expect(calls.map((c) => c.method), ['beginBackgroundTask']);

    // Idempotent: a second begin (e.g. hidden then paused) never stacks
    // assertions.
    await service.begin();
    expect(calls, hasLength(1));
  });

  test('begin when the runtime grants no time is not held', () async {
    final calls = <MethodCall>[];
    final service = serviceWithHandler((call) async {
      calls.add(call);
      return -1;
    });

    await service.begin();
    expect(service.isHeld, isFalse);

    // Nothing was granted natively, so a foreground return stays silent.
    await service.end();
    expect(calls.map((c) => c.method), ['beginBackgroundTask']);
  });

  test('end releases the assertion and becomes a no-op afterwards', () async {
    final calls = <MethodCall>[];
    final service = serviceWithHandler((call) async {
      calls.add(call);
      return 1;
    });

    await service.begin();
    await service.end();
    expect(service.isHeld, isFalse);
    expect(calls.map((c) => c.method), [
      'beginBackgroundTask',
      'endBackgroundTask',
    ]);

    await service.end();
    expect(calls, hasLength(2));
  });

  test('end without begin never touches the channel', () async {
    final calls = <MethodCall>[];
    final service = serviceWithHandler((call) async {
      calls.add(call);
      return 1;
    });

    await service.end();
    expect(calls, isEmpty);
  });

  test(
    'end issued while begin is still in flight releases the assertion',
    () async {
      // hidden → beginBackgroundTask (reply pending) → resumed → end. The old
      // code dropped this end because nothing was held yet, leaving the native
      // assertion alive until the ~30s expiry.
      final fake = _FakeChannel();
      final service = serviceWithFake(fake);

      final beginFuture = service.begin();
      await fake.waitForCalls(1);

      final endFuture = service.end();
      // The queued end must not race the still-unanswered begin.
      expect(fake.calls, ['beginBackgroundTask']);

      fake.reply(0, 1);
      await beginFuture;
      await fake.waitForCalls(2);
      fake.reply(1, null);
      await endFuture;

      expect(fake.calls, ['beginBackgroundTask', 'endBackgroundTask']);
      expect(service.isHeld, isFalse);
    },
  );

  test('a begin that grants no time after a fast end stays silent', () async {
    final fake = _FakeChannel();
    final service = serviceWithFake(fake);

    final beginFuture = service.begin();
    await fake.waitForCalls(1);
    final endFuture = service.end();

    fake.reply(0, -1);
    await Future.wait([beginFuture, endFuture]);

    expect(fake.calls, ['beginBackgroundTask']);
    expect(service.isHeld, isFalse);
  });

  test('rapid begin/end/begin leaves exactly one fresh assertion', () async {
    final fake = _FakeChannel();
    final service = serviceWithFake(fake);

    final firstBegin = service.begin();
    await fake.waitForCalls(1);
    final endFuture = service.end();
    final secondBegin = service.begin();
    expect(fake.calls, ['beginBackgroundTask']);

    // First begin replies: the queued end releases it, then the queued begin
    // re-acquires.
    fake.reply(0, 1);
    await firstBegin;
    await fake.waitForCalls(2);
    expect(fake.calls, ['beginBackgroundTask', 'endBackgroundTask']);
    fake.reply(1, null);
    await endFuture;

    await fake.waitForCalls(3);
    expect(fake.calls, [
      'beginBackgroundTask',
      'endBackgroundTask',
      'beginBackgroundTask',
    ]);
    fake.reply(2, 1);
    await Future.wait([firstBegin, secondBegin]);

    expect(service.isHeld, isTrue);

    // The fresh assertion is still releaseable.
    final finalEnd = service.end();
    await fake.waitForCalls(4);
    fake.reply(3, null);
    await finalEnd;
    expect(service.isHeld, isFalse);
  });

  test('concurrent begins coalesce into one native assertion', () async {
    final fake = _FakeChannel();
    final service = serviceWithFake(fake);

    final firstBegin = service.begin();
    final secondBegin = service.begin();
    await fake.waitForCalls(1);
    fake.reply(0, 1);
    await Future.wait([firstBegin, secondBegin]);

    expect(fake.calls, ['beginBackgroundTask']);
    expect(service.isHeld, isTrue);
  });

  test('a rejected begin is swallowed and does not wedge the queue', () async {
    final fake = _FakeChannel();
    final service = serviceWithFake(fake);

    final firstBegin = service.begin();
    await fake.waitForCalls(1);
    fake.reject(0, PlatformException(code: 'busy', message: 'denied'));
    await firstBegin;
    expect(service.isHeld, isFalse);

    // Native may have started the assertion before failing the reply, so the
    // next end still asks native to release it.
    final endFuture = service.end();
    await fake.waitForCalls(2);
    expect(fake.calls, ['beginBackgroundTask', 'endBackgroundTask']);
    fake.reply(1, null);
    await endFuture;

    // A later begin still reaches native.
    final secondBegin = service.begin();
    await fake.waitForCalls(3);
    fake.reply(2, 1);
    await secondBegin;
    expect(service.isHeld, isTrue);
    expect(fake.calls, [
      'beginBackgroundTask',
      'endBackgroundTask',
      'beginBackgroundTask',
    ]);
  });

  test('a rejected end is swallowed and the service stays usable', () async {
    final fake = _FakeChannel();
    final service = serviceWithFake(fake);

    final beginFuture = service.begin();
    await fake.waitForCalls(1);
    fake.reply(0, 1);
    await beginFuture;

    final endFuture = service.end();
    await fake.waitForCalls(2);
    expect(service.isHeld, isFalse);
    fake.reject(1, PlatformException(code: 'gone'));
    await endFuture;

    // Idempotent: a second end after the failure never re-calls native.
    await service.end();
    expect(fake.calls, ['beginBackgroundTask', 'endBackgroundTask']);

    final secondBegin = service.begin();
    await fake.waitForCalls(3);
    fake.reply(2, 1);
    await secondBegin;
    expect(service.isHeld, isTrue);
  });

  test('a missing native handler is swallowed, not thrown', () async {
    // Simulates an app build where the Swift handler is absent: begin must
    // degrade to the pre-grace behavior instead of crashing the lifecycle
    // observer.
    TestWidgetsFlutterBinding.ensureInitialized();
    final service = IosBackgroundGraceService(
      channel: const MethodChannel('teampilot/background_grace_missing'),
      enabled: true,
    );

    await service.begin();
    expect(service.isHeld, isFalse);
    await service.end();
  });

  test('a disabled service (non-iOS) never touches the channel', () async {
    final calls = <MethodCall>[];
    serviceWithHandler((call) async {
      calls.add(call);
      return 1;
    });
    // enabled defaults to Platform.isIOS, false on the test host.
    final disabled = IosBackgroundGraceService(channel: channel);

    await disabled.begin();
    await disabled.end();
    expect(calls, isEmpty);
    expect(disabled.isHeld, isFalse);
  });
}
