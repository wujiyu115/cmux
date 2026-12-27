import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_workflow.dart';
import 'package:teampilot/services/chat/codex_workflow.dart';

void main() {
  late DateTime now;
  late CodexWorkflow workflow;

  setUp(() {
    now = DateTime.utc(2026, 1, 1, 12);
    workflow = CodexWorkflow(clock: () => now);
  });

  Map<String, Object?> collab({
    required String id,
    required String tool,
    String status = 'inProgress',
    String sender = 'parent-thread-0',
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

  List<ChatWorkflowAgent> agents() => workflow.snapshot?.agents ?? const [];

  test('spawn then wait keep one row keyed by receiver thread', () {
    expect(
      workflow.onItem(
        'turn-1',
        collab(
          id: 'call-1',
          tool: 'spawnAgent',
          receivers: ['child-a'],
          states: {
            'child-a': {'status': 'pendingInit'},
          },
          prompt: 'Audit the parser',
        ),
      ),
      isTrue,
    );
    var agent = agents().single;
    expect(agent.id, 'child-a');
    expect(agent.title, 'Audit the parser');
    expect(agent.type, isEmpty);
    expect(agent.lastTool, isEmpty);
    expect(agent.steps, isEmpty);
    expect(agent.phase, ChatWorkflowPhase.starting);
    expect(agent.startedAtMs, now.millisecondsSinceEpoch);
    expect(agent.settledAtMs, isNull);

    now = now.add(const Duration(seconds: 5));
    // The wait tool names the same receiver thread: no second row.
    expect(
      workflow.onItem(
        'turn-1',
        collab(
          id: 'call-2',
          tool: 'wait',
          receivers: ['child-a'],
          states: {
            'child-a': {'status': 'running'},
          },
        ),
      ),
      isTrue,
    );
    agent = agents().single;
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(workflow.snapshot!.running, 1);

    now = now.add(const Duration(seconds: 5));
    expect(
      workflow.onItem(
        'turn-1',
        collab(
          id: 'call-3',
          tool: 'wait',
          status: 'completed',
          receivers: ['child-a'],
          states: {
            'child-a': {'status': 'completed', 'message': 'Found two bugs'},
          },
        ),
      ),
      isTrue,
    );
    agent = agents().single;
    expect(agent.phase, ChatWorkflowPhase.completed);
    expect(agent.summary, 'Found two bugs');
    expect(
      agent.startedAtMs,
      DateTime.utc(2026, 1, 1, 12).millisecondsSinceEpoch,
    );
    expect(agent.settledAtMs, now.millisecondsSinceEpoch);
  });

  test('a completed spawn or wait never claims a working agent finished', () {
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        status: 'completed',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
        prompt: 'Run tests',
      ),
    );
    expect(agents().single.phase, ChatWorkflowPhase.running);

    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-2',
        tool: 'wait',
        status: 'completed',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
      ),
    );
    expect(agents().single.phase, ChatWorkflowPhase.running);

    // A terminal action really does bound the agent the provider left running.
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-3',
        tool: 'closeAgent',
        status: 'completed',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
      ),
    );
    expect(agents().single.phase, ChatWorkflowPhase.stopped);
    expect(agents().single.settledAtMs, now.millisecondsSinceEpoch);
  });

  test('provider statuses map to phases and unknown ones are ignored', () {
    const mapping = {
      'pendingInit': ChatWorkflowPhase.starting,
      'running': ChatWorkflowPhase.running,
      'completed': ChatWorkflowPhase.completed,
      'errored': ChatWorkflowPhase.failed,
      'interrupted': ChatWorkflowPhase.stopped,
      'shutdown': ChatWorkflowPhase.stopped,
      'notFound': ChatWorkflowPhase.failed,
    };
    for (final entry in mapping.entries) {
      final tracker = CodexWorkflow(clock: () => now);
      tracker.onItem(
        'turn-1',
        collab(
          id: 'call-1',
          tool: 'spawnAgent',
          receivers: ['child-a'],
          states: {
            'child-a': {'status': entry.key},
          },
          prompt: 'Work',
        ),
      );
      expect(
        tracker.snapshot!.agents.single.phase,
        entry.value,
        reason: entry.key,
      );
    }

    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
        prompt: 'Work',
      ),
    );
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-2',
        tool: 'wait',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'brandNewStatus'},
        },
      ),
    );
    expect(agents().single.phase, ChatWorkflowPhase.running);
  });

  test('failed and interrupted collab calls bound working receivers', () {
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        receivers: ['child-a', 'child-b'],
        states: {
          'child-a': {'status': 'running'},
          'child-b': {'status': 'running'},
        },
        prompt: 'Long task',
      ),
    );
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-2',
        tool: 'sendInput',
        status: 'failed',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
      ),
    );
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-3',
        tool: 'wait',
        status: 'interrupted',
        receivers: ['child-b'],
        states: {
          'child-b': {'status': 'running'},
        },
      ),
    );
    expect(agents().map((a) => a.phase), [
      ChatWorkflowPhase.failed,
      ChatWorkflowPhase.stopped,
    ]);
  });

  test('normal tools and listAgents never become subagent rows', () {
    expect(
      workflow.onItem('turn-1', {
        'type': 'commandExecution',
        'id': 'cmd-1',
        'command': 'ls',
        'status': 'completed',
      }),
      isFalse,
    );
    expect(workflow.snapshot, isNull);

    expect(
      workflow.onItem(
        'turn-1',
        collab(
          id: 'call-1',
          tool: 'listAgents',
          status: 'completed',
          receivers: ['other-thread'],
          states: {
            'other-thread': {'status': 'running'},
          },
        ),
      ),
      isFalse,
    );
    expect(workflow.snapshot, isNull);

    // ... but it can refresh a row a real agent tool created.
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-2',
        tool: 'spawnAgent',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
        prompt: 'Work',
      ),
    );
    expect(
      workflow.onItem(
        'turn-1',
        collab(
          id: 'call-3',
          tool: 'listAgents',
          status: 'completed',
          receivers: ['child-a'],
          states: {
            'child-a': {'status': 'completed'},
          },
        ),
      ),
      isTrue,
    );
    expect(agents().single.phase, ChatWorkflowPhase.completed);
  });

  test('replayed frames are idempotent and a new turn replaces the view', () {
    final spawn = collab(
      id: 'call-1',
      tool: 'spawnAgent',
      receivers: ['child-a'],
      states: {
        'child-a': {'status': 'running'},
      },
      prompt: 'Work',
    );
    workflow.onItem('turn-1', spawn);
    final first = workflow.snapshot;
    expect(workflow.onItem('turn-1', spawn), isFalse);
    expect(identical(workflow.snapshot, first), isTrue);
    expect(agents(), hasLength(1));

    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        status: 'completed',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'completed', 'message': 'ok'},
        },
        prompt: 'Work',
      ),
    );
    final settledAt = agents().single.settledAtMs;
    now = now.add(const Duration(minutes: 1));
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        status: 'completed',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'completed', 'message': 'ok'},
        },
        prompt: 'Work',
      ),
    );
    expect(agents(), hasLength(1));
    expect(agents().single.settledAtMs, settledAt);
    expect(workflow.onItem('turn-1', spawn), isFalse);
    expect(agents().single.phase, ChatWorkflowPhase.completed);
    workflow.onItem(
      'turn-1',
      collab(
        id: 'again',
        tool: 'sendInput',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
      ),
    );
    expect(agents().single.phase, ChatWorkflowPhase.running);
    expect(agents().single.startedAtMs, now.millisecondsSinceEpoch);
    expect(agents().single.settledAtMs, isNull);
    expect(agents().single.summary, isEmpty);

    workflow.onItem(
      'turn-2',
      collab(
        id: 'call-9',
        tool: 'spawnAgent',
        receivers: ['child-b'],
        states: {
          'child-b': {'status': 'running'},
        },
        prompt: 'Second turn',
      ),
    );
    expect(agents().single.id, 'child-b');
    expect(workflow.turn, 'turn-2');
  });

  test('rows are bounded and an evicted receiver cannot come back', () {
    final receivers = [for (var i = 0; i < 9; i++) 'child-$i'];
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        receivers: receivers,
        states: {
          for (final id in receivers) id: {'status': 'running'},
        },
        prompt: 'Batch',
      ),
    );
    expect(agents(), hasLength(ChatWorkflowBounds.agents));
    expect(agents().map((a) => a.id), isNot(contains('child-0')));

    // A late wait naming the evicted thread stays out of the view.
    expect(
      workflow.onItem(
        'turn-1',
        collab(
          id: 'call-2',
          tool: 'wait',
          receivers: ['child-0'],
          states: {
            'child-0': {'status': 'completed'},
          },
        ),
      ),
      isFalse,
    );
    expect(agents(), hasLength(ChatWorkflowBounds.agents));
    expect(agents().map((a) => a.id), isNot(contains('child-0')));
  });

  test('finished rows are evicted before running ones', () {
    final receivers = [for (var i = 0; i < 8; i++) 'child-$i'];
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        receivers: receivers,
        states: {
          for (final id in receivers) id: {'status': 'running'},
        },
        prompt: 'Batch',
      ),
    );
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-2',
        tool: 'wait',
        status: 'completed',
        receivers: ['child-0'],
        states: {
          'child-0': {'status': 'completed'},
        },
      ),
    );
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-3',
        tool: 'spawnAgent',
        receivers: ['child-8'],
        states: {
          'child-8': {'status': 'running'},
        },
        prompt: 'Late',
      ),
    );
    final ids = agents().map((a) => a.id).toList();
    expect(ids, hasLength(ChatWorkflowBounds.agents));
    expect(ids, isNot(contains('child-0')));
    expect(ids, containsAll(['child-1', 'child-7', 'child-8']));
  });

  test('labels and summaries are clipped and scrubbed of thread ids', () {
    const uuid = '0199c6a5-7a51-7c1f-9a55-0b7c9f2a1d3e';
    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-1',
        tool: 'spawnAgent',
        receivers: ['child-a'],
        states: {
          'child-a': {'status': 'running'},
        },
        prompt: 'Inspect child-a and $uuid ${'x' * 400}',
      ),
    );
    final title = agents().single.title;
    expect(title, isNot(contains('child-a')));
    expect(title, isNot(contains(uuid)));
    expect(title.length, lessThanOrEqualTo(ChatWorkflowBounds.title));
    expect(title, startsWith('Inspect and'));

    workflow.onItem(
      'turn-1',
      collab(
        id: 'call-2',
        tool: 'wait',
        status: 'completed',
        receivers: ['child-a'],
        states: {
          'child-a': {
            'status': 'completed',
            'message': 'parent-thread-0 finished child-a: ${'y' * 600}',
          },
        },
      ),
    );
    final summary = agents().single.summary;
    expect(summary, isNot(contains('child-a')));
    expect(summary, isNot(contains('parent-thread-0')));
    expect(summary.length, lessThanOrEqualTo(ChatWorkflowBounds.summary));

    // No prompt means no invented label: the UI shows its own generic text.
    workflow.onItem(
      'turn-2',
      collab(
        id: 'call-3',
        tool: 'spawnAgent',
        receivers: ['child-b'],
        states: {
          'child-b': {'status': 'running'},
        },
      ),
    );
    expect(agents().single.title, isEmpty);
  });

  test(
    'endTurn stops working agents, keeps finished ones and clear drops all',
    () {
      workflow.onItem(
        'turn-1',
        collab(
          id: 'call-1',
          tool: 'spawnAgent',
          receivers: ['child-a', 'child-b'],
          states: {
            'child-a': {'status': 'running'},
            'child-b': {'status': 'completed', 'message': 'done'},
          },
          prompt: 'Pair',
        ),
      );
      now = now.add(const Duration(seconds: 3));
      final settled = workflow.endTurn()!;
      expect(settled.agents.map((a) => a.phase), [
        ChatWorkflowPhase.stopped,
        ChatWorkflowPhase.completed,
      ]);
      expect(settled.agents.first.settledAtMs, now.millisecondsSinceEpoch);
      expect(settled.agents.last.summary, 'done');
      expect(workflow.snapshot, settled);

      workflow.clear();
      expect(workflow.snapshot, isNull);
      expect(workflow.isEmpty, isTrue);
      expect(workflow.turn, isNull);
    },
  );
}
