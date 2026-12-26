import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/pairing/pairing_frames.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/services/pairing/pairing_rpc_handler.dart';
import 'package:teampilot/services/pairing/pairing_workspace_index.dart';
import 'package:teampilot/services/pairing/recent_pty_buffer.dart';
import 'package:teampilot/services/pairing/session_catalog.dart';
import 'package:teampilot/services/pairing/terminal_mode_resync.dart';
import '../../support/pairing_upload_doubles.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';

class _MockSession extends Mock implements TerminalSession {}

Uint8List _json(Map<String, Object?> data) => PairingCodec.encodeJson(data);

void main() {
  setUpAll(() => registerFallbackValue(Uint8List(0)));

  late _MockSession session;
  late StreamController<Uint8List> mirror;
  late SessionCatalog catalog;
  late List<Uint8List> sent;
  late PairingRpcHandler handler;

  SessionCatalogEntry makeEntry() => SessionCatalogEntry(
    const PairedSessionRef(
      catalogId: 'ws:p1',
      title: 'shell',
      subtitle: 'zsh',
      workspaceId: 'wsA',
      paneId: 'p1',
    ),
    session,
  );

  setUp(() {
    session = _MockSession();
    mirror = StreamController<Uint8List>.broadcast();
    when(() => session.mirrorOutput).thenAnswer((_) => mirror.stream);
    when(() => session.viewWidth).thenReturn(100);
    when(() => session.viewHeight).thenReturn(30);
    when(() => session.recentBuffer).thenReturn(null);
    when(() => session.writeRemoteInput(any())).thenReturn(null);
    when(() => session.onTerminalPtyResize(any(), any())).thenReturn(null);
    when(() => session.attachMirror()).thenReturn(null);
    when(() => session.detachMirror()).thenReturn(null);
    // The subscribe path reads it to build the mirror's mode resync.
    when(() => session.cursorVisible).thenReturn(true);

    catalog = SessionCatalog()..addSource(() => [makeEntry()]);
    sent = [];
    handler = PairingRpcHandler(
      catalog: catalog,
      send: sent.add,
      uploadOpener: noopUploadOpener,
      batchWindow: const Duration(milliseconds: 1),
    );
  });

  tearDown(() {
    handler.dispose();
    mirror.close();
  });

  PairingFrame decodeLast() => PairingCodec.decode(sent.last);

  test('session.list reports catalog entries with live cols/rows', () {
    handler.handle(
      PairingCodec.decode(_json({'id': 1, 'method': 'session.list'})),
    );
    final frame = decodeLast() as JsonFrame;
    final sessions = (frame.data['result'] as Map)['sessions'] as List;
    expect(sessions, hasLength(1));
    final s = sessions.single as Map;
    expect(s['catalogId'], 'ws:p1');
    expect(s['cols'], 100);
    expect(s['rows'], 30);
    expect(s['mode'], 'terminal');
  });

  test('session.list reports a pane in chat mode as chat', () {
    final withChat = PairingRpcHandler(
      catalog: catalog,
      send: sent.add,
      uploadOpener: noopUploadOpener,
      batchWindow: const Duration(milliseconds: 1),
      // The mode is a property of the pane, not of whether a transcript has
      // been read yet.
      paneMode: (paneId) => paneId == 'p1' ? PaneMode.chat : PaneMode.terminal,
      chatTranscript: (paneId) => paneId == 'p1'
          ? const ChatTranscriptSnapshot(rows: [], family: 'claude')
          : null,
    );
    addTearDown(withChat.dispose);

    withChat.handle(
      PairingCodec.decode(_json({'id': 1, 'method': 'session.list'})),
    );
    final sessions =
        ((decodeLast() as JsonFrame).data['result'] as Map)['sessions'] as List;

    expect((sessions.single as Map)['mode'], 'chat');
  });

  test('chat.read answers terminal mode for a pane showing the grid', () {
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 2,
          'method': 'chat.read',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );

    final result = (decodeLast() as JsonFrame).data['result'] as Map;
    expect(result['mode'], 'terminal');
    expect(result.containsKey('transcript'), isFalse);
  });

  test('chat.read carries the rows of a pane in chat mode', () {
    final withChat = PairingRpcHandler(
      catalog: catalog,
      send: sent.add,
      uploadOpener: noopUploadOpener,
      batchWindow: const Duration(milliseconds: 1),
      paneMode: (_) => PaneMode.chat,
      chatTranscript: (_) => const ChatTranscriptSnapshot(
        rows: [
          ChatTranscriptRow(
            id: 'u1#text',
            kind: ChatTranscriptRowKind.user,
            text: 'hi',
          ),
        ],
        family: 'claude',
        sessionId: 's1',
        busy: true,
      ),
    );
    addTearDown(withChat.dispose);

    withChat.handle(
      PairingCodec.decode(
        _json({
          'id': 3,
          'method': 'chat.read',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );

    final result = (decodeLast() as JsonFrame).data['result'] as Map;
    expect(result['mode'], 'chat');
    final transcript = result['transcript'] as Map;
    expect(transcript['busy'], isTrue);
    expect((transcript['rows'] as List).single, containsPair('text', 'hi'));
  });

  test('chat.read omits 1000 idle rows and invalidates on new snapshots', () {
    ChatTranscriptSnapshot? current = ChatTranscriptSnapshot(
      rows: [
        for (var i = 0; i < 1000; i++)
          ChatTranscriptRow(
            id: 'm$i',
            kind: ChatTranscriptRowKind.user,
            text: 'a sufficiently long message for a large conversation',
          ),
      ],
    );
    final host = PairingRpcHandler(
      catalog: catalog,
      send: sent.add,
      uploadOpener: noopUploadOpener,
      paneMode: (_) => PaneMode.chat,
      chatTranscript: (_) => current,
    );
    addTearDown(host.dispose);
    Map read([Object? revision, bool delta = false]) {
      host.handle(
        PairingCodec.decode(
          _json({
            'id': 3,
            'method': 'chat.read',
            'params': {
              'catalogId': 'ws:p1',
              if (revision != null) 'ifRevision': revision,
              if (delta) 'delta': 1,
            },
          }),
        ),
      );
      return (decodeLast() as JsonFrame).data['result'] as Map;
    }

    final first = read();
    final fullBytes = sent.last.length;
    final idle = read(first['revision']);
    expect(idle['unchanged'], isTrue);
    expect(idle.containsKey('transcript'), isFalse);
    expect(sent.last.length, lessThan(160));
    expect(fullBytes, greaterThan(50000));
    current = ChatTranscriptSnapshot(
      rows: [
        ...current.rows,
        const ChatTranscriptRow(
          id: 'reply',
          kind: ChatTranscriptRowKind.assistant,
          text: 'streamed',
        ),
      ],
      busy: true,
    );
    final next = read(idle['revision'], true);
    expect(next.containsKey('transcript'), isFalse);
    expect(next['delta'], containsPair('keep', 1000));
    expect(next['delta'], containsPair('baseRevision', idle['revision']));
    expect(sent.last.length, lessThan(380));
    final stale = read(idle['revision'], true);
    expect(stale.containsKey('transcript'), isTrue);
    expect(stale.containsKey('delta'), isFalse);
    current = ChatTranscriptSnapshot(rows: current.rows, busy: true);
    final changed = read(stale['revision']);
    expect(changed['revision'], isNot(idle['revision']));
    expect(changed['transcript'], containsPair('busy', true));
    expect(read().containsKey('transcript'), isTrue);
    current = null;
    expect(read(changed['revision']).containsKey('unchanged'), isFalse);
  });

  test('chat.read rejects an unknown session', () {
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 4,
          'method': 'chat.read',
          'params': {'catalogId': 'ws:gone'},
        }),
      ),
    );

    final frame = decodeLast() as JsonFrame;
    expect(frame.data['error'], isNotNull);
  });

  test(
    'chat actions require a live matching mirror and never leak into the shell',
    () {
      final actions = <String>[];
      final rpc = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        paneMode: (_) => PaneMode.chat,
        chatTranscript: (_) =>
            const ChatTranscriptSnapshot(controls: ChatControls(ready: true)),
        chatAction: (pane, action, value, id) {
          actions.add('$pane/$action/$value/$id');
          return true;
        },
      );
      addTearDown(rpc.dispose);
      void call(String method, Map<String, Object?> params) => rpc.handle(
        PairingCodec.decode(
          _json({'id': 1, 'method': method, 'params': params}),
        ),
      );
      void send(int sub) => call('chat.action', {
        'sub': sub,
        'action': 'answer',
        'value': 'false',
        'requestId': 'a',
      });
      send(1);
      expect((decodeLast() as JsonFrame).data['error'], isNotNull);
      call('terminal.subscribe', {'catalogId': 'ws:p1'});
      send(2);
      expect(actions, isEmpty);
      send(1);
      expect(actions, ['p1/answer/false/a']);
      call('chat.read', {'catalogId': 'ws:p1'});
      final data = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(data['actions'], isTrue);
      expect(data['transcript']['controls']['ready'], true);
      call('terminal.unsubscribe', {'sub': 1});
      send(1);
      expect(actions, hasLength(1));
      verifyNever(() => session.writeRemoteInput(any()));
    },
  );

  test(
    'chat action waits for Pi and rejects a stale subscription or negative receipt',
    () async {
      var receipt = Completer<bool>();
      final rpc = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        paneMode: (_) => PaneMode.chat,
        chatAction: (_, _, _, _) => receipt.future,
      );
      addTearDown(rpc.dispose);
      void call(int id, String method, Map<String, Object?> params) =>
          rpc.handle(
            PairingCodec.decode(
              _json({'id': id, 'method': method, 'params': params}),
            ),
          );
      call(1, 'terminal.subscribe', {'catalogId': 'ws:p1'});
      for (final n in [2, 3, 4]) {
        receipt = Completer<bool>();
        final before = sent.length;
        call(n, 'chat.action', {'sub': 1, 'action': 'steer', 'value': 'next'});
        expect(sent.length, before);
        if (n == 4) call(5, 'terminal.unsubscribe', {'sub': 1});
        receipt.complete(n != 2);
        await Future<void>.delayed(Duration.zero);
        final reply = (decodeLast() as JsonFrame).data;
        expect(reply['id'], n);
        expect(reply['error'], n == 3 ? isNull : isNotNull);
      }
      verifyNever(() => session.writeRemoteInput(any()));
    },
  );

  test(
    'workbench resolves the subscribed pane and rejects old subscriptions and arbitrary launch commands',
    () async {
      final gate = Completer<void>();
      final calls = <String>[];
      final rpc = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workbench: (id, action, args, active) async {
          calls.add('$id/$action');
          expect(active(), isTrue);
          await gate.future;
          expect(active(), isFalse);
          return {
            'items': ['stale'],
          };
        },
        activator: (request) async {
          calls.add('launch/${request.launch}');
          expect(request.paneId, isNull);
          return const PairingActivationResult(catalogId: 'ws:p1');
        },
      );
      addTearDown(rpc.dispose);
      void call(String method, Map<String, Object?> params) => rpc.handle(
        PairingCodec.decode(
          _json({'id': 1, 'method': method, 'params': params}),
        ),
      );
      call('workbench.call', {'sub': 1, 'action': 'board'});
      call('session.launch', {
        'workspaceId': 'wsA',
        'launch': 'invalid command',
      });
      for (final id in [
        'cli:terminal',
        'cli:pi --print',
        'cli:cli:pi',
        'cli:',
      ]) {
        call('session.launch', {'workspaceId': 'wsA', 'launch': id});
      }
      expect(calls, isEmpty);
      call('session.launch', {'workspaceId': 'wsA', 'launch': 'cli:pi'});
      call('session.launch', {
        'workspaceId': 'wsA',
        'launch': 'codex',
        'paneId': 'foreign',
      });
      await Future<void>.delayed(Duration.zero);
      expect((decodeLast() as JsonFrame).data['result'], isNotNull);
      call('terminal.subscribe', {'catalogId': 'ws:p1'});
      call('workbench.call', {
        'sub': 1,
        'action': 'files',
        'paneId': 'foreign',
      });
      call('terminal.unsubscribe', {'sub': 1});
      gate.complete();
      await Future<void>.delayed(Duration.zero);
      expect((decodeLast() as JsonFrame).data['error'], isNotNull);
      expect(calls, ['launch/cli:pi', 'launch/codex', 'p1/files']);
      verifyNever(() => session.writeRemoteInput(any()));
    },
  );

  test(
    'workbench guard follows one subscription even on the same pane',
    () async {
      final guards = <bool Function()>[];
      final rpc = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workbench: (id, action, args, active) async {
          guards.add(active);
          return {'ok': true};
        },
      );
      addTearDown(rpc.dispose);
      void call(String method, Map<String, Object?> params) => rpc.handle(
        PairingCodec.decode(
          _json({'id': 1, 'method': method, 'params': params}),
        ),
      );
      call('terminal.subscribe', {'catalogId': 'ws:p1'});
      for (final op in ['preview', 'apply']) {
        call('workbench.call', {
          'sub': 1,
          'action': 'graphAssignment',
          'op': op,
        });
      }
      await Future<void>.delayed(Duration.zero);
      expect(guards, hasLength(2));
      expect(guards.first, same(guards.last));
      expect(guards.first(), isTrue);
      call('terminal.unsubscribe', {'sub': 1});
      call('terminal.subscribe', {'catalogId': 'ws:p1'});
      call('workbench.call', {
        'sub': 2,
        'action': 'graphAssignment',
        'op': 'apply',
      });
      await Future<void>.delayed(Duration.zero);
      expect(guards, hasLength(3));
      expect(guards.last, isNot(same(guards.first)));
      expect(guards.first(), isFalse);
      expect(guards.last(), isTrue);
    },
  );

  test(
    'save consumes one preview and only uses the file that was read',
    () async {
      final saved = <Map<String, Object?>>[];
      final rpc = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workbench: (id, action, args, active) async {
          if (action == 'files') return {'scope': 'private', 'text': 'source'};
          saved.add(args);
          return {'saved': true};
        },
      );
      addTearDown(rpc.dispose);
      rpc.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'terminal.subscribe',
            'params': {'catalogId': 'ws:p1'},
          }),
        ),
      );
      Future<Map> invoke(String action, {int? version}) async {
        rpc.handle(
          PairingCodec.decode(
            _json({
              'id': 2,
              'method': 'workbench.call',
              'params': {
                'sub': 1,
                'action': action,
                'parts': [action == 'files' ? 'a.txt' : 'other.txt'],
                'version': version,
                'original': 'spoof',
                'text': 'edited',
              },
            }),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        return (decodeLast() as JsonFrame).data;
      }

      expect((await invoke('save', version: 0))['error'], isNotNull);
      final preview = (await invoke('files'))['result'] as Map;
      expect(preview.containsKey('scope'), isFalse);
      final version = preview['version'] as int;
      expect((await invoke('save', version: version - 1))['error'], isNotNull);
      expect((await invoke('save', version: version))['result'], {
        'saved': true,
      });
      expect(saved.single, {
        'parts': ['a.txt'],
        'text': 'edited',
        'original': 'source',
        'scope': 'private',
      });
      expect((await invoke('save', version: version))['error'], isNotNull);
      expect(saved, hasLength(1));
    },
  );

  test('subscribe replies sub/cols/rows/seq and sends snapshot first', () async {
    final buffer = RecentPtyBuffer()..append(Uint8List.fromList([1, 2, 3]));
    when(() => session.recentBuffer).thenReturn(buffer);

    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 7,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );

    // Two frames: the RPC result, then the snapshot binary frame.
    final result = PairingCodec.decode(sent[0]) as JsonFrame;
    final res = result.data['result'] as Map;
    expect(res['sub'], 1);
    expect(res['cols'], 100);
    expect(res['rows'], 30);
    expect(res['seq'], 3);

    final snap = PairingCodec.decode(sent[1]) as SnapshotFrame;
    expect(snap.sub, 1);
    expect(snap.seq, 3);
    // The mode resync leads, then the retained bytes. The ring holds no terminal
    // state, so without the preamble a fresh mirror engine keeps whatever modes
    // it booted with — see [terminalModeResync].
    expect(
      snap.bytes,
      Uint8List.fromList([...terminalModeResync(cursorVisible: true), 1, 2, 3]),
    );
  });

  test('subscribe hides the mirror cursor when the pane has it hidden', () {
    // The symptom this fixes: a full-screen program sends `CSI ?25l` once at
    // startup and draws its own caret, so a mirror that never hears the hide
    // paints a second, blinking cursor on top of the drawn one.
    when(() => session.cursorVisible).thenReturn(false);
    final buffer = RecentPtyBuffer()..append(Uint8List.fromList([1]));
    when(() => session.recentBuffer).thenReturn(buffer);
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );

    final snap = PairingCodec.decode(sent[1]) as SnapshotFrame;
    expect(
      snap.bytes,
      Uint8List.fromList([...terminalModeResync(cursorVisible: false), 1]),
    );
  });

  test('subscribe still sends the resync when the ring is empty', () {
    // A pane that has produced nothing yet still has modes worth carrying over,
    // so the snapshot frame must not be skipped just because there are no bytes.
    when(() => session.cursorVisible).thenReturn(false);
    when(() => session.recentBuffer).thenReturn(RecentPtyBuffer());
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );

    final snap = PairingCodec.decode(sent[1]) as SnapshotFrame;
    expect(snap.seq, 0);
    expect(snap.bytes, terminalModeResync(cursorVisible: false));
  });

  test('live output after subscribe is batched into an output frame', () async {
    final buffer = RecentPtyBuffer();
    when(() => session.recentBuffer).thenReturn(buffer);
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );
    sent.clear();

    buffer.append(Uint8List.fromList([9, 9]));
    mirror.add(Uint8List.fromList([9, 9]));
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final out = decodeLast() as OutputFrame;
    expect(out.sub, 1);
    expect(out.bytes, Uint8List.fromList([9, 9]));
    expect(out.seq, 2);
  });

  test('subscribe to an unknown catalogId replies error', () {
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 3,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'nope'},
        }),
      ),
    );
    final frame = decodeLast() as JsonFrame;
    expect(frame.data['error'], contains('no such session'));
  });

  test('input frame forwards raw bytes to the session', () {
    // Subscribe first so the sub exists.
    when(() => session.recentBuffer).thenReturn(RecentPtyBuffer());
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );
    handler.handle(
      PairingCodec.decode(
        PairingCodec.encodeInput(1, Uint8List.fromList([65, 66])),
      ),
    );
    final captured =
        verify(() => session.writeRemoteInput(captureAny())).captured.single
            as Uint8List;
    expect(captured, Uint8List.fromList([65, 66]));
  });

  test('resize forwards cols/rows to the session', () {
    when(() => session.recentBuffer).thenReturn(RecentPtyBuffer());
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );
    handler.handle(
      PairingCodec.decode(
        _json({
          'method': 'terminal.resize',
          'params': {'sub': 1, 'cols': 120, 'rows': 40},
        }),
      ),
    );
    verify(() => session.onTerminalPtyResize(120, 40)).called(1);
  });

  test('unsubscribe sends terminal.closed and cancels the listener', () {
    when(() => session.recentBuffer).thenReturn(RecentPtyBuffer());
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );
    sent.clear();
    handler.handle(
      PairingCodec.decode(
        _json({
          'method': 'terminal.unsubscribe',
          'params': {'sub': 1},
        }),
      ),
    );
    final closed = sent
        .map(PairingCodec.decode)
        .whereType<JsonFrame>()
        .firstWhere((f) => f.data['method'] == 'terminal.closed');
    expect((closed.data['params'] as Map)['sub'], 1);
  });

  test('subscribe attaches the desktop mirror takeover once', () {
    when(() => session.recentBuffer).thenReturn(RecentPtyBuffer());
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );
    verify(() => session.attachMirror()).called(1);
    verifyNever(() => session.detachMirror());
  });

  test('unsubscribe detaches the mirror takeover', () {
    when(() => session.recentBuffer).thenReturn(RecentPtyBuffer());
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );
    handler.handle(
      PairingCodec.decode(
        _json({
          'method': 'terminal.unsubscribe',
          'params': {'sub': 1},
        }),
      ),
    );
    verify(() => session.detachMirror()).called(1);
  });

  test('dispose detaches every live mirror (dropped-link path)', () {
    when(() => session.recentBuffer).thenReturn(RecentPtyBuffer());
    handler.handle(
      PairingCodec.decode(
        _json({
          'id': 1,
          'method': 'terminal.subscribe',
          'params': {'catalogId': 'ws:p1'},
        }),
      ),
    );
    handler.dispose();
    // Never got an unsubscribe — the desktop still has to be released.
    verify(() => session.detachMirror()).called(1);
  });

  test('unknown method replies with an error', () {
    handler.handle(
      PairingCodec.decode(_json({'id': 5, 'method': 'bogus.method'})),
    );
    final frame = decodeLast() as JsonFrame;
    expect(frame.data['error'], contains('unknown method'));
  });

  test('ping replies pong, correlated by id', () {
    // The phone's resume probe rides on this: any answer — including an older
    // host's unknown-method error — proves the channel is alive, so the reply
    // must carry the id back.
    handler.handle(PairingCodec.decode(_json({'id': 42, 'method': 'ping'})));
    final frame = decodeLast() as JsonFrame;
    expect(frame.data['id'], 42);
    expect((frame.data['result'] as Map)['pong'], isTrue);
  });

  test('after dispose no frames are produced', () {
    handler.dispose();
    handler.handle(
      PairingCodec.decode(_json({'id': 1, 'method': 'session.list'})),
    );
    expect(sent, isEmpty);
  });

  group('workspace.list', () {
    test('unsupported when no index provider is injected', () async {
      handler.handle(
        PairingCodec.decode(_json({'id': 1, 'method': 'workspace.list'})),
      );
      await Future<void>.delayed(Duration.zero);
      final frame = decodeLast() as JsonFrame;
      expect(frame.data['error'], contains('unsupported'));
    });

    test('groups live panes under their owning workspace', () async {
      final otherPane = SessionCatalogEntry(
        const PairedSessionRef(
          catalogId: 'ws:p2',
          title: 'other term',
          subtitle: '/tmp',
          workspaceId: 'wsB',
          paneId: 'p2',
        ),
        session,
      );
      catalog = SessionCatalog()..addSource(() => [makeEntry(), otherPane]);
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceIndex: () async => const [
          PairingWorkspaceInfo(workspaceId: 'wsA', title: 'Workspace A'),
          PairingWorkspaceInfo(workspaceId: 'wsC', title: 'Dormant'),
        ],
      );

      handler.handle(
        PairingCodec.decode(_json({'id': 9, 'method': 'workspace.list'})),
      );
      await Future<void>.delayed(Duration.zero);

      final frame = decodeLast() as JsonFrame;
      final workspaces = (frame.data['result'] as Map)['workspaces'] as List;
      expect(workspaces, hasLength(2));

      final wsA = workspaces[0] as Map;
      expect(wsA['workspaceId'], 'wsA');
      // Only wsA's own pane — wsB's pane belongs to a workspace not listed.
      final panes = wsA['panes'] as List;
      expect(panes, hasLength(1));
      final pane = panes.single as Map;
      expect(pane['catalogId'], 'ws:p1');
      expect(pane['paneId'], 'p1');
      expect(pane['live'], true);
      expect(pane['cols'], 100);
      expect(pane['rows'], 30);

      // A workspace with nothing running still lists, so the phone can start one.
      final wsC = workspaces[1] as Map;
      expect(wsC['workspaceId'], 'wsC');
      expect(wsC['panes'], isEmpty);
      expect(wsC.containsKey('sessions'), false);
    });
  });

  group('session.activate', () {
    test('unsupported when no activator is injected', () async {
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'session.activate',
            'params': {'workspaceId': 'wsA', 'paneId': 'p1'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      final frame = decodeLast() as JsonFrame;
      expect(frame.data['error'], contains('unsupported'));
    });

    test('returns catalogId once the activator makes it live', () async {
      // Start with an empty catalog; the activator flips a live session in.
      var isLive = false;
      catalog = SessionCatalog()
        ..addSource(() => isLive ? [makeEntry()] : const []);
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        activatePollInterval: const Duration(milliseconds: 5),
        activator: (req) async {
          isLive = true;
          return const PairingActivationResult(catalogId: 'ws:p1');
        },
      );

      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 4,
            'method': 'session.activate',
            'params': {'workspaceId': 'wsA', 'paneId': 'p1'},
          }),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final frame = decodeLast() as JsonFrame;
      final res = frame.data['result'] as Map;
      expect(res['catalogId'], 'ws:p1');
      expect(res['cols'], 100);
      expect(res['fallback'], false);
    });

    test('errors when the session never becomes live', () async {
      catalog = SessionCatalog()..addSource(() => const []);
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        activateTimeout: const Duration(milliseconds: 20),
        activatePollInterval: const Duration(milliseconds: 5),
        activator: (req) async =>
            const PairingActivationResult(catalogId: 'ws:p1'),
      );

      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 5,
            'method': 'session.activate',
            'params': {'workspaceId': 'wsA', 'paneId': 'p1'},
          }),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));

      final frame = decodeLast() as JsonFrame;
      expect(frame.data['error'], contains('did not become live'));
    });
  });

  group('workspace.list groups', () {
    test('emits groups and each workspace groupId', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceIndex: () async => const [
          PairingWorkspaceInfo(workspaceId: 'wsA', title: 'A', groupId: 'g1'),
        ],
        groupIndex: () async => const [
          PairingGroupInfo(id: 'g1', name: 'Group One', order: 0),
        ],
      );

      handler.handle(
        PairingCodec.decode(_json({'id': 1, 'method': 'workspace.list'})),
      );
      await Future<void>.delayed(Duration.zero);

      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      final wsA = (result['workspaces'] as List).single as Map;
      expect(wsA['groupId'], 'g1');
      final groups = result['groups'] as List;
      expect(groups, hasLength(1));
      final g = groups.single as Map;
      expect(g['id'], 'g1');
      expect(g['name'], 'Group One');
      expect(g['order'], 0);
    });

    test('groups is empty when no group index is injected', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceIndex: () async => const [
          PairingWorkspaceInfo(workspaceId: 'wsA', title: 'A'),
        ],
      );
      handler.handle(
        PairingCodec.decode(_json({'id': 1, 'method': 'workspace.list'})),
      );
      await Future<void>.delayed(Duration.zero);

      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['groups'], isEmpty);
      // Default groupId is the empty string, not null.
      expect(((result['workspaces'] as List).single as Map)['groupId'], '');
    });

    test('advertises the machines from the target index', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceIndex: () async => const [
          PairingWorkspaceInfo(workspaceId: 'wsA', title: 'A'),
        ],
        targetIndex: () async => const [
          PairingTargetInfo(id: 'local', label: 'This device', kind: 'local'),
          PairingTargetInfo(
            id: 'wsl:Ubuntu',
            label: 'WSL · Ubuntu',
            kind: 'wsl',
          ),
        ],
      );
      handler.handle(
        PairingCodec.decode(_json({'id': 1, 'method': 'workspace.list'})),
      );
      await Future<void>.delayed(Duration.zero);

      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      final targets = result['targets'] as List;
      expect(targets, hasLength(2));
      expect((targets.last as Map)['id'], 'wsl:Ubuntu');
      expect((targets.last as Map)['label'], 'WSL · Ubuntu');
      expect((targets.last as Map)['kind'], 'wsl');
    });

    test('targets is empty when no target index is injected', () async {
      // This is the compatibility contract in one assertion: a host without
      // machine selection advertises none, which is exactly how the phone knows
      // to hide its picker and send no targetId.
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceIndex: () async => const [
          PairingWorkspaceInfo(workspaceId: 'wsA', title: 'A'),
        ],
      );
      handler.handle(
        PairingCodec.decode(_json({'id': 1, 'method': 'workspace.list'})),
      );
      await Future<void>.delayed(Duration.zero);

      expect((decodeLast() as JsonFrame).data['result'], isA<Map>());
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['targets'], isEmpty);
    });

    test('a failing target index fails the call once, cleanly', () async {
      // Enumerating machines shells out to the host, so it can fail. The await
      // must sit inside the existing try or this surfaces as an unhandled async
      // error instead of an error frame.
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceIndex: () async => const [
          PairingWorkspaceInfo(workspaceId: 'wsA', title: 'A'),
        ],
        targetIndex: () async => throw StateError('wsl.exe went missing'),
      );
      handler.handle(
        PairingCodec.decode(_json({'id': 1, 'method': 'workspace.list'})),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('workspace.list failed'),
      );
      expect(sent, hasLength(1));
    });
  });

  group('fs.browse', () {
    test('unsupported when no browser is injected', () async {
      handler.handle(
        PairingCodec.decode(_json({'id': 1, 'method': 'fs.browse'})),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('unsupported'),
      );
    });

    test('passes the path through and returns the listing', () async {
      String? seen = 'unset';
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        dirBrowser: (path, {targetId}) async {
          seen = path;
          return const PairingDirListing(
            path: '/home/me',
            parent: '/home',
            dirs: ['a', 'b'],
          );
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 2,
            'method': 'fs.browse',
            'params': {'path': '/home/me'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(seen, '/home/me');
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['path'], '/home/me');
      expect(result['parent'], '/home');
      expect(result['dirs'], ['a', 'b']);
    });

    test('returns the machine drive roots, empty when it has none', () async {
      // Always present, so a phone can read "no drives" as "this machine has
      // none" rather than having to tell an empty list from an older host.
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        dirBrowser: (path, {targetId}) async => const PairingDirListing(
          path: r'C:\Users\me',
          parent: r'C:\Users',
          dirs: [],
          roots: [r'C:\', r'D:\'],
        ),
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 3,
            'method': 'fs.browse',
            'params': {'path': r'C:\Users\me'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['roots'], [r'C:\', r'D:\']);
    });

    test('an empty root list still rides in the reply', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        dirBrowser: (path, {targetId}) async => const PairingDirListing(
          path: '/home/me',
          parent: '/home',
          dirs: [],
        ),
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 4,
            'method': 'fs.browse',
            'params': {'path': '/home/me'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['roots'], isEmpty);
    });

    test('null path reaches the browser (default root)', () async {
      Object? seen = 'unset';
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        dirBrowser: (path, {targetId}) async {
          seen = path;
          return const PairingDirListing(path: '/root', parent: null, dirs: []);
        },
      );
      handler.handle(
        PairingCodec.decode(_json({'id': 3, 'method': 'fs.browse'})),
      );
      await Future<void>.delayed(Duration.zero);

      expect(seen, isNull);
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['parent'], isNull);
    });

    test('forwards the requested machine', () async {
      Object? seenTarget = 'unset';
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        dirBrowser: (path, {targetId}) async {
          seenTarget = targetId;
          return const PairingDirListing(
            path: '/home/me',
            parent: '/home',
            dirs: [],
          );
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 4,
            'method': 'fs.browse',
            'params': {'path': '/home/me', 'targetId': 'wsl:Ubuntu'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(seenTarget, 'wsl:Ubuntu');
    });

    test('an absent machine is null, not empty', () async {
      // The compatibility contract: a phone that predates machine selection
      // sends no targetId, and the host must read that as "default plane".
      Object? seenTarget = 'unset';
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        dirBrowser: (path, {targetId}) async {
          seenTarget = targetId;
          return const PairingDirListing(path: '/x', parent: null, dirs: []);
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 5,
            'method': 'fs.browse',
            'params': {'path': '/x'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(seenTarget, isNull);
    });

    test('a non-string machine is treated as absent', () async {
      Object? seenTarget = 'unset';
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        dirBrowser: (path, {targetId}) async {
          seenTarget = targetId;
          return const PairingDirListing(path: '/x', parent: null, dirs: []);
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 6,
            'method': 'fs.browse',
            'params': {'targetId': 42},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(seenTarget, isNull);
    });
  });

  group('workspace.create', () {
    test('unsupported when no creator is injected', () async {
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'workspace.create',
            'params': {'folderPath': '/x'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('unsupported'),
      );
    });

    test('requires a non-empty folderPath', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceCreator:
            ({required folderPath, title, groupId, targetId}) async => 'w',
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'workspace.create',
            'params': {'folderPath': ''},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('requires folderPath'),
      );
    });

    test(
      'forwards folderPath/title/groupId/targetId and returns the id',
      () async {
        String? gotFolder, gotTitle, gotGroup;
        Object? gotTarget = 'unset';
        handler = PairingRpcHandler(
          catalog: catalog,
          send: sent.add,
          uploadOpener: noopUploadOpener,
          workspaceCreator:
              ({required folderPath, title, groupId, targetId}) async {
                gotFolder = folderPath;
                gotTitle = title;
                gotGroup = groupId;
                gotTarget = targetId;
                return 'ws-new';
              },
        );
        handler.handle(
          PairingCodec.decode(
            _json({
              'id': 2,
              'method': 'workspace.create',
              'params': {
                'folderPath': '/repo/app',
                'title': 'App',
                'groupId': 'g1',
                'targetId': 'wsl:Ubuntu',
              },
            }),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(gotFolder, '/repo/app');
        expect(gotTitle, 'App');
        expect(gotGroup, 'g1');
        expect(gotTarget, 'wsl:Ubuntu');
        final result = (decodeLast() as JsonFrame).data['result'] as Map;
        expect(result['workspaceId'], 'ws-new');
      },
    );

    test('an absent machine reaches the creator as null', () async {
      Object? gotTarget = 'unset';
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceCreator:
            ({required folderPath, title, groupId, targetId}) async {
              gotTarget = targetId;
              return 'ws-new';
            },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 3,
            'method': 'workspace.create',
            'params': {'folderPath': '/repo/app'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(gotTarget, isNull);
    });
  });

  group('group.create', () {
    test('unsupported when no creator is injected', () async {
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'group.create',
            'params': {'name': 'X'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('unsupported'),
      );
    });

    test('requires a non-blank name', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        groupCreator: (name) async => 'g',
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'group.create',
            'params': {'name': '   '},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('requires name'),
      );
    });

    test('trims the name, forwards it, and returns the id', () async {
      String? got;
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        groupCreator: (name) async {
          got = name;
          return 'g-new';
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 2,
            'method': 'group.create',
            'params': {'name': '  Frontend  '},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(got, 'Frontend');
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['groupId'], 'g-new');
    });
  });

  group('workspace.delete', () {
    test('unsupported when no deleter is injected', () async {
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'workspace.delete',
            'params': {'workspaceId': 'wsA'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('unsupported'),
      );
    });

    test('requires a non-empty workspaceId', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceDeleter: (_) async {},
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'workspace.delete',
            'params': {'workspaceId': ''},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('requires workspaceId'),
      );
    });

    test('forwards the workspaceId and replies ok', () async {
      String? got;
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceDeleter: (workspaceId) async {
          got = workspaceId;
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 2,
            'method': 'workspace.delete',
            'params': {'workspaceId': 'wsA'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(got, 'wsA');
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['ok'], isTrue);
    });

    test('a throwing deleter surfaces as an error reply', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        workspaceDeleter: (_) async {
          throw Exception('disk on fire');
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 3,
            'method': 'workspace.delete',
            'params': {'workspaceId': 'wsA'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('workspace.delete failed'),
      );
    });
  });

  group('terminal.close', () {
    test('unsupported when no closer is injected', () async {
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'terminal.close',
            'params': {'paneId': 'p1'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('unsupported'),
      );
    });

    test('requires a non-empty paneId', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        paneCloser: (_) async {},
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 1,
            'method': 'terminal.close',
            'params': {'paneId': ''},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('requires paneId'),
      );
    });

    test('forwards the paneId and replies ok', () async {
      String? got;
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        paneCloser: (paneId) async {
          got = paneId;
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 2,
            'method': 'terminal.close',
            'params': {'paneId': 'p1'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(got, 'p1');
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['ok'], isTrue);
    });

    test('a throwing closer surfaces as an error reply', () async {
      handler = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        paneCloser: (_) async {
          throw Exception('pane stuck');
        },
      );
      handler.handle(
        PairingCodec.decode(
          _json({
            'id': 3,
            'method': 'terminal.close',
            'params': {'paneId': 'p1'},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('terminal.close failed'),
      );
    });
  });

  group('settings.paneDefaults', () {
    PairingRpcHandler handlerWith({
      PairingPaneDefaultsReader? read,
      PairingPaneDefaultsApplier? apply,
    }) {
      final h = PairingRpcHandler(
        catalog: catalog,
        send: sent.add,
        uploadOpener: noopUploadOpener,
        paneDefaults: read,
        applyPaneDefaults: apply,
      );
      addTearDown(h.dispose);
      return h;
    }

    test('get answers the host defaults, mode as a wire string', () {
      final h = handlerWith(
        read: () => {'mode': 'chat', 'chatAgentCommand': 'bash -lc pi'},
      );
      h.handle(
        PairingCodec.decode(
          _json({'id': 1, 'method': 'settings.paneDefaults.get'}),
        ),
      );
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['mode'], 'chat');
      expect(result['chatAgentCommand'], 'bash -lc pi');
    });

    test('set applies the patch and answers what the host kept', () async {
      PaneMode? appliedMode;
      String? appliedCommand;
      final h = handlerWith(
        apply: ({required mode, required chatAgentCommand}) async {
          appliedMode = mode;
          appliedCommand = chatAgentCommand;
          // The host normalises an empty command to its default.
          return {'mode': mode.wire, 'chatAgentCommand': 'claude'};
        },
      );
      h.handle(
        PairingCodec.decode(
          _json({
            'id': 2,
            'method': 'settings.paneDefaults.set',
            'params': {'mode': 'chat', 'chatAgentCommand': ''},
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(appliedMode, PaneMode.chat);
      expect(appliedCommand, '');
      final result = (decodeLast() as JsonFrame).data['result'] as Map;
      expect(result['chatAgentCommand'], 'claude');
    });

    test(
      'an unknown mode falls back to terminal instead of throwing',
      () async {
        PaneMode? appliedMode;
        final h = handlerWith(
          apply: ({required mode, required chatAgentCommand}) async {
            appliedMode = mode;
            return {
              'mode': mode.wire,
              'chatAgentCommand': chatAgentCommand ?? '',
            };
          },
        );
        h.handle(
          PairingCodec.decode(
            _json({
              'id': 3,
              'method': 'settings.paneDefaults.set',
              'params': {'mode': 'nonsense'},
            }),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(appliedMode, PaneMode.terminal);
      },
    );

    test('without providers both methods answer unknown method', () {
      final h = handlerWith();
      h.handle(
        PairingCodec.decode(
          _json({'id': 4, 'method': 'settings.paneDefaults.get'}),
        ),
      );
      expect(
        (decodeLast() as JsonFrame).data['error'],
        contains('unknown method'),
      );
    });
  });
}
