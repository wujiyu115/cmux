import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/pi_idle.dart';

void main() {
  test(
    'idle sleep is opt-in and needs a persisted, settled, unmirrored session',
    () async {
      final root = await Directory.systemTemp.createTemp('tp-idle-');
      addTearDown(() => root.delete(recursive: true));
      final file = await File(
        '${root.path}/session.jsonl',
      ).writeAsString('saved');
      var pending = 1, checks = 0, resumed = 0;
      final slept = Completer<void>();
      final idle = PiIdle(
        delay: const Duration(milliseconds: 10),
        inspect: () async {
          checks++;
          return {
            'sessionFile': file.path,
            'isStreaming': false,
            'isCompacting': false,
            'messageCount': 2,
            'pendingMessageCount': pending,
          };
        },
        suspend: slept.complete,
        resume: () {
          resumed++;
        },
        eligible: () => true,
        changed: () {},
      );
      addTearDown(idle.dispose);
      idle.visible(false);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(checks, 0);
      idle.setEnabled(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(checks, greaterThan(0));
      expect(slept.isCompleted, isFalse);
      pending = 0;
      await slept.future.timeout(const Duration(seconds: 2));
      idle.visible(true);
      idle.visible(true);
      expect(resumed, 1);
      idle.mirrorOpened();
      idle.visible(false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(idle.sleeping, isFalse);
    },
  );
  test('a late probe cannot sleep a foreground pane', () async {
    final gate = Completer<Map?>();
    final idle = PiIdle(
      delay: const Duration(milliseconds: 1),
      inspect: () => gate.future,
      suspend: () => fail('unexpected sleep'),
      resume: () {},
      changed: () {},
      eligible: () => true,
    );
    addTearDown(idle.dispose);
    idle.setEnabled(true);
    idle.visible(false);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    idle.visible(true);
    gate.complete({
      'isStreaming': false,
      'isCompacting': false,
      'messageCount': 1,
      'pendingMessageCount': 0,
      'sessionFile': Platform.resolvedExecutable,
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(idle.sleeping, isFalse);
  });
}
