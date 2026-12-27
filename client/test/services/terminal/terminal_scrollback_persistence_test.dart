import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/terminal/terminal_export.dart';
import 'package:teampilot/services/terminal/terminal_scrollback_recorder.dart';
import 'package:teampilot/services/terminal/terminal_scrollback_store.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/terminal_transport.dart';

import '../../support/flush_terminal_engine.dart';

/// Minimal fake PTY; the single-subscription controller buffers output pushed
/// before the session subscribes.
class _FakeTransport implements TerminalTransport {
  _FakeTransport();

  final outputController = StreamController<Uint8List>();
  final doneCompleter = Completer<int>();
  var closed = false;

  @override
  Stream<Uint8List> get output => outputController.stream;

  @override
  Future<int> get done => doneCompleter.future;

  @override
  int? get pid => null;

  @override
  void close() {
    closed = true;
    if (!doneCompleter.isCompleted) doneCompleter.complete(0);
  }

  @override
  void resize(int rows, int columns) {}

  @override
  void write(Uint8List data) {}

  Future<void> dispose() async {
    if (!doneCompleter.isCompleted) doneCompleter.complete(0);
    await outputController.close();
  }
}

TransportStarter _starter(_FakeTransport Function() next) =>
    (
      executable, {
      required arguments,
      required workingDirectory,
      required columns,
      required rows,
      environment,
    }) async => next();

/// Store that serves the saved stream only after [delay], simulating a slow
/// (SSH / WSL) backend.
final class _SlowStore implements TerminalScrollbackStore {
  _SlowStore(this.inner, this.delay);

  final TerminalScrollbackStore inner;
  final Duration delay;

  @override
  String pathFor(String key) => inner.pathFor(key);

  @override
  Future<Uint8List?> load(String key) async {
    final snapshot = await inner.load(key);
    await Future<void>.delayed(delay);
    return snapshot;
  }

  @override
  Future<void> save(String key, List<int> bytes) => inner.save(key, bytes);

  @override
  Future<void> delete(String key) => inner.delete(key);
}

