import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_workflow.dart';
import 'package:teampilot/services/chat/chat_workflow_tracker.dart';

class _Clock {
  _Clock(this.ms);
  int ms;
  DateTime now() => DateTime.fromMillisecondsSinceEpoch(ms);
}

Map<String, Object?> _toolUse(
  String id,
  String name,
  Object? input, {
  String parent = 'toolu_task',
}) => {
  'type': 'assistant',
  'parent_tool_use_id': parent,
  'message': {
    'role': 'assistant',
    'content': [
      {'type': 'tool_use', 'id': id, 'name': name, 'input': input},
    ],
  },
};

void main() {
  late ChatWorkflowTracker tracker;
  setUp(() => tracker = ChatWorkflowTracker());

  test('one entry per delegation call across every channel', () {
    expect(
      tracker.onDelegationToolUse(
        toolUseId: 'toolu_task',
        toolName: 'Task',
        input: {
          'description': 'Refactor the parser',
          'subagent_type': 'Explore',
        },
      ),
      isTrue,
    );
    expect(tracker.length, 1);
    var agent = tracker.snapshot().agents.single;
    expect(agent.id, 'toolu_task');
    expect(agent.title, 'Refactor the parser');
    expect(agent.type, 'Explore');
    expect(agent.phase, ChatWorkflowPhase.starting);
    expect(agent.usage, isNull);

    // task_started links the CLI's task id to the same tool call.
    tracker.onSystem({
      'type': 'system',
      'subtype': 'task_started',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'description': 'Refactor the parser',
      'task_type': 'local_agent',
    });
    expect(tracker.length, 1);

    tracker.onSystem({
      'type': 'system',
      'subtype': 'task_progress',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'description': 'Refactor the parser',
      'last_tool_name': 'Grep',
      'usage': {'total_tokens': 4200, 'tool_uses': 3, 'duration_ms': 9000},
    });
    agent = tracker.snapshot().agents.single;
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(agent.lastTool, 'Grep');
    expect(agent.usage!.totalTokens, 4200);
    expect(agent.usage!.toolUses, 3);
    expect(agent.usage!.durationMs, 9000);

    // A subagent tool call becomes one bounded preview row.
    expect(
      tracker.onSubagentMessage(
        _toolUse('toolu_sub', 'Read', {'file_path': '/app/lib/main.dart'}),
      ),
      isTrue,
    );
    agent = tracker.snapshot().agents.single;
    expect(agent.steps, ['Read /app/lib/main.dart']);
    expect(agent.lastTool, 'Read');
    expect(agent.phase, ChatWorkflowPhase.running);

    // task_notification ends it and releases the previews.
    tracker.onSystem({
      'type': 'system',
      'subtype': 'task_notification',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'status': 'completed',
      'output_file': '/tmp/task.txt',
      'summary': 'Renamed two helpers and added a test.',
      'usage': {'total_tokens': 9000, 'tool_uses': 5, 'duration_ms': 20000},
    });
    agent = tracker.snapshot().agents.single;
    expect(agent.phase, ChatWorkflowPhase.completed);
    expect(agent.steps, isEmpty);
    expect(agent.summary, 'Renamed two helpers and added a test.');
    expect(agent.usage!.toolUses, 5);
  });

  test('progress records feed the same task entry', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Agent',
      input: {'prompt': 'find the callers'},
    );
    expect(tracker.snapshot().agents.single.title, 'find the callers');

    final changed = tracker.onProgress({
      'type': 'progress',
      'toolUseID': 'toolu_sub',
      'parentToolUseID': 'toolu_task',
      'data': {
        'type': 'agent_progress',
        'message': {
          'type': 'assistant',
          'message': {
            'content': [
              {
                'type': 'tool_use',
                'id': 'toolu_sub',
                'name': 'Grep',
                'input': {'pattern': 'startChatAgent'},
              },
            ],
          },
        },
      },
    });
    expect(changed, isTrue);
    final agent = tracker.snapshot().agents.single;
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(agent.steps, ['Grep startChatAgent']);
    expect(agent.lastTool, 'Grep');
  });

  test('progress for a main-thread tool is not subagent work', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    expect(
      tracker.onProgress({
        'type': 'progress',
        'toolUseID': 'toolu_main',
        'data': {
          'type': 'bash_progress',
          'output': 'compiling',
          'elapsed_time_seconds': 4,
        },
      }),
      isFalse,
    );
    expect(tracker.snapshot().agents.single.steps, isEmpty);
    expect(tracker.snapshot().agents.single.phase, ChatWorkflowPhase.starting);
  });

  test('the delegation tool_result ends a task the CLI never named', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    expect(
      tracker.onDelegationToolResult(
        'toolu_task',
        isError: false,
        text: 'done',
      ),
      isTrue,
    );
    expect(tracker.snapshot().agents.single.phase, ChatWorkflowPhase.completed);
    expect(tracker.snapshot().agents.single.summary, 'done');

    // A later task_notification could not overwrite the finished task, and a
    // second tool_result is a no-op.
    expect(
      tracker.onDelegationToolResult('toolu_task', isError: true, text: 'boom'),
      isFalse,
    );
    expect(tracker.snapshot().agents.single.phase, ChatWorkflowPhase.completed);
  });

  test('an explicitly interrupted delegation result stops the task', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    expect(
      tracker.onDelegationToolResult(
        'toolu_task',
        isError: false,
        interrupted: true,
        text: 'interrupted by user',
      ),
      isTrue,
    );
    final agent = tracker.snapshot().agents.single;
    expect(agent.phase, ChatWorkflowPhase.stopped);
    expect(agent.settledAtMs, isNotNull);
    expect(tracker.snapshot().stopped, 1);
    expect(tracker.snapshot().completed, 0);
  });

  test('a failed delegation result stays failed even if interrupted', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    tracker.onDelegationToolResult(
      'toolu_task',
      isError: true,
      interrupted: true,
      text: 'boom',
    );
    expect(tracker.snapshot().agents.single.phase, ChatWorkflowPhase.failed);
  });

  test('a failed task keeps only a bounded summary', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    tracker.onSubagentMessage(_toolUse('s1', 'Bash', {'command': 'ls'}));
    tracker.onSystem({
      'type': 'system',
      'subtype': 'task_notification',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'status': 'failed',
      'summary': 'error: ' * 200,
    });
    final agent = tracker.snapshot().agents.single;
    expect(agent.phase, ChatWorkflowPhase.failed);
    expect(agent.steps, isEmpty);
    expect(agent.summary.length, lessThanOrEqualTo(ChatWorkflowBounds.summary));
    expect(agent.summary.endsWith('…'), isTrue);
  });

  test('stopped and cancelled tasks are not reported as completed', () {
    for (final status in ['stopped', 'cancelled']) {
      final local = ChatWorkflowTracker();
      local.onDelegationToolUse(
        toolUseId: 'toolu_$status',
        toolName: 'Task',
        input: {'description': status},
      );
      local.onSystem({
        'type': 'system',
        'subtype': 'task_notification',
        'task_id': 'tk-$status',
        'tool_use_id': 'toolu_$status',
        'status': status,
      });
      expect(local.snapshot().agents.single.phase, ChatWorkflowPhase.stopped);
    }
  });

  test('repeated identical progress does not republish', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    tracker.onSystem({
      'type': 'system',
      'subtype': 'task_progress',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'last_tool_name': 'Grep',
      'usage': {'total_tokens': 100, 'tool_uses': 1},
    });
    expect(
      tracker.onSystem({
        'type': 'system',
        'subtype': 'task_progress',
        'task_id': 'tk-1',
        'tool_use_id': 'toolu_task',
        'last_tool_name': 'Grep',
        'usage': {'total_tokens': 100, 'tool_uses': 1},
      }),
      isFalse,
    );
  });

  test('only delegation tools open a task', () {
    expect(
      tracker.onDelegationToolUse(
        toolUseId: 'toolu_x',
        toolName: 'Bash',
        input: {'command': 'ls'},
      ),
      isFalse,
    );
    expect(tracker.isEmpty, isTrue);
    expect(
      tracker.onSubagentMessage({'type': 'assistant', 'message': {}}),
      isFalse,
    );
  });

  test('a subagent message before task_started still opens one entry', () {
    expect(
      tracker.onSubagentMessage(_toolUse('s1', 'Read', {'path': 'a.dart'})),
      isTrue,
    );
    tracker.onSystem({
      'type': 'system',
      'subtype': 'task_started',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'description': 'Explore',
    });
    expect(tracker.length, 1);
    final agent = tracker.snapshot().agents.single;
    expect(agent.title, 'Explore');
    expect(agent.steps, ['Read a.dart']);
  });

  test('a long turn stays bounded', () {
    for (var i = 0; i < 12; i++) {
      tracker.onDelegationToolUse(
        toolUseId: 'toolu_$i',
        toolName: 'Task',
        input: {'description': 'task $i'},
      );
      tracker.onDelegationToolResult('toolu_$i', isError: false, text: 'ok');
    }
    final agents = tracker.snapshot().agents;
    expect(tracker.length, ChatWorkflowBounds.agents);
    expect(agents.first.title, 'task ${12 - ChatWorkflowBounds.agents}');
    expect(agents.last.title, 'task 11');

    final last = ChatWorkflowTracker();
    last.onDelegationToolUse(
      toolUseId: 'toolu_steps',
      toolName: 'Task',
      input: {'description': 'busy'},
    );
    for (var i = 0; i < 9; i++) {
      last.onSubagentMessage(
        _toolUse('s$i', 'Read', {'path': 'f$i.dart'}, parent: 'toolu_steps'),
      );
    }
    expect(last.snapshot().agents.single.steps, [
      for (var i = 3; i < 9; i++) 'Read f$i.dart',
    ]);
  });

  test('every counter and serialization pass stays bounded', () {
    for (var i = 0; i < 12; i++) {
      tracker.onDelegationToolUse(
        toolUseId: 'toolu_$i',
        toolName: 'Task',
        input: {'description': 'task $i', 'subagent_type': 'Explore'},
      );
      for (var s = 0; s < 9; s++) {
        tracker.onSubagentMessage(
          _toolUse('s$i-$s', 'Read', {'path': 'f$s.dart'}, parent: 'toolu_$i'),
        );
      }
      if (i.isEven) {
        tracker.onDelegationToolResult(
          'toolu_$i',
          isError: false,
          text: 'summary $i ' * 60,
        );
      }
    }
    final state = tracker.snapshot();
    expect(state.agents.length, ChatWorkflowBounds.agents);
    final json = state.toJson();
    expect(json['running'], state.running);
    expect(json['completed'], state.completed);
    expect(
      (json['agents']! as List).length,
      lessThanOrEqualTo(ChatWorkflowBounds.agents),
    );
    for (final agent in state.agents) {
      expect(agent.steps.length, lessThanOrEqualTo(ChatWorkflowBounds.steps));
      expect(
        agent.summary.length,
        lessThanOrEqualTo(ChatWorkflowBounds.summary),
      );
    }
  });

  test('a turn end stops whatever the CLI never finished', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_done',
      toolName: 'Task',
      input: {'description': 'done'},
    );
    tracker.onDelegationToolResult('toolu_done', isError: false, text: 'ok');
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_live',
      toolName: 'Task',
      input: {'description': 'live'},
    );
    tracker.onSubagentMessage(
      _toolUse('s1', 'Read', {'path': 'a.dart'}, parent: 'toolu_live'),
    );
    expect(tracker.snapshot().agents.last.steps, isNotEmpty);

    expect(tracker.closeTurn(), isTrue);
    final agents = tracker.snapshot().agents;
    expect(agents.map((a) => a.phase), [
      ChatWorkflowPhase.completed,
      ChatWorkflowPhase.stopped,
    ]);
    expect(agents.last.steps, isEmpty);
    expect(tracker.snapshot().running, 0);
    // Nothing was working any more, so a second call is quiet.
    expect(tracker.closeTurn(), isFalse);
  });

  test('a replayed task_notification does not republish', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    final notification = {
      'type': 'system',
      'subtype': 'task_notification',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'status': 'completed',
      'summary': 'done',
      'usage': {'total_tokens': 100, 'tool_uses': 2, 'duration_ms': 30},
    };
    expect(tracker.onSystem(notification), isTrue);
    expect(tracker.onSystem(notification), isFalse);
    expect(tracker.snapshot().agents.single.phase, ChatWorkflowPhase.completed);
  });

  test('a nested delegation gets its own entry, not an orphan', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_outer',
      toolName: 'Task',
      input: {'description': 'outer', 'subagent_type': 'general-purpose'},
    );
    expect(
      tracker.onSubagentMessage(
        _toolUse('toolu_inner', 'Task', {
          'description': 'inner search',
          'subagent_type': 'Explore',
        }, parent: 'toolu_outer'),
      ),
      isTrue,
    );
    final nested = tracker.onSubagentMessage(
      _toolUse('s1', 'Grep', {'pattern': 'x'}, parent: 'toolu_inner'),
    );
    expect(nested, isTrue);
    final agents = tracker.snapshot().agents;
    expect(agents.length, 2);
    expect(agents.first.id, 'toolu_outer');
    expect(agents.first.title, 'outer');
    // The outer task keeps one preview row for the call it made.
    expect(agents.first.steps.single, startsWith('Task'));
    expect(agents.last.id, 'toolu_inner');
    expect(agents.last.title, 'inner search');
    expect(agents.last.type, 'Explore');
    expect(agents.last.phase, ChatWorkflowPhase.running);
    expect(agents.first.steps, isNot(contains('Grep x')));
  });

  test('clear drops dead state so a reconnect starts empty', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    expect(tracker.clear(), isTrue);
    expect(tracker.isEmpty, isTrue);
    expect(tracker.snapshot().isEmpty, isTrue);
    expect(tracker.clear(), isFalse);
    // The old ids no longer resolve to anything.
    expect(
      tracker.onProgress({
        'type': 'progress',
        'parentToolUseID': 'toolu_task',
        'data': {'type': 'agent_progress'},
      }),
      isFalse,
    );
  });

  test('snapshot is cached between mutations', () {
    tracker.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    expect(identical(tracker.snapshot(), tracker.snapshot()), isTrue);
    tracker.onDelegationToolResult('toolu_task', isError: false, text: 'ok');
    expect(identical(tracker.snapshot(), tracker.snapshot()), isTrue);
    expect(tracker.snapshot().agents.single.phase, ChatWorkflowPhase.completed);
  });

  test('a live task keeps the millis it was created at', () {
    final clock = _Clock(1000);
    final local = ChatWorkflowTracker(clock: clock.now);
    local.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    var agent = local.snapshot().agents.single;
    expect(agent.startedAtMs, 1000);
    expect(agent.settledAtMs, isNull);

    clock.ms = 5000;
    local.onSystem({
      'type': 'system',
      'subtype': 'task_progress',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'last_tool_name': 'Grep',
    });
    agent = local.snapshot().agents.single;
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(agent.startedAtMs, 1000);
    expect(agent.settledAtMs, isNull);

    clock.ms = 9000;
    local.onDelegationToolResult('toolu_task', isError: true, text: 'boom');
    agent = local.snapshot().agents.single;
    expect(agent.phase, ChatWorkflowPhase.failed);
    expect(agent.startedAtMs, 1000);
    expect(agent.settledAtMs, 9000);
  });

  test('a replayed finish never moves the settle time', () {
    final clock = _Clock(2000);
    final local = ChatWorkflowTracker(clock: clock.now);
    local.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    final notification = {
      'type': 'system',
      'subtype': 'task_notification',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'status': 'completed',
      'summary': 'done',
    };
    clock.ms = 3000;
    expect(local.onSystem(notification), isTrue);
    expect(local.snapshot().agents.single.settledAtMs, 3000);

    // The replay lands minutes later: it must stay quiet and keep the stamp.
    clock.ms = 60000;
    expect(local.onSystem(notification), isFalse);
    expect(local.snapshot().agents.single.settledAtMs, 3000);
    // The other channel is inert too.
    expect(
      local.onDelegationToolResult('toolu_task', isError: false, text: 'done'),
      isFalse,
    );
    expect(local.snapshot().agents.single.settledAtMs, 3000);
  });

  test('a stopped turn finish stamps only the still-working rows', () {
    final clock = _Clock(100);
    final local = ChatWorkflowTracker(clock: clock.now);
    local.onDelegationToolUse(
      toolUseId: 'toolu_done',
      toolName: 'Task',
      input: {'description': 'done'},
    );
    clock.ms = 200;
    local.onDelegationToolResult('toolu_done', isError: false, text: 'ok');
    local.onDelegationToolUse(
      toolUseId: 'toolu_live',
      toolName: 'Task',
      input: {'description': 'live'},
    );
    local.onSubagentMessage(
      _toolUse('s1', 'Read', {'path': 'a.dart'}, parent: 'toolu_live'),
    );

    clock.ms = 700;
    expect(local.closeTurn(), isTrue);
    final agents = local.snapshot().agents;
    expect(agents.map((a) => a.phase), [
      ChatWorkflowPhase.completed,
      ChatWorkflowPhase.stopped,
    ]);
    expect(agents.map((a) => a.startedAtMs), [100, 200]);
    expect(agents.map((a) => a.settledAtMs), [200, 700]);

    // A second turn close at a later time changes nothing.
    clock.ms = 5000;
    expect(local.closeTurn(), isFalse);
    expect(local.snapshot().agents.map((a) => a.settledAtMs), [200, 700]);
  });

  test('failed and stopped notifications stamp a settle time', () {
    for (final status in ['failed', 'stopped']) {
      final clock = _Clock(10);
      final local = ChatWorkflowTracker(clock: clock.now);
      local.onDelegationToolUse(
        toolUseId: 'toolu_$status',
        toolName: 'Task',
        input: {'description': status},
      );
      clock.ms = 40;
      local.onSystem({
        'type': 'system',
        'subtype': 'task_notification',
        'task_id': 'tk-$status',
        'tool_use_id': 'toolu_$status',
        'status': status,
      });
      final agent = local.snapshot().agents.single;
      expect(agent.phase.finished, isTrue);
      expect(agent.startedAtMs, 10);
      expect(agent.settledAtMs, 40);
    }
  });

  test('a nested delegation is stamped with its own start millis', () {
    final clock = _Clock(50);
    final local = ChatWorkflowTracker(clock: clock.now);
    local.onDelegationToolUse(
      toolUseId: 'toolu_outer',
      toolName: 'Task',
      input: {'description': 'outer'},
    );
    clock.ms = 150;
    local.onSubagentMessage(
      _toolUse('toolu_inner', 'Task', {
        'description': 'inner search',
      }, parent: 'toolu_outer'),
    );
    final agents = local.snapshot().agents;
    expect(agents.map((a) => a.id), ['toolu_outer', 'toolu_inner']);
    expect(agents.map((a) => a.startedAtMs), [50, 150]);
    expect(agents.every((a) => a.settledAtMs == null), isTrue);
  });

  test('the snapshot round trips its timestamps', () {
    final clock = _Clock(70);
    final local = ChatWorkflowTracker(clock: clock.now);
    local.onDelegationToolUse(
      toolUseId: 'toolu_task',
      toolName: 'Task',
      input: {'description': 'x'},
    );
    clock.ms = 130;
    local.onDelegationToolResult('toolu_task', isError: false, text: 'ok');
    final state = local.snapshot();
    final restored = ChatWorkflowState.fromJson(state.toJson())!;
    expect(restored, state);
    expect(restored.agents.single.startedAtMs, 70);
    expect(restored.agents.single.settledAtMs, 130);
  });
}
