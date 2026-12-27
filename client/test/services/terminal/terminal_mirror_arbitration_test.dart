import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/terminal_transport.dart';

String get _ptyTestExecutable {
  if (Platform.isWindows) {
    final root = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    return '$root\\System32\\cmd.exe';
  }
  for (final candidate in ['/usr/bin/true', '/bin/true', '/bin/sh']) {
    if (File(candidate).existsSync()) return candidate;
  }
  return Platform.resolvedExecutable;
}

class _FakeTransport implements TerminalTransport {
  final outputController = StreamController<Uint8List>.broadcast();
  final doneCompleter = Completer<int>();
  final resizeCalls = <(int rows, int cols)>[];

  @override
  Stream<Uint8List> get output => outputController.stream;

  @override
  Future<int> get done => doneCompleter.future;

  @override
  int? get pid => null;

  @override
  void resize(int rows, int columns) => resizeCalls.add((rows, columns));

  @override
  void write(Uint8List data) {}

  @override
  void close() {
    if (!doneCompleter.isCompleted) doneCompleter.complete(0);
  }
}

/// Deterministic stand-in for the grace-window timer so tests fire it by hand.
class _ManualTimer implements Timer {
  _ManualTimer(this.callback);

  final void Function() callback;
  bool _cancelled = false;
  bool _fired = false;

  @override
  void cancel() => _cancelled = true;

  @override
  bool get isActive => !_cancelled && !_fired;

  @override
  int get tick => _fired ? 1 : 0;

  void fire() {
    if (!isActive) return;
    _fired = true;
    callback();
  }
}

class _MirrorHarness {
  _MirrorHarness({
    required this.session,
    required this.handle,
    required this.timers,
  });

  final TerminalSession session;
  final _FakeTransport handle;
  final List<_ManualTimer> timers;

  List<_ManualTimer> get activeTimers =>
      timers.where((t) => t.isActive).toList(growable: false);

  void fireTimers() {
    for (final timer in List<_ManualTimer>.from(timers)) {
      timer.fire();
    }
  }
}