Future<void> _settle([int milliseconds = 40]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  group('TerminalScrollbackBuffer', () {
    test('trims at a newline boundary when over the byte cap', () {
      final buffer = TerminalScrollbackBuffer(maxBytes: 12, maxLines: 100);
      buffer.add(utf8.encode('aaaa\nbbbb\ncccc\n'));
      expect(utf8.decode(buffer.toBytes()), 'bbbb\ncccc\n');
    });

    test('drops the oldest lines when over the line cap', () {
      final buffer = TerminalScrollbackBuffer(maxBytes: 1024, maxLines: 2);
      buffer.add(utf8.encode('l1\nl2\nl3\n'));
      expect(utf8.decode(buffer.toBytes()), 'l2\nl3\n');
      expect(buffer.lineCount, 2);
    });

    test('keeps only the tail of a chunk bigger than the whole budget', () {
      final buffer = TerminalScrollbackBuffer(maxBytes: 8, maxLines: 100);
      buffer.add(utf8.encode('x1\nx2\nx3\nx4\n'));
      final text = utf8.decode(buffer.toBytes());
      expect(text.length, lessThanOrEqualTo(8));
      expect(text, 'x3\nx4\n');
    });
  });

  group('TerminalScrollbackStore', () {
    late Directory tempDir;
    late FileTerminalScrollbackStore store;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tp_scrollback_');
      store = FileTerminalScrollbackStore(
        fs: LocalFilesystem(),
        rootPath: '${tempDir.path}${Platform.pathSeparator}scrollback',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('round-trips raw bytes including control codes', () async {
      final payload = Uint8List.fromList([
        ...utf8.encode('\x1b[32mhello\x1b[0m\r\n'),
        0xFF,
        0x00,
        0x0A,
      ]);
      await store.save('pane:a', payload);
      expect(await store.load('pane:a'), payload);
      expect(File(store.pathFor('pane:a')).existsSync(), isTrue);
    });

    test(
      'isolates keys and keeps traversal-shaped keys inside the root',
      () async {
        await store.save('pane:a', utf8.encode('aaa\n'));
        await store.save('pane:b', utf8.encode('bbb\n'));
        await store.save('../../escape', utf8.encode('ccc\n'));

        expect(store.pathFor('pane:a'), isNot(store.pathFor('pane:b')));
        expect(exportPlain(await store.load('pane:a')), 'aaa\n');
        expect(exportPlain(await store.load('pane:b')), 'bbb\n');
        expect(exportPlain(await store.load('../../escape')), 'ccc\n');
        for (final key in ['pane:a', 'pane:b', '../../escape']) {
          expect(store.pathFor(key).startsWith(store.rootPath), isTrue);
        }
      },
    );

    test('garbage / truncated files are discarded, not replayed', () async {
      final path = store.pathFor('pane:corrupt');
      await File(path).create(recursive: true);
      await File(path).writeAsString('not-a-scrollback-file');
      expect(await store.load('pane:corrupt'), isNull);
      expect(File(path).existsSync(), isFalse);

      await store.save('pane:crc', utf8.encode('hello\n'));
      final saved = File(store.pathFor('pane:crc'));
      final text = saved.readAsStringSync();
      final newline = text.indexOf('\n');
      // Flip one payload character so the CRC no longer matches.
      final tampered =
          '${text.substring(0, newline)}\n${text.substring(newline + 1).replaceFirst('a', 'b')}';
      saved.writeAsStringSync(tampered);
      expect(await store.load('pane:crc'), isNull);
    });

    test('missing and blank files load as null', () async {
      expect(await store.load('pane:missing'), isNull);
      final path = store.pathFor('pane:blank');
      await File(path).create(recursive: true);
      await File(path).writeAsString('');
      expect(await store.load('pane:blank'), isNull);
    });

    test('delete removes the stored stream', () async {
      await store.save('pane:del', utf8.encode('bye\n'));
      await store.delete('pane:del');
      expect(await store.load('pane:del'), isNull);
      expect(File(store.pathFor('pane:del')).existsSync(), isFalse);
    });
  });

  group('TerminalScrollbackRecorder', () {
    test('flushes on threshold, keeps old history on the next flush', () async {
      final store = MemoryTerminalScrollbackStore();
      await store.save('pane:r', utf8.encode('old\n'));

      final recorder = TerminalScrollbackRecorder(
        key: 'pane:r',
        store: store,
        flushThresholdBytes: 4,
      );
      final saved = await recorder.loadSaved();
      expect(utf8.decode(saved!), 'old\n');

      recorder.recordBytes(utf8.encode('new\n'));
      await recorder.flush();
      expect(utf8.decode(store.streams['pane:r']!), 'old\nnew\n');
    });

    test('a delayed restore cannot resurrect cleared history', () async {
      final store = MemoryTerminalScrollbackStore();
      await store.save('pane:late', utf8.encode('before\n'));
      final recorder = TerminalScrollbackRecorder(
        key: 'pane:late',
        store: _SlowStore(store, Duration.zero),
      );
      final pending = recorder.loadSaved();
      await recorder.clear();
      expect(await pending, isNull);
      expect(recorder.bufferedBytes, 0);
      recorder.recordBytes(utf8.encode('after\n'));
      await recorder.dispose();
      expect(utf8.decode(store.streams['pane:late']!), 'after\n');
    });

    test('does not write before the flush threshold', () async {
      final store = MemoryTerminalScrollbackStore();
      final recorder = TerminalScrollbackRecorder(
        key: 'pane:small',
        store: store,
        flushThresholdBytes: 1024,
      );
      recorder.recordBytes(utf8.encode('tail\n'));
      await _settle(10);
      expect(store.saveCount, 0);
      await recorder.flush();
      expect(store.saveCount, 1);
    });

    test('clear drops buffer and file; dispose flushes once', () async {
      final store = MemoryTerminalScrollbackStore();
      final recorder = TerminalScrollbackRecorder(
        key: 'pane:clear',
        store: store,
        flushThresholdBytes: 1024,
      );
      recorder.recordBytes(utf8.encode('data\n'));
      await recorder.flush();
      await recorder.clear();
      expect(store.streams, isEmpty);
      expect(recorder.bufferedBytes, 0);

      recorder.recordBytes(utf8.encode('after-clear\n'));
      await recorder.dispose();
      expect(utf8.decode(store.streams['pane:clear']!), 'after-clear\n');

      recorder.recordBytes(utf8.encode('ignored\n'));
      await recorder.flush();
      expect(utf8.decode(store.streams['pane:clear']!), 'after-clear\n');
    });

    test('store failures never escape to the caller', () async {
      final recorder = TerminalScrollbackRecorder(
        key: 'pane:fail',
        store: _ThrowingStore(),
        flushThresholdBytes: 1,
      );
      recorder.recordBytes(utf8.encode('boom\n'));
      await recorder.flush();
      await recorder.dispose();
    });
  });

  group('replay payload', () {
    test('drops unterminated escape and partial UTF-8 tails', () {
      final raw = <int>[
        ...utf8.encode('ok\r\n'),
        ...utf8.encode('\x1b[31mred'),
        0xE4,
        0xB8, // truncated 3-byte UTF-8 lead + one continuation
      ];
      final payload = terminalScrollbackReplayPayload(raw);
      final body = payload.sublist(
        0,
        payload.length - terminalScrollbackResyncSuffix.length,
      );
      expect(utf8.decode(body), 'ok\r\n\x1b[31mred');
      expect(
        payload.sublist(payload.length - terminalScrollbackResyncSuffix.length),
        terminalScrollbackResyncSuffix,
      );
    });

    test('drops an unterminated trailing CSI sequence', () {
      final raw = <int>[...utf8.encode('line\r\n'), ...utf8.encode('\x1b[3')];
      final payload = terminalScrollbackReplayPayload(raw);
      final body = payload.sublist(
        0,
        payload.length - terminalScrollbackResyncSuffix.length,
      );
      expect(utf8.decode(body), 'line\r\n');
    });

    test('key distinguishes runtime kind, cwd and executable', () {
      final a = terminalScrollbackKey(
        workingDirectory: r'C:\repo',
        executable: 'cmd.exe',
        runtimeKind: 'windows',
      );
      final b = terminalScrollbackKey(
        workingDirectory: r'C:\repo',
        executable: 'cmd.exe',
        runtimeKind: 'wsl',
      );
      final c = terminalScrollbackKey(
        workingDirectory: r'C:\repo2',
        executable: 'cmd.exe',
        runtimeKind: 'windows',
      );
      expect(a, isNot(b));
      expect(a, isNot(c));
      expect(
        terminalScrollbackKey(
          explicitKey: 'pane-7',
          workingDirectory: r'C:\repo',
          executable: 'cmd.exe',
        ),
        'pane:pane-7',
      );
    });
  });

  group('TerminalSession scrollback persistence', () {
    late Directory workDir;

    setUp(() {
      workDir = Directory.systemTemp.createTempSync('tp_scrollback_work_');
    });

    tearDown(() {
      if (workDir.existsSync()) workDir.deleteSync(recursive: true);
    });

    test(
      'restores saved history before live output on a fresh session',
      () async {
        final store = MemoryTerminalScrollbackStore();
        final first = _FakeTransport();
        final s1 = TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
          scrollbackStore: store,
          scrollbackKey: 'pane:restart',
          transportStarter: _starter(() => first),
        );
        addTearDown(() async {
          s1.dispose();
          await first.dispose();
        });

        s1.connect(workingDirectory: workDir.path);
        await _settle();
        first.outputController.add(
          Uint8List.fromList(utf8.encode('old-history\r\n')),
        );
        await _settle();
        await s1.flushScrollback();
        s1.disconnect();
        s1.dispose();

        final second = _FakeTransport();
        final s2 = TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
          scrollbackStore: store,
          scrollbackKey: 'pane:restart',
          transportStarter: _starter(() => second),
        );
        addTearDown(() async {
          s2.dispose();
          await second.dispose();
        });

        s2.connect(workingDirectory: workDir.path);
        await _settle();
        await flushTerminalEngine(s2.engine);
        expect(exportTerminalScrollback(s2.engine), contains('old-history'));

        second.outputController.add(
          Uint8List.fromList(utf8.encode('live-after-restart\r\n')),
        );
        await _settle();
        await flushTerminalEngine(s2.engine);
        final text = exportTerminalScrollback(s2.engine);
        expect(text, contains('old-history'));
        expect(text, contains('live-after-restart'));
        expect('old-history'.allMatches(text).length, 1);

        await s2.flushScrollback();
        final saved = utf8.decode(store.streams['pane:restart']!);
        expect(saved, contains('old-history'));
        expect(saved, contains('live-after-restart'));
      },
    );

    test('reconnect in the same session never replays twice', () async {
      final store = MemoryTerminalScrollbackStore();
      await store.save('pane:reconnect', utf8.encode('persisted-line\r\n'));

      var transports = <_FakeTransport>[];
      final session = TerminalSession(
        executable: 'shell',
        validateLaunch: false,
        parseExecutable: false,
        scrollbackStore: store,
        scrollbackKey: 'pane:reconnect',
        transportStarter: _starter(() {
          final transport = _FakeTransport();
          transports.add(transport);
          return transport;
        }),
      );
      addTearDown(() async {
        session.dispose();
        for (final transport in transports) {
          await transport.dispose();
        }
      });

      session.connect(workingDirectory: workDir.path);
      await _settle();
      await flushTerminalEngine(session.engine);
      expect(
        'persisted-line'.allMatches(exportTerminalScrollback(session.engine)),
        hasLength(1),
      );

      session.disconnect();
      session.connect(workingDirectory: workDir.path);
      await _settle();
      transports.last.outputController.add(
        Uint8List.fromList(utf8.encode('second-life\r\n')),
      );
      await _settle();
      await flushTerminalEngine(session.engine);
      final text = exportTerminalScrollback(session.engine);
      expect('persisted-line'.allMatches(text), hasLength(1));
      expect(text, contains('second-life'));
    });

    test(
      'slow saved-stream load is abandoned so live output is not blocked',
      () async {
        final backing = MemoryTerminalScrollbackStore();
        await backing.save('pane:slow', utf8.encode('stale-history\r\n'));
        final slow = _SlowStore(backing, const Duration(milliseconds: 250));
        final transport = _FakeTransport();
        final session = TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
          scrollbackStore: slow,
          scrollbackKey: 'pane:slow',
          scrollbackReplayTimeout: const Duration(milliseconds: 30),
          transportStarter: _starter(() => transport),
        );
        addTearDown(() async {
          session.dispose();
          await transport.dispose();
        });

        session.connect(workingDirectory: workDir.path);
        await _settle(50);
        transport.outputController.add(
          Uint8List.fromList(utf8.encode('live-now\r\n')),
        );
        await _settle(10);
        await flushTerminalEngine(session.engine);
        expect(exportTerminalScrollback(session.engine), contains('live-now'));

        // The late-arriving saved stream must not be replayed on top.
        await _settle(300);
        await flushTerminalEngine(session.engine);
        final text = exportTerminalScrollback(session.engine);
        expect(text, isNot(contains('stale-history')));
        expect(text, contains('live-now'));
      },
    );

    test(
      'corrupt saved file starts clean and is rewritten by live output',
      () async {
        final store = FileTerminalScrollbackStore(
          fs: LocalFilesystem(),
          rootPath: '${workDir.path}${Platform.pathSeparator}scrollback',
        );
        final key = 'pane:corrupt-session';
        final path = store.pathFor(key);
        await File(path).create(recursive: true);
        await File(path).writeAsString('garbled partial write');

        final transport = _FakeTransport();
        final session = TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
          scrollbackStore: store,
          scrollbackKey: key,
          transportStarter: _starter(() => transport),
        );
        addTearDown(() async {
          session.dispose();
          await transport.dispose();
        });

        session.connect(workingDirectory: workDir.path);
        await _settle();
        transport.outputController.add(
          Uint8List.fromList(utf8.encode('fresh-output\r\n')),
        );
        await _settle();
        await flushTerminalEngine(session.engine);
        final text = exportTerminalScrollback(session.engine);
        expect(text, isNot(contains('garbled')));
        expect(text, contains('fresh-output'));

        await session.flushScrollback();
        final restored = await store.load(key);
        expect(utf8.decode(restored!), contains('fresh-output'));
      },
    );

    test('clearScrollback drops the saved stream for that pane only', () async {
      final store = MemoryTerminalScrollbackStore();
      await store.save('pane:one', utf8.encode('one\r\n'));
      await store.save('pane:two', utf8.encode('two\r\n'));

      final transport = _FakeTransport();
      final session = TerminalSession(
        executable: 'shell',
        validateLaunch: false,
        parseExecutable: false,
        scrollbackStore: store,
        scrollbackKey: 'pane:one',
        transportStarter: _starter(() => transport),
      );
      addTearDown(() async {
        session.dispose();
        await transport.dispose();
      });

      session.connect(workingDirectory: workDir.path);
      await _settle();
      await session.clearScrollback();

      expect(store.streams.containsKey('pane:one'), isFalse);
      expect(utf8.decode(store.streams['pane:two']!), 'two\r\n');
    });

    test(
      'clear screen resets the engine, saved output and mirror together',
      () async {
        final store = MemoryTerminalScrollbackStore();
        final transport = _FakeTransport();
        final session = TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
          scrollbackStore: store,
          scrollbackKey: 'pane:clear',
          transportStarter: _starter(() => transport),
        );
        final mirrored = <int>[];
        final subscription = session.mirrorOutput.listen(mirrored.addAll);
        addTearDown(() async {
          await subscription.cancel();
          session.dispose();
          await transport.dispose();
        });
        session.connect(workingDirectory: workDir.path);
        await _settle();
        transport.outputController.add(utf8.encode('old-line\r\n' * 80));
        await _settle();
        await flushTerminalEngine(session.engine);
        await session.flushScrollback();
        expect(exportTerminalScrollback(session.engine), contains('old-line'));
        expect(store.streams, contains('pane:clear'));
        mirrored.clear();
        await session.clearTerminal();
        await flushTerminalEngine(session.engine);
        expect(
          exportTerminalScrollback(session.engine),
          isNot(contains('old-line')),
        );
        expect(session.engine.grid.historySize, 0);
        expect(session.engine.grid.cursorRow, 0);
        expect(session.engine.grid.cursorCol, 0);
        expect(store.streams, isNot(contains('pane:clear')));
        expect(utf8.decode(mirrored), '\x1b[2J\x1b[3J\x1b[H');
        expect(session.recentBuffer!.snapshot().bytes, mirrored);
        transport.outputController.add(utf8.encode('fresh-line'));
        await _settle();
        await session.flushScrollback();
        expect(utf8.decode((await store.load('pane:clear'))!), 'fresh-line');
      },
    );

    test('persistence can be disabled per session', () async {
      final store = MemoryTerminalScrollbackStore();
      final transport = _FakeTransport();
      final session = TerminalSession(
        executable: 'shell',
        validateLaunch: false,
        parseExecutable: false,
        scrollbackStore: store,
        scrollbackKey: 'pane:off',
        persistScrollback: false,
        transportStarter: _starter(() => transport),
      );
      addTearDown(() async {
        session.dispose();
        await transport.dispose();
      });

      session.connect(workingDirectory: workDir.path);
      await _settle();
      transport.outputController.add(Uint8List.fromList(utf8.encode('x\r\n')));
      await _settle();
      await session.flushScrollback();
      expect(session.scrollbackRecorder, isNull);
      expect(store.streams, isEmpty);
    });
  });
}

String exportPlain(Uint8List? bytes) => bytes == null ? '' : utf8.decode(bytes);

final class _ThrowingStore implements TerminalScrollbackStore {
  @override
  String pathFor(String key) => 'throwing://$key';

  @override
  Future<Uint8List?> load(String key) async =>
      throw const FileSystemException('boom');

  @override
  Future<void> save(String key, List<int> bytes) async =>
      throw const FileSystemException('boom');

  @override
  Future<void> delete(String key) async =>
      throw const FileSystemException('boom');
}
