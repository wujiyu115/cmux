import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/chat/pi_branch_rpc.dart';
import 'package:teampilot/services/chat/pi_rpc_chat.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_sessions.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/pairing/pairing_workbench.dart';
import 'package:teampilot/services/pairing/session_catalog.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_shell_connector.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';
import 'package:teampilot/services/workbench/workbench_shell_launcher.dart';

class _Connector extends Mock implements WorkspaceShellConnector {}

class _Launcher extends Mock implements WorkbenchShellLauncher {}

class _Agent extends Mock implements RpcChat {}

class _Child extends Mock implements Process {}

class _Input extends Mock implements IOSink {}

/// One `pi --mode rpc` child of the subscribed pane: it only has to report a
/// session id and a ready handshake.
class _PiChat {
  _PiChat._(this.chat, this._events, this._calls);

  final PiRpcChat chat;
  final StreamController<List<int>> _events;
  final List<Map<String, dynamic>> _calls;

  static Future<_PiChat> open({
    required RuntimeTarget target,
    required String directory,
  }) async {
    final events = StreamController<List<int>>(sync: true);
    final calls = <Map<String, dynamic>>[];
    final input = _Input();
    final child = _Child();
    when(() => child.stdout).thenAnswer((_) => events.stream);
    when(() => child.stderr).thenAnswer((_) => const Stream.empty());
    when(() => child.stdin).thenReturn(input);
    when(() => child.exitCode).thenAnswer((_) async => 0);
    when(() => input.done).thenAnswer((_) async {});
    when(() => input.close()).thenAnswer((_) async {});
    when(() => input.add(any())).thenAnswer((call) {
      calls.add(
        jsonDecode(utf8.decode(call.positionalArguments.first as List<int>))
            as Map<String, dynamic>,
      );
    });
    final chat = PiRpcChat(
      target: target,
      directory: directory,
      spawn: (_, _) async => child,
    );
    await chat.start();
    return _PiChat._(chat, events, calls);
  }

  void reply(String command, Map<String, Object?> data) => _events.add(
    utf8.encode(
      '${jsonEncode({'type': 'response', 'id': _calls.lastWhere((r) => r['type'] == command)['id'], 'command': command, 'success': true, 'data': data})}\n',
    ),
  );

  Future<void> dispose() async {
    chat.dispose();
    if (!_events.isClosed) await _events.close();
  }
}

/// Stand-in for one `pi --mode rpc --session <id>` branch child.
class _FakeBranch implements PiBranchSession {
  _FakeBranch({
    required Map<String, Object?> state,
    this.newSessionId,
    this.newFile,
    this.forkList = const [],
  }) : state = Map<String, Object?>.from(state);

  final Map<String, Object?> state;
  final String? newSessionId;
  final String? newFile;
  final List<Map<String, Object?>> forkList;
  bool forkListSuccess = true;
  bool cloneSuccess = true;
  bool forkSuccess = true;
  final List<String> calls = [];
  bool closed = false;

  @override
  Future<PiRpcResponse> getState() async {
    calls.add('get_state');
    return {'success': true, 'data': Map<String, Object?>.from(state)};
  }

  @override
  Future<PiRpcResponse> cloneBranch() async {
    calls.add('clone');
    if (!cloneSuccess) return {'success': false, 'error': 'boom'};
    _branch();
    return {
      'success': true,
      'data': {'cancelled': false},
    };
  }

  @override
  Future<PiRpcResponse> getForkMessages() async {
    calls.add('get_fork_messages');
    if (!forkListSuccess) return {'success': false, 'error': 'boom'};
    return {
      'success': true,
      'data': {'messages': forkList},
    };
  }

  @override
  Future<PiRpcResponse> forkFrom(String entryId) async {
    calls.add('fork:$entryId');
    if (!forkSuccess) return {'success': false, 'error': 'boom'};
    _branch();
    return {
      'success': true,
      'data': {'cancelled': false},
    };
  }