Future<_MirrorHarness> _makeHarness({bool connect = true}) async {
  final handle = _FakeTransport();
  final timers = <_ManualTimer>[];
  final session = TerminalSession(
    executable: _ptyTestExecutable,
    mirrorRestoreTimerFactory: (_, callback) {
      final timer = _ManualTimer(callback);
      timers.add(timer);
      return timer;
    },
    transportStarter: (
      executable, {
      required arguments,
      required workingDirectory,
      required columns,
      required rows,
      environment,
    }) => Future.value(handle),
  );
  if (connect) {
    session.connect(workingDirectory: Directory.systemTemp.path);
    // Transport reaches the confirming phase on the deferred start body.
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  return _MirrorHarness(session: session, handle: handle, timers: timers);
}

void main() {
  test('zero viewers: desktop resize pushes at once, no grace timer', () async {
    final h = await _makeHarness();
    addTearDown(h.session.dispose);
    addTearDown(h.handle.outputController.close);

    h.session.onTerminalPtyResize(120, 40);

    expect(h.handle.resizeCalls.last, (40, 120));
    expect(h.session.mirrorTakeover.value, isNull);
    expect(h.session.hasPendingMirrorDesktopRestore, isFalse);
    expect(h.timers, isEmpty);
  });

  test('phone grid wins over desktop and blocks desktop SIGWINCH', () async {
    final h = await _makeHarness();
    addTearDown(h.session.dispose);
    addTearDown(h.handle.outputController.close);

    h.session.attachMirror();
    h.session.onMirrorPtyResize(84, 67);
    expect(h.handle.resizeCalls.last, (67, 84));
    final pushed = h.handle.resizeCalls.length;

    // A desktop layout pass while the phone owns the grid is remembered only.
    h.session.onTerminalPtyResize(120, 40);
    expect(h.handle.resizeCalls.length, pushed);
    expect(h.session.viewWidth, 84);
    expect(h.session.viewHeight, 67);
    expect(h.session.mirrorTakeover.value?.cols, 84);
    expect(h.session.mirrorTakeover.value?.rows, 67);
  });

  test(
    'last detach clears takeover now and restores desktop after grace',
    () async {
      final h = await _makeHarness();
      addTearDown(h.session.dispose);
      addTearDown(h.handle.outputController.close);

      h.session.attachMirror();
      h.session.onMirrorPtyResize(84, 67);
      h.session.detachMirror();

      // Zero-viewer semantics: the pane is released synchronously.
      expect(h.session.mirrorTakeover.value, isNull);
      expect(h.session.hasPendingMirrorDesktopRestore, isTrue);
      expect(h.activeTimers, hasLength(1));

      h.fireTimers();
      expect(h.handle.resizeCalls.last, (24, 80));
      expect(h.session.hasPendingMirrorDesktopRestore, isFalse);
    },
  );

  test('resubscribing inside the grace window cancels the restore', () async {
    final h = await _makeHarness();
    addTearDown(h.session.dispose);
    addTearDown(h.handle.outputController.close);

    h.session.attachMirror();
    h.session.onMirrorPtyResize(84, 67);
    h.session.detachMirror();
    final pushed = h.handle.resizeCalls.length;

    // Tab switch A→B→A: the phone comes straight back.
    h.session.attachMirror();
    expect(h.activeTimers, isEmpty);
    h.fireTimers();
    expect(h.handle.resizeCalls.length, pushed);
    expect(h.session.mirrorTakeover.value?.viewers, 1);
    expect(h.session.mirrorTakeover.value?.cols, 84);
  });

  test('only the last of several subscribers schedules the restore', () async {
    final h = await _makeHarness();
    addTearDown(h.session.dispose);
    addTearDown(h.handle.outputController.close);

    h.session.attachMirror();
    h.session.attachMirror();
    h.session.onMirrorPtyResize(84, 67);

    h.session.detachMirror();
    expect(h.session.mirrorTakeover.value?.viewers, 1);
    expect(h.session.hasPendingMirrorDesktopRestore, isFalse);
    expect(h.timers, isEmpty);

    h.session.detachMirror();
    expect(h.session.mirrorTakeover.value, isNull);
    expect(h.activeTimers, hasLength(1));
  });

  test('real desktop resize inside the grace window pushes at once', () async {
    final h = await _makeHarness();
    addTearDown(h.session.dispose);
    addTearDown(h.handle.outputController.close);

    h.session.attachMirror();
    h.session.onMirrorPtyResize(84, 67);
    h.session.detachMirror();
    expect(h.activeTimers, hasLength(1));

    h.session.onTerminalPtyResize(132, 44);
    expect(h.handle.resizeCalls.last, (44, 132));
    expect(h.session.hasPendingMirrorDesktopRestore, isFalse);
    h.fireTimers();
    expect(h.handle.resizeCalls.last, (44, 132));
  });

  test(
    'explicit input release hands keyboard and grid back to desktop',
    () async {
      final h = await _makeHarness();
      addTearDown(h.session.dispose);
      addTearDown(h.handle.outputController.close);

      h.session.attachMirror();
      h.session.onMirrorPtyResize(84, 67);
      h.session.releaseMirrorInput();

      expect(h.session.mirrorTakeover.value?.inputOwnedByPhone, isFalse);
      expect(h.session.mirrorTakeover.value?.viewers, 1);
      expect(h.handle.resizeCalls.last, (24, 80));

      // A still-attached phone must not steal the grid back.
      final pushed = h.handle.resizeCalls.length;
      h.session.onMirrorPtyResize(90, 30);
      expect(h.handle.resizeCalls.length, pushed);
      expect(h.session.viewWidth, 80);
    },
  );

  test('a phone resize without viewers is ignored', () async {
    final h = await _makeHarness();
    addTearDown(h.session.dispose);
    addTearDown(h.handle.outputController.close);

    final pushed = h.handle.resizeCalls.length;
    h.session.onMirrorPtyResize(84, 67);
    expect(h.handle.resizeCalls.length, pushed);
    expect(h.session.mirrorTakeover.value, isNull);
  });

  test('dispose drops the pending restore — no stale callback fires', () async {
    final h = await _makeHarness();
    addTearDown(h.handle.outputController.close);

    h.session.attachMirror();
    h.session.onMirrorPtyResize(84, 67);
    h.session.detachMirror();
    final pushed = h.handle.resizeCalls.length;
    final timers = List<_ManualTimer>.from(h.timers);

    h.session.dispose();
    for (final timer in timers) {
      timer.fire();
    }
    expect(h.handle.resizeCalls.length, pushed);
  });

  test('phone resize before the PTY is ready is queued, not dropped', () async {
    final h = await _makeHarness(connect: false);
    addTearDown(h.session.dispose);
    addTearDown(h.handle.outputController.close);

    h.session.attachMirror();
    h.session.onMirrorPtyResize(84, 67);
    expect(h.handle.resizeCalls, isEmpty);
    expect(h.session.viewWidth, 84);
    expect(h.session.viewHeight, 67);

    h.session.detachMirror();
    h.fireTimers();
    expect(h.session.viewWidth, 80);
    expect(h.session.viewHeight, 24);
  });
}
