import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/codex_rpc_chat.dart';

class _Child extends Mock implements Process {}

class _Input extends Mock implements IOSink {}

Map<String, Object?> collab({
  required String id,
  required String tool,
  String status = 'inProgress',
  String sender = 'thread',
  List<String> receivers = const [],
  Map<String, Object?> states = const {},
  String? prompt,
}) => {
  'type': 'collabAgentToolCall',
  'id': id,
  'tool': tool,
  'status': status,
  'senderThreadId': sender,
  'receiverThreadIds': receivers,
  'agentsStates': states,
  if (prompt != null) 'prompt': prompt,
};

/// Minimal app-server pipe: mirrors `codex_rpc_chat_test.dart` so these tests
/// exercise the real adapter rather than a test-only entry point.
class _Harness {
  _Harness({String? resumeId}) {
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
    chat = CodexRpcChat(
      target: RuntimeTarget.wsl('Ubuntu'),
      directory: '/work space',
      resumeId: resumeId,
      spawn: (_, _) async => child,
    );
  }

  late final CodexRpcChat chat;
  final events = StreamController<List<int>>(sync: true);
  final calls = <Map<String, dynamic>>[];

  Map<String, dynamic> last(String method) => calls.lastWhere(
    (r) => r['method'] == method,
    orElse: () => throw StateError('no $method'),
  );

  void emit(Map<String, Object?> event) =>
      events.add(utf8.encode('${jsonEncode(event)}\n'));

  void reply(String method, Map<String, Object?> result) =>
      emit({'id': last(method)['id'], 'result': result});

  void notify(String method, Map<String, Object?> data, {Object? id}) => emit({
    if (id != null) 'id': id,
    'method': method,
    'params': {'threadId': 'thread', 'turnId': 'turn', ...data},
  });

  void ready() {
    reply('initialize', {});
    reply('thread/start', {
      'thread': {'id': 'thread'},
      'model': 'a',
    });
  }

  void begin() {
    ready();
    expect(chat.act('send', 'hello'), isTrue);
    reply('turn/start', {
      'turn': {'id': 'turn'},
    });
  }

  ChatTranscriptSnapshot state() => chat.transcript.value;

  ChatWorkflowState? workflow() => state().controls?.workflow;

  Future<void> dispose() async {
    chat.dispose();
    await events.close();
  }
}