  void _branch() {
    if (newSessionId == null) return;
    state['sessionId'] = newSessionId;
    if (newFile != null) state['sessionFile'] = newFile;
  }

  @override
  Future<void> setSessionName(String name) async {
    calls.add('set_session_name:$name');
  }

  @override
  Future<void> close({bool force = false}) async {
    closed = true;
  }
}

void main() {
  late Directory temp;
  late WorkspaceTerminalRegistry registry;
  late _Launcher launcher;
  late AgentCliSessionService sessions;
  final target = RuntimeTarget.local();
  const spec = _spec;

  setUpAll(() {
    registerFallbackValue(_spec);
    registerFallbackValue(() => true);
  });

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tp-fork');
    registry = WorkspaceTerminalRegistry();
    launcher = _Launcher();
    sessions = AgentCliSessionService(
      resolveContext: (_) async => RuntimeContext(
        target: target,
        filesystem: LocalFilesystem(),
        home: temp.path,
        cwd: temp.path,
        appDataRoot: temp.path,
        paths: AppPaths(temp.path),
      ),
    );
  });

  tearDown(() async {
    registry.disposeAll();
    await temp.delete(recursive: true);
  });

  WorkspaceTerminalEntry pane(
    String workspace, {
    WorkspaceTerminalRegistry? into,
    bool pi = true,
  }) => (into ?? registry)
      .groupFor(workspace)
      .addEntry(
        cwd: temp.path,
        spec: spec,
        session: TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
        ),
        select: true,
        mode: PaneMode.chat,
        chatAgentCommand: pi
            ? NativeChatCommand.pi.setting
            : NativeChatCommand.codex.setting,
      );

  /// A local Pi pane whose transcript reports [sessionId] and is ready.
  Future<_PiChat> attachPi(
    WorkspaceTerminalEntry entry, {
    String sessionId = 'source-1',
  }) async {
    final harness = await _PiChat.open(target: target, directory: temp.path);
    addTearDown(harness.dispose);
    harness.reply('get_state', {
      'sessionId': sessionId,
      'messageCount': 0,
      'model': {'provider': 'test', 'id': 'local'},
    });
    await Future<void>.delayed(Duration.zero);
    expect(harness.chat.transcript.value.sessionId, sessionId);
    expect(harness.chat.transcript.value.controls?.ready, isTrue);
    registry.chatTranscripts.register(
      entry.id,
      ChatTranscriptSession(
        paneId: entry.id,
        resolveContext: sessions.resolveContextFor,
        target: () => target,
        directory: () => temp.path,
        startedAt: DateTime.now(),
        rpc: harness.chat,
      ),
    );
    return harness;
  }

  test(
    'side question only opens the subscribed profile and sends to the new pane once',
    () async {
      final entry = pane('one');
      final main = await attachPi(entry);
      main._events.add(utf8.encode('{"type":"agent_start"}\n'));
      final pb = PairingWorkbench(
        registry: registry,
        launcher: launcher,
        connector: _connectorFor(target),
        sessions: sessions,
      );
      final params = <String, Object?>{
        'sessionId': 'source-1',
        'ticket': main.chat.transcript.value.controls!.sideTicket!,
        'question': 'just a question',
        'cwd': '/ignored',
        'launch': 'ignored',
        'environment': {'ignore': 'me'},
      };
      await expectLater(
        pb.call(entry.id, 'sideQuestion', params, () => false),
        throwsStateError,
      );
      await expectLater(
        pb.call(entry.id, 'sideQuestion', {
          ...params,
          'sessionId': 'wrong',
        }, () => true),
        throwsStateError,
      );
      await expectLater(
        pb.call(entry.id, 'sideQuestion', {
          ...params,
          'ticket': 'wrong',
        }, () => true),
        throwsStateError,
      );
      final child = pane('one');
      final side = await attachPi(child, sessionId: 'side-1');
      when(
        () => launcher.openAndSelect(
          workspaceId: 'one',
          tabScopeId: 'one',
          cwd: temp.path,
          spec: spec,
          followWorkspace: false,
          launch: 'pi',
          mounted: any(named: 'mounted'),
        ),
      ).thenAnswer((_) async => child);
      final operation = pb.call(entry.id, 'sideQuestion', params, () => true);
      await Future<void>.delayed(Duration.zero);
      expect(main._calls.where((c) => c['type'] == 'prompt'), isEmpty);
      expect(
        side._calls.where((c) => c['type'] == 'prompt').single['message'],
        'just a question',
      );
      side.reply('prompt', {});
      expect(
        (await operation)['catalogId'],
        PairedSessionRef.paneCatalogId(child.id),
      );
      await expectLater(
        pb.call(entry.id, 'sideQuestion', params, () => true),
        throwsStateError,
      );
      expect(side._calls.where((c) => c['type'] == 'prompt'), hasLength(1));
    },
  );

  /// Writes the session file a branch must prove on disk before it is returned.
  Future<String> sessionFile(String id) async {
    final file = File('${temp.path}/$id.jsonl');
    await file.writeAsString('{"type":"session","id":"$id"}\n');
    return file.path;
  }

  test(
    'forkMessages lists the local Pi candidates of the subscribed pane only',
    () async {
      final entry = pane('one');
      final harness = await attachPi(entry);
      await sessionFile('forked-1');
      final source = _FakeBranch(
        state: {'sessionId': 'source-1', 'messageCount': 3},
        forkList: [
          {'entryId': 'entry-1', 'text': 'hello'},
          {'entryId': 'entry-2', 'text': 'x' * 900},
          // Never offered: an id the fork would refuse anyway.
          {'entryId': 'bad id', 'text': 'nope'},
        ],
      );
      final opened = <String>[];
      final pb = PairingWorkbench(
        registry: registry,
        connector: _connectorFor(target),
        launcher: launcher,
        sessions: sessions,
        openPiBranch: (id) async {
          opened.add(id);
          return source;
        },
      );
      Future<Map<String, Object?>> call(
        String action,
        Map<String, Object?> args, {
        bool Function()? active,
      }) => pb.call(entry.id, action, args, active ?? () => true);

      final result = await call('forkMessages', {
        'sessionId': 'source-1',
        // Values a phone must not be able to steer with.
        'directory': '/etc/ssh',
        'environment': {'PI_TOKEN': 'secret'},
        'target': 'ssh:other',
      });
      final messages = (result['messages'] as List).cast<Map>();
      expect(messages, hasLength(2));
      expect(messages.first.keys.toSet(), {'entryId', 'text'});
      expect(messages.first['entryId'], 'entry-1');
      expect(messages.first['text'], 'hello');
      expect((messages.last['text'] as String).length, lessThanOrEqualTo(600));
      expect(opened, ['source-1']);
      expect(source.calls, contains('get_fork_messages'));

      // Another session id, a stopped pane and a terminal view all fail closed.
      await expectLater(
        call('forkMessages', {'sessionId': 'other-9'}),
        throwsFormatException,
      );
      await expectLater(
        call('forkMessages', {'sessionId': 7}),
        throwsFormatException,
      );
      await expectLater(
        call('forkMessages', {'sessionId': 'source-1'}, active: () => false),
        throwsStateError,
      );
      await call('view', {'mode': 'terminal'});
      await expectLater(
        call('forkMessages', {'sessionId': 'source-1'}),
        throwsFormatException,
      );
      await call('view', {'mode': 'chat'});

      // A session that cannot list its messages is an error, not an empty list.
      source.forkListSuccess = false;
      await expectLater(
        call('forkMessages', {'sessionId': 'source-1'}),
        throwsStateError,
      );
      source.forkListSuccess = true;
      expect(harness.chat.transcript.value.sessionId, 'source-1');

      // A non-Pi pane never reaches a Pi child.
      final codex = pane('two', pi: false);
      final agent = _Agent();
      when(() => agent.transcript).thenReturn(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            family: 'codex',
            sessionId: 'codex-1',
            controls: ChatControls(ready: true),
          ),
        ),
      );
      registry.chatTranscripts.register(
        codex.id,
        ChatTranscriptSession(
          paneId: codex.id,
          resolveContext: sessions.resolveContextFor,
          target: () => target,
          directory: () => temp.path,
          startedAt: DateTime.now(),
          rpc: agent,
        ),
      );
      await expectLater(
        pb.call(codex.id, 'forkMessages', {'sessionId': 'codex-1'}, () => true),
        throwsFormatException,
      );
    },
  );

  test(
    'fork sends the chosen entryId and hands the phone the new pane to open',
    () async {
      final entry = pane('one');
      await attachPi(entry);
      final forkedFile = await sessionFile('forked-1');
      final source = _FakeBranch(
        state: {'sessionId': 'source-1', 'messageCount': 3},
        newSessionId: 'forked-1',
        newFile: forkedFile,
        forkList: [
          {'entryId': 'entry-1', 'text': 'hello'},
        ],
      );
      final opened = <String>[];
      final pb = PairingWorkbench(
        registry: registry,
        connector: _connectorFor(target),
        launcher: launcher,
        sessions: sessions,
        openPiBranch: (id) async {
          opened.add(id);
          if (id == 'source-1') return source;
          return _FakeBranch(state: {'sessionId': id, 'messageCount': 2});
        },
      );
      final next = pane('one');
      when(
        () => launcher.openAndSelect(
          workspaceId: 'one',
          tabScopeId: 'one',
          cwd: temp.path,
          spec: spec,
          followWorkspace: false,
          launch: 'pi',
          resume: any(
            named: 'resume',
            that: isA<AgentCliSessionRecord>()
                .having((r) => r.sessionId, 'sessionId', 'forked-1')
                .having((r) => r.family, 'family', AgentCliFamily.pi),
          ),
        ),
      ).thenAnswer((_) async => next);

      final result = await pb.call(entry.id, 'fork', {
        'sessionId': 'source-1',
        'entryId': 'entry-1',
        // Values a phone must not be able to steer with.
        'directory': '/etc/ssh',
        'environment': {'PI_TOKEN': 'secret'},
        'target': 'ssh:other',
      }, () => true);

      expect(result['catalogId'], 'ws:${next.id}');
      expect(source.calls, contains('fork:entry-1'));
      expect(source.calls, isNot(contains('clone')));
      expect(opened, ['source-1', 'forked-1']);
      expect(source.closed, isTrue);

      // A forged or malformed entry id never reaches Pi.
      source.calls.clear();
      await expectLater(
        pb.call(entry.id, 'fork', {
          'sessionId': 'source-1',
          'entryId': 'entry-9',
        }, () => true),
        throwsStateError,
      );
      expect(source.calls, isNot(contains('fork:entry-9')));
      for (final bad in <Object?>['bad id', 42, 'x' * 300]) {
        await expectLater(
          pb.call(entry.id, 'fork', {
            'sessionId': 'source-1',
            'entryId': bad,
          }, () => true),
          throwsFormatException,
        );
      }
      await expectLater(
        pb.call(entry.id, 'fork', {
          'sessionId': 'other-9',
          'entryId': 'entry-1',
        }, () => true),
        throwsFormatException,
      );
      await expectLater(
        pb.call(entry.id, 'fork', {
          'sessionId': 'source-1',
          'entryId': 'entry-1',
        }, () => false),
        throwsStateError,
      );
    },
  );

  test('fork without an entryId keeps cloning the whole Pi session', () async {
    final entry = pane('one');
    await attachPi(entry);
    final clonedFile = await sessionFile('cloned-1');
    final source = _FakeBranch(
      state: {'sessionId': 'source-1', 'messageCount': 3},
      newSessionId: 'cloned-1',
      newFile: clonedFile,
    );
    final opened = <String>[];
    final pb = PairingWorkbench(
      registry: registry,
      connector: _connectorFor(target),
      launcher: launcher,
      sessions: sessions,
      openPiBranch: (id) async {
        opened.add(id);
        if (id == 'source-1') return source;
        return _FakeBranch(state: {'sessionId': id, 'messageCount': 2});
      },
    );
    final next = pane('one');
    when(
      () => launcher.openAndSelect(
        workspaceId: 'one',
        tabScopeId: 'one',
        cwd: temp.path,
        spec: spec,
        followWorkspace: false,
        launch: 'pi',
        resume: any(
          named: 'resume',
          that: isA<AgentCliSessionRecord>().having(
            (r) => r.sessionId,
            'sessionId',
            'cloned-1',
          ),
        ),
      ),
    ).thenAnswer((_) async => next);

    final result = await pb.call(entry.id, 'fork', {
      'sessionId': 'source-1',
    }, () => true);

    expect(result['catalogId'], 'ws:${next.id}');
    expect(source.calls, contains('clone'));
    expect(source.calls, isNot(contains('get_fork_messages')));
    expect(opened, ['source-1', 'cloned-1']);
  });

  test(
    'a remote target is refused before any Pi child is opened, and a pane that '
    'moved mid-fork is reported as a failure',
    () async {
      final remoteRegistry = WorkspaceTerminalRegistry();
      addTearDown(remoteRegistry.disposeAll);
      final source = _FakeBranch(
        state: {'sessionId': 'source-1', 'messageCount': 3},
        newSessionId: 'forked-1',
        forkList: [
          {'entryId': 'entry-1', 'text': 'hello'},
        ],
      );
      final opened = <String>[];
      final remote = PairingWorkbench(
        registry: remoteRegistry,
        connector: _connectorFor(RuntimeTarget.ssh('p1', label: 'Remote')),
        launcher: launcher,
        sessions: sessions,
        openPiBranch: (id) async {
          opened.add(id);
          return source;
        },
      );
      final remotePane = pane('one', into: remoteRegistry);
      for (final action in ['fork', 'forkMessages']) {
        await expectLater(
          remote.call(remotePane.id, action, {
            'sessionId': 'source-1',
            'entryId': 'entry-1',
          }, () => true),
          throwsFormatException,
        );
      }
      expect(opened, isEmpty);

      // The subscription is dropped while the fork runs: the phone gets an
      // error instead of a pane it never asked to open.
      final entry = pane('one');
      await attachPi(entry);
      final forkedFile = await sessionFile('forked-1');
      final localSource = _FakeBranch(
        state: {'sessionId': 'source-1', 'messageCount': 3},
        newSessionId: 'forked-1',
        newFile: forkedFile,
        forkList: [
          {'entryId': 'entry-1', 'text': 'hello'},
        ],
      );
      var subscribed = true;
      final pb = PairingWorkbench(
        registry: registry,
        connector: _connectorFor(target),
        launcher: launcher,
        sessions: sessions,
        openPiBranch: (id) async {
          subscribed = false;
          return localSource;
        },
      );
      await expectLater(
        pb.call(entry.id, 'fork', {
          'sessionId': 'source-1',
          'entryId': 'entry-1',
        }, () => subscribed),
        throwsStateError,
      );
      verifyNever(
        () => launcher.openAndSelect(
          workspaceId: any(named: 'workspaceId'),
          tabScopeId: any(named: 'tabScopeId'),
          cwd: any(named: 'cwd'),
          spec: any(named: 'spec'),
          followWorkspace: any(named: 'followWorkspace'),
          launch: any(named: 'launch'),
          resume: any(named: 'resume'),
        ),
      );
    },
  );
}

const WorkspaceTerminalLocalSpec _spec = WorkspaceTerminalLocalSpec('shell');

_Connector _connectorFor(RuntimeTarget target) {
  final connector = _Connector();
  when(() => connector.runtimeTargetFor(_spec)).thenReturn(target);
  return connector;
}
