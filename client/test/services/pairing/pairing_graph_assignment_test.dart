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
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/pairing/pairing_graph_assignment.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';

class _Agent extends Mock implements RpcChat {}

const _ready = ChatTranscriptSnapshot(controls: ChatControls(ready: true));

final _spec = const WorkspaceTerminalLocalSpec('shell');

_Agent _agent([ValueNotifier<ChatTranscriptSnapshot>? state]) {
  final notifier = state ?? ValueNotifier(_ready);
  final agent = _Agent();
  when(() => agent.transcript).thenReturn(notifier);
  when(() => agent.directory).thenReturn('/work/private');
  when(
    () => agent.dispatchConfirmed(
      any(),
      any(),
      requestId: any(named: 'requestId'),
    ),
  ).thenReturn(true);
  return agent;
}

void main() {
  late WorkspaceTerminalRegistry registry;
  late AgentCliSessionService sessions;
  late Directory temp;
  final target = RuntimeTarget.local();

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tp-graph-assignment');
    registry = WorkspaceTerminalRegistry();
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
    pairingGraphAssignmentNow = DateTime.now;
  });

  tearDown(() async {
    clearPairingGraphAssignmentCache();
    pairingGraphAssignmentNow = DateTime.now;
    registry.disposeAll();
    await temp.delete(recursive: true);
  });

  WorkspaceTerminalEntry pane(String workspace) => registry
      .groupFor(workspace)
      .addEntry(
        cwd: temp.path,
        spec: _spec,
        session: TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
        ),
        select: true,
        mode: PaneMode.chat,
        chatAgentCommand: NativeChatCommand.codex.setting,
      );

  void attach(WorkspaceTerminalEntry entry, RpcChat agent) {
    registry.chatTranscripts.register(
      entry.id,
      ChatTranscriptSession(
        paneId: entry.id,
        resolveContext: sessions.resolveContextFor,
        target: () => target,
        directory: () => temp.path,
        startedAt: DateTime.now(),
        rpc: agent,
      ),
    );
  }

  Map<String, Object?> call(
    String workspace,
    Object owner,
    Map<String, Object?> params, {
    bool Function()? active,
  }) => pairingGraphAssignment(
    registry.groupFor(workspace),
    registry.chatTranscripts,
    params,
    active ?? () => true,
    owner: owner,
  );

  test('preview freezes selection and returns only bounded sanitized labels', () {
    final p1 = pane('a');
    final p2 = pane('a');
    attach(p1, _agent());
    attach(p2, _agent());
    final g = registry.chatTranscripts.tasks.graphFor('a');
    final t1 = g.add(
      title: 'clean',
      prompt: 'PRIVATE PROMPT /home/user/secret',
    )!;
    final t2 = g.add(title: 'Second', prompt: 'PRIVATE TWO')!;
    g.task(t1)!.title = 'Fix\n\u0000bug ${'x' * 200}';
    registry.groupFor('a').renamePane(p2.id, 'tab\u0007${'y' * 200}');
    final revision = g.revision;
    final owner = Object();
    final reply = call('a', owner, {
      'op': 'preview',
      'panes': [p2.id, p1.id],
    });
    expect(reply['ok'], isTrue);
    expect(reply.keys.toSet(), {'ok', 'ticket', 'entries'});
    expect(
      reply['ticket'],
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          caseSensitive: false,
        ),
      ),
    );
    final entries = (reply['entries'] as List).cast<Map<String, Object?>>();
    expect(entries.map((e) => e['task']).toList(), [t1, t2]);
    expect(entries.map((e) => e['pane']).toList(), [p2.id, p1.id]);
    final controls = RegExp(r'[\x00-\x1f\x7f-\x9f]');
    for (final entry in entries) {
      expect(entry.keys.toSet(), {'task', 'pane', 'title', 'label'});
      final title = entry['title']! as String;
      final label = entry['label']! as String;
      expect(controls.hasMatch(title), isFalse);
      expect(controls.hasMatch(label), isFalse);
      expect(title.runes.length, lessThanOrEqualTo(120));
      expect(label.runes.length, lessThanOrEqualTo(80));
    }
    final encoded = jsonEncode(reply);
    expect(encoded, isNot(contains('PRIVATE')));
    expect(encoded, isNot(contains('/home/user')));
    expect(entries.first['title'], startsWith('Fix bug'));
    expect(entries.first['label'], startsWith('tab'));
    expect(g.revision, revision);
    expect(g.tasks.every((task) => task.workerId == null), isTrue);
    expect(g.stopped, isTrue);
  });

  test('preview rejects invalid, duplicate, foreign or unavailable panes', () {
    final p1 = pane('a');
    final p2 = pane('a');
    final foreign = pane('b');
    attach(p1, _agent());
    final p2State = ValueNotifier(_ready);
    attach(p2, _agent(p2State));
    attach(foreign, _agent());
    final g = registry.chatTranscripts.tasks.graphFor('a');
    g.add(title: 'Task', prompt: 'do');
    final owner = Object();
    Map<String, Object?> preview(Object? panes) =>
        call('a', owner, {'op': 'preview', 'panes': panes});
    final bad = <Object?>[
      null,
      'p1',
      <String>[],
      [for (var i = 0; i < 51; i++) 'p$i'],
      [p1.id, p1.id],
      [p1.id, 7],
      [p1.id, ''],
      [p1.id, 'unknown'],
      [p1.id, foreign.id],
      ['x' * 201],
    ];
    for (final value in bad) {
      expect(preview(value)['ok'], isFalse, reason: '$value');
    }
    p2State.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true),
    );
    expect(preview([p1.id, p2.id])['ok'], isFalse);
    p2State.value = const ChatTranscriptSnapshot(
      controls: ChatControls(ready: true, dialog: {'kind': 'permission'}),
    );
    expect(preview([p1.id, p2.id])['ok'], isFalse);
    p2State.value = const ChatTranscriptSnapshot(
      controls: ChatControls(ready: false),
    );
    expect(preview([p1.id, p2.id])['ok'], isFalse);
    p2State.value = _ready;
    expect(preview([p1.id, p2.id])['ok'], isTrue);

    final noGraph = pane('nograph');
    attach(noGraph, _agent());
    expect(
      call('nograph', Object(), {
        'op': 'preview',
        'panes': [noGraph.id],
      })['ok'],
      isFalse,
    );
    final empty = pane('empty');
    attach(empty, _agent());
    registry.chatTranscripts.tasks.graphFor('empty');
    expect(
      call('empty', Object(), {
        'op': 'preview',
        'panes': [empty.id],
      })['ok'],
      isFalse,
    );
  });

  test('preview requires a paused, idle, non-mutating graph', () async {
    final p = pane('a');
    attach(p, _agent());
    final g = registry.chatTranscripts.tasks.graphFor('a');
    final t = g.add(title: 'Task', prompt: 'do')!;
    final owner = Object();
    Map<String, Object?> preview() => call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    expect(preview()['ok'], isTrue);
    g.task(t)!.creatingWorkspace = true;
    expect(preview()['ok'], isFalse);
    g.task(t)!.creatingWorkspace = false;
    expect(preview()['ok'], isTrue);
    await g.start();
    expect(g.stopped, isFalse);
    expect(g.running, isFalse);
    expect(preview()['ok'], isFalse);
    g.pause();
    expect(preview()['ok'], isTrue);
  });

  test(
    'running graph refuses preview and invalidates an existing ticket',
    () async {
      final p = pane('run');
      attach(p, _agent());
      final g = registry.chatTranscripts.tasks.graphFor('run');
      final free = g.add(title: 'Free', prompt: 'later')!;
      final bound = g.add(title: 'Run', prompt: 'now', workerId: p.id)!;
      final owner = Object();
      final preview = call('run', owner, {
        'op': 'preview',
        'panes': [p.id],
      });
      expect(preview['ok'], isTrue);
      final entries = (preview['entries'] as List).cast<Map<String, Object?>>();
      expect(entries.map((e) => e['task']).toList(), [free]);
      await g.start();
      expect(g.running, isTrue);
      expect(
        call('run', owner, {
          'op': 'preview',
          'panes': [p.id],
        })['ok'],
        isFalse,
      );
      expect(
        call('run', owner, {'op': 'apply', 'ticket': preview['ticket']})['ok'],
        isFalse,
      );
      expect(g.task(free)!.workerId, isNull);
      expect(g.task(bound)!.workerId, p.id);
    },
  );

  test(
    'apply consumes the frozen plan once without approving or dispatching',
    () {
      final p1 = pane('a');
      final p2 = pane('a');
      final a1 = _agent();
      final a2 = _agent();
      attach(p1, a1);
      attach(p2, a2);
      final g = registry.chatTranscripts.tasks.graphFor('a');
      final first = g.add(
        title: 'First',
        prompt: 'PRIVATE',
        requireApproval: true,
      )!;
      final second = g.add(
        title: 'Second',
        prompt: 'PRIVATE',
        dependsOn: [first],
      )!;
      final owner = Object();
      final preview = call('a', owner, {
        'op': 'preview',
        'panes': [p1.id, p2.id],
      });
      expect(preview['ok'], isTrue);
      expect(g.tasks.every((task) => task.workerId == null), isTrue);
      expect(g.task(first)!.approved, isFalse);
      expect(g.task(first)!.awaitingApproval, isTrue);

      final ticket = preview['ticket'];
      expect(call('a', owner, {'op': 'apply', 'ticket': ticket}), {'ok': true});
      expect(call('a', owner, {'op': 'apply', 'ticket': ticket}), {
        'ok': false,
      });
      expect(g.task(first)!.workerId, p1.id);
      expect(g.task(second)!.workerId, p2.id);
      expect(g.stopped, isTrue);
      expect(g.running, isFalse);
      expect(g.task(first)!.approved, isFalse);
      expect(g.task(first)!.awaitingApproval, isTrue);
      expect(g.tasks.every((task) => task.attempts.isEmpty), isTrue);
      for (final agent in [a1, a2]) {
        verifyNever(
          () =>
              agent.dispatch(any(), any(), requestId: any(named: 'requestId')),
        );
        verifyNever(
          () => agent.dispatchConfirmed(
            any(),
            any(),
            requestId: any(named: 'requestId'),
          ),
        );
      }
    },
  );

  test('assignment never crosses workspace or group boundaries', () {
    final pA = pane('a');
    final pB = pane('b');
    attach(pA, _agent());
    attach(pB, _agent());
    final gA = registry.chatTranscripts.tasks.graphFor('a');
    final gB = registry.chatTranscripts.tasks.graphFor('b');
    final tA = gA.add(title: 'A task', prompt: 'do')!;
    final tB = gB.add(title: 'B task', prompt: 'do')!;
    final owner = Object();
    final previewA = call('a', owner, {
      'op': 'preview',
      'panes': [pA.id],
    });
    expect(previewA['ok'], isTrue);
    expect(
      ((previewA['entries'] as List).single as Map<String, Object?>)['task'],
      tA,
    );
    expect(
      call('b', owner, {'op': 'apply', 'ticket': previewA['ticket']})['ok'],
      isFalse,
    );
    expect(gB.task(tB)!.workerId, isNull);
    expect(
      call('a', Object(), {
        'op': 'preview',
        'panes': [pB.id],
      })['ok'],
      isFalse,
    );
    expect(call('a', owner, {'op': 'apply', 'ticket': previewA['ticket']}), {
      'ok': true,
    });
    expect(gA.task(tA)!.workerId, pA.id);
    expect(gB.task(tB)!.workerId, isNull);
    expect(gB.running, isFalse);
    final previewB = call('b', Object(), {
      'op': 'preview',
      'panes': [pB.id],
    });
    expect(previewB['ok'], isTrue);
    expect(
      ((previewB['entries'] as List).single as Map<String, Object?>)['task'],
      tB,
    );
  });

  test(
    'apply rejects other owners, tampered tickets and disconnected calls',
    () {
      final p = pane('a');
      attach(p, _agent());
      final g = registry.chatTranscripts.tasks.graphFor('a');
      final t = g.add(title: 'Task', prompt: 'do')!;
      final owner = Object();
      var connected = true;
      Map<String, Object?> callA(Map<String, Object?> params) =>
          call('a', owner, params, active: () => connected);
      final preview = callA({
        'op': 'preview',
        'panes': [p.id],
      });
      expect(preview['ok'], isTrue);
      final ticket = preview['ticket'] as String;
      expect(
        call('a', Object(), {'op': 'apply', 'ticket': ticket})['ok'],
        isFalse,
      );
      expect(g.task(t)!.workerId, isNull);
      for (final params in <Map<String, Object?>>[
        {'op': 'apply'},
        {'op': 'apply', 'ticket': ''},
        {'op': 'apply', 'ticket': 7},
        {'op': 'apply', 'ticket': 'wrong'},
        {'op': 'apply', 'ticket': '${ticket}x'},
        {'op': 'shell', 'ticket': ticket},
        {'ticket': ticket},
      ]) {
        expect(callA(params)['ok'], isFalse, reason: '$params');
      }
      connected = false;
      expect(callA({'op': 'apply', 'ticket': ticket})['ok'], isFalse);
      expect(
        callA({
          'op': 'preview',
          'panes': [p.id],
        })['ok'],
        isFalse,
      );
      connected = true;
      expect(callA({'op': 'apply', 'ticket': ticket})['ok'], isFalse);
      expect(callA({'op': 'preview'})['ok'], isFalse);
      expect(callA({'op': 'preview', 'panes': <String>[]})['ok'], isFalse);
      expect(g.task(t)!.workerId, isNull);
    },
  );

  test('tickets expire and task or pane changes invalidate them', () {
    final p = pane('a');
    final state = ValueNotifier(_ready);
    attach(p, _agent(state));
    final g = registry.chatTranscripts.tasks.graphFor('a');
    final t = g.add(title: 'Task', prompt: 'do')!;
    final owner = Object();
    var now = DateTime.utc(2026, 1, 1);
    pairingGraphAssignmentNow = () => now;
    final first = call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    expect(first['ok'], isTrue);
    now = now.add(pairingGraphAssignmentTtl + const Duration(seconds: 1));
    expect(
      call('a', owner, {'op': 'apply', 'ticket': first['ticket']})['ok'],
      isFalse,
    );
    expect(g.task(t)!.workerId, isNull);

    final second = call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    expect(second['ok'], isTrue);
    g.add(title: 'New', prompt: 'later');
    expect(
      call('a', owner, {'op': 'apply', 'ticket': second['ticket']})['ok'],
      isFalse,
    );
    expect(g.task(t)!.workerId, isNull);

    final third = call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    expect(third['ok'], isTrue);
    state.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true),
    );
    expect(
      call('a', owner, {'op': 'apply', 'ticket': third['ticket']})['ok'],
      isFalse,
    );
    state.value = _ready;

    final fourth = call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    expect(fourth['ok'], isTrue);
    attach(p, _agent(ValueNotifier(_ready)));
    expect(
      call('a', owner, {'op': 'apply', 'ticket': fourth['ticket']})['ok'],
      isFalse,
    );

    final fifth = call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    expect(fifth['ok'], isTrue);
    registry.chatTranscripts.unregister(p.id);
    expect(
      call('a', owner, {'op': 'apply', 'ticket': fifth['ticket']})['ok'],
      isFalse,
    );
    expect(g.tasks.every((task) => task.workerId == null), isTrue);
  });

  test('one ticket per owner and a new preview supersedes the old one', () {
    final p = pane('a');
    attach(p, _agent());
    final g = registry.chatTranscripts.tasks.graphFor('a');
    g.add(title: 'Task', prompt: 'do');
    final owner = Object();
    final first = call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    final second = call('a', owner, {
      'op': 'preview',
      'panes': [p.id],
    });
    expect(first['ok'], isTrue);
    expect(second['ok'], isTrue);
    expect(first['ticket'], isNot(second['ticket']));
    expect(
      call('a', owner, {'op': 'apply', 'ticket': first['ticket']})['ok'],
      isFalse,
    );
    expect(call('a', owner, {'op': 'apply', 'ticket': second['ticket']}), {
      'ok': true,
    });
  });
}