void main() {
  late _Harness h;

  setUp(() async {
    h = _Harness();
    await h.chat.start();
  });
  tearDown(() => h.dispose());

  test('collab items fill the workflow while normal tools stay out', () {
    h.begin();
    expect(h.workflow(), isNull);

    h.notify('item/started', {
      'item': collab(
        id: 'c1',
        tool: 'spawnAgent',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'pendingInit'},
        },
        prompt: 'Audit the parser',
      ),
    });
    var agent = h.workflow()!.agents.single;
    expect(agent.title, 'Audit the parser');
    expect(agent.phase, ChatWorkflowPhase.starting);
    expect(agent.type, isEmpty);

    h.notify('item/completed', {
      'item': {
        'type': 'commandExecution',
        'id': 'cmd',
        'command': 'ls',
        'status': 'completed',
      },
    });
    expect(h.workflow()!.agents, hasLength(1));
    expect(h.state().rows.single.detail, 'ls');

    // The same receiver thread keeps one row when the agent later works.
    h.notify('item/completed', {
      'item': collab(
        id: 'c2',
        tool: 'wait',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
      ),
    });
    agent = h.workflow()!.agents.single;
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(h.workflow()!.running, 1);

    h.notify('item/completed', {
      'item': collab(
        id: 'c3',
        tool: 'wait',
        status: 'completed',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'completed', 'message': 'Two bugs found'},
        },
      ),
    });
    agent = h.workflow()!.agents.single;
    expect(agent.phase, ChatWorkflowPhase.completed);
    expect(agent.summary, 'Two bugs found');
    expect(h.workflow()!.completed, 1);
  });

  test(
    'turn completion settles and the next send moves the roster to history',
    () {
      h.begin();
      h.notify('item/completed', {
        'item': {'type': 'agentMessage', 'id': 'm1', 'text': 'done'},
      });
      h.notify('item/started', {
        'item': collab(
          id: 'c1',
          tool: 'spawnAgent',
          receivers: ['child-a'],
          states: {
            'child-a': {'status': 'running'},
          },
          prompt: 'Audit the parser',
        ),
      });
      expect(h.workflow()!.agents.single.phase, ChatWorkflowPhase.running);

      h.notify('turn/completed', {
        'turn': {'id': 'turn'},
      });
      expect(h.state().busy, isFalse);
      final settled = h.workflow()!;
      expect(settled.agents.single.phase, ChatWorkflowPhase.stopped);
      expect(settled.running, 0);

      final row = h.state().rows.single;
      expect(row.workflowAfter, isNull);
      expect(row.text, 'done');

      // A new prompt owns a fresh workflow view; the archive stays on the row.
      expect(h.chat.act('send', 'again'), isTrue);
      expect(h.workflow(), isNull);
      expect(h.state().rows.single.workflowAfter, settled);
    },
  );

  test('failed and interrupted collab calls reach the workflow', () {
    h.begin();
    h.notify('item/started', {
      'item': collab(
        id: 'c1',
        tool: 'spawnAgent',
        receivers: ['child-a', 'child-b'],
        states: {
          'child-a': {'status': 'running'},
          'child-b': {'status': 'running'},
        },
        prompt: 'Pair',
      ),
    });
    h.notify('item/completed', {
      'item': collab(
        id: 'c2',
        tool: 'sendInput',
        status: 'failed',
        receivers: ['child-a'],
        states: {
          'child-a': {
            'status': 'errored',
            'message': 'send failed ${'z' * 400}',
          },
        },
      ),
    });
    h.notify('item/completed', {
      'item': collab(
        id: 'c3',
        tool: 'interruptAgent',
        status: 'completed',
        receivers: ['child-b'],
        states: {
          'child-b': {'status': 'running'},
        },
      ),
    });
    final agents = h.workflow()!.agents;
    expect(agents.map((a) => a.id), ['child-a', 'child-b']);
    expect(agents.map((a) => a.phase), [
      ChatWorkflowPhase.failed,
      ChatWorkflowPhase.stopped,
    ]);
    expect(agents.first.summary, startsWith('send failed'));
    expect(
      agents.first.summary.length,
      lessThanOrEqualTo(ChatWorkflowBounds.summary),
    );
  });

  test(
    'disconnect settles a running agent instead of leaving it working',
    () async {
      h.begin();
      h.notify('item/started', {
        'item': collab(
          id: 'c1',
          tool: 'spawnAgent',
          receivers: ['child-a'],
          states: {
            'child-a': {'status': 'running'},
          },
          prompt: 'Long task',
        ),
      });
      expect(h.workflow()!.agents.single.phase, ChatWorkflowPhase.running);
      await h.events.close();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(h.workflow()!.agents.single.phase, ChatWorkflowPhase.stopped);
    },
  );

  test('thread/resume replays finished turns into the latest one', () async {
    await h.dispose();
    h = _Harness(resumeId: 'thread');
    await h.chat.start();
    h.reply('initialize', {});
    h.reply('thread/resume', {
      'model': 'a',
      'thread': {
        'id': 'thread',
        'turns': [
          {
            'id': 'turn-1',
            'status': 'completed',
            'items': [
              {
                'type': 'userMessage',
                'id': 'u1',
                'content': [
                  {'type': 'text', 'text': 'go'},
                ],
              },
              collab(
                id: 'c1',
                tool: 'spawnAgent',
                status: 'completed',
                receivers: ['child-a'],
                states: {
                  'child-a': {'status': 'running'},
                },
                prompt: 'First task',
              ),
              collab(
                id: 'c2',
                tool: 'wait',
                status: 'completed',
                receivers: ['child-a'],
                states: {
                  'child-a': {'status': 'completed', 'message': 'first done'},
                },
              ),
              {'type': 'agentMessage', 'id': 'm1', 'text': 'first answer'},
            ],
          },
          {
            'id': 'turn-2',
            'status': 'completed',
            'items': [
              collab(
                id: 'c3',
                tool: 'spawnAgent',
                status: 'completed',
                receivers: ['child-b'],
                states: {
                  'child-b': {'status': 'running'},
                },
                prompt: 'Second task',
              ),
              collab(
                id: 'c4',
                tool: 'wait',
                status: 'completed',
                receivers: ['child-b'],
                states: {
                  'child-b': {'status': 'completed', 'message': 'second done'},
                },
              ),
              {'type': 'agentMessage', 'id': 'm2', 'text': 'second answer'},
            ],
          },
        ],
      },
    });

    expect(h.state().controls!.ready, isTrue);
    expect(h.state().busy, isFalse);
    final latest = h.workflow()!;
    expect(latest.agents.single.id, 'child-b');
    expect(latest.agents.single.title, 'Second task');
    expect(latest.agents.single.phase, ChatWorkflowPhase.completed);
    expect(latest.agents.single.summary, 'second done');

    final rows = h.state().rows;
    expect(rows.map((r) => r.text), ['go', 'first answer', 'second answer']);
    final first = rows.firstWhere((r) => r.text == 'first answer');
    expect(first.workflowAfter!.agents.single.id, 'child-a');
    expect(
      first.workflowAfter!.agents.single.phase,
      ChatWorkflowPhase.completed,
    );
    expect(first.workflowAfter!.agents.single.summary, 'first done');
    expect(rows.last.workflowAfter, isNull);
  });

  test(
    'thread/resume keeps an in-progress turn live and stops nothing',
    () async {
      await h.dispose();
      h = _Harness(resumeId: 'thread');
      await h.chat.start();
      h.reply('initialize', {});
      h.reply('thread/resume', {
        'model': 'a',
        'thread': {
          'id': 'thread',
          'turns': [
            {
              'id': 'turn-1',
              'status': 'completed',
              'items': [
                collab(
                  id: 'c1',
                  tool: 'spawnAgent',
                  status: 'completed',
                  receivers: ['child-a'],
                  states: {
                    'child-a': {'status': 'running'},
                  },
                  prompt: 'First task',
                ),
                {'type': 'agentMessage', 'id': 'm1', 'text': 'first answer'},
              ],
            },
            {
              'id': 'turn-2',
              'status': 'inProgress',
              'items': [
                {'type': 'agentMessage', 'id': 'm2', 'text': 'working'},
                collab(
                  id: 'c2',
                  tool: 'spawnAgent',
                  receivers: ['child-b'],
                  states: {
                    'child-b': {'status': 'running'},
                  },
                  prompt: 'Second task',
                ),
              ],
            },
          ],
        },
      });

      expect(h.state().busy, isTrue);
      final live = h.workflow()!;
      expect(live.agents.single.id, 'child-b');
      expect(live.agents.single.phase, ChatWorkflowPhase.running);

      final rows = h.state().rows;
      // The abandoned turn-1 task settles when its turn is replaced.
      final firstRow = rows.firstWhere((r) => r.text == 'first answer');
      expect(firstRow.workflowAfter!.agents.single.id, 'child-a');
      expect(
        firstRow.workflowAfter!.agents.single.phase,
        ChatWorkflowPhase.stopped,
      );
      // The live turn keeps its subagents in the controls, not the transcript.
      expect(rows.last.workflowAfter, isNull);
    },
  );
}
