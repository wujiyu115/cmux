import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/claude_rpc_chat.dart';

class _Child extends Mock implements Process {}

class _Input extends Mock implements IOSink {}

void main() {
  late ClaudeRpcChat chat;
  late StreamController<List<int>> events;
  late List<Map<String, dynamic>> calls;
  late _Input input;
  late DateTime now;

  ChatTranscriptSnapshot state() => chat.transcript.value;
  ChatWorkflowState? workflow() => state().controls?.workflow;

  void emit(Map<String, Object?> event) =>
      events.add(utf8.encode('${jsonEncode(event)}\n'));

  /// Streaming refreshes land on a 32 ms frame.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  void handshake() {
    emit({
      'type': 'control_response',
      'response': {
        'subtype': 'success',
        'request_id': calls.last['request_id'],
        'response': {
          'models': [
            {'value': 'sonnet'},
          ],
          'commands': [
            {'name': 'help'},
          ],
        },
      },
    });
  }

  Map<String, Object?> taskUse({
    String id = 'toolu_task',
    String description = 'Explore the parser',
  }) => {
    'type': 'assistant',
    'session_id': 's1',
    'parent_tool_use_id': null,
    'message': {
      'role': 'assistant',
      'content': [
        {
          'type': 'tool_use',
          'id': id,
          'name': 'Task',
          'input': {'description': description, 'subagent_type': 'Explore'},
        },
      ],
    },
  };

  setUp(() async {
    events = StreamController(sync: true);
    calls = [];
    input = _Input();
    now = DateTime.utc(2026, 11, 9, 10);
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
    chat = ClaudeRpcChat(
      target: RuntimeTarget.local(),
      directory: '/app',
      spawn: (_, _) async => child,
      clock: () => now,
    );
    await chat.start();
    handshake();
  });

  tearDown(() async {
    chat.dispose();
    await events.close();
  });

  test(
    'nested permission uses the live request, without replacing the parent session',
    () {
      expect(chat.act('send', 'start'), isTrue);
      emit(taskUse());
      const nested = {
        'parent_tool_use_id': 'toolu_task',
        'session_id': 'child',
        'request_id': 'r1',
      };
      emit({
        ...nested,
        'type': 'control_request',
        'request': {
          'subtype': 'can_use_tool',
          'tool_name': 'Read',
          'input': {'file_path': 'a.txt'},
        },
      });
      expect(state().sessionId, 's1');
      final id = state().controls!.dialog!['id'] as String;
      expect(chat.act('answer', 'true', requestId: 'old'), isFalse);
      emit({...nested, 'type': 'control_cancel_request'});
      expect(state().controls!.dialog, isNull);
      expect(chat.act('answer', 'true', requestId: id), isFalse);
    },
  );

  test('a turn without subagents publishes no workflow', () {
    expect(chat.act('send', 'hello'), isTrue);
    emit({
      'type': 'assistant',
      'session_id': 's1',
      'parent_tool_use_id': null,
      'message': {
        'role': 'assistant',
        'content': [
          {'type': 'text', 'text': 'hi'},
        ],
      },
    });
    expect(workflow(), isNull);
    expect(state().controls!.toJson().containsKey('workflow'), isFalse);
  });

  test('a delegated task is aggregated, bounded and released', () async {
    expect(chat.act('send', 'explore the repo'), isTrue);
    emit(taskUse());
    var current = workflow();
    expect(current, isNotNull);
    expect(current!.total, 1);
    expect(current.agents.single.phase, ChatWorkflowPhase.starting);
    expect(current.agents.single.title, 'Explore the parser');
    expect(current.agents.single.type, 'Explore');

    // Subagent traffic never reaches the transcript, only the workflow.
    emit({
      'type': 'assistant',
      'session_id': 's1',
      'parent_tool_use_id': 'toolu_task',
      'message': {
        'role': 'assistant',
        'content': [
          {'type': 'text', 'text': 'subagent secret'},
          {
            'type': 'tool_use',
            'id': 'toolu_sub',
            'name': 'Read',
            'input': {'file_path': 'lib/a.dart'},
          },
        ],
      },
    });
    emit({
      'type': 'system',
      'subtype': 'task_started',
      'session_id': 's1',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'description': 'Explore the parser',
      'task_type': 'local_agent',
    });
    emit({
      'type': 'system',
      'subtype': 'task_progress',
      'session_id': 's1',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'last_tool_name': 'Read',
      'usage': {'total_tokens': 700, 'tool_uses': 1, 'duration_ms': 1500},
    });
    await settle();

    expect(state().rows.any((r) => r.text.contains('subagent secret')), false);
    current = workflow();
    expect(current!.total, 1);
    final running = current.agents.single;
    expect(running.phase, ChatWorkflowPhase.running);
    expect(running.steps, ['Read lib/a.dart']);
    expect(running.lastTool, 'Read');
    expect(running.usage!.totalTokens, 700);
    expect(running.usage!.toolUses, 1);
    // No invented progress: the payload carries counters only.
    final keys = running.toJson().keys.join(',');
    expect(keys, isNot(contains('percent')));
    expect(keys, isNot(contains('progress')));

    emit({
      'type': 'system',
      'subtype': 'task_notification',
      'session_id': 's1',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'status': 'completed',
      'output_file': '/tmp/task.txt',
      'summary': 'Moved the parser into lib/parser.',
      'usage': {'total_tokens': 1500, 'tool_uses': 4, 'duration_ms': 8000},
    });
    emit({
      'type': 'result',
      'subtype': 'success',
      'is_error': false,
      'session_id': 's1',
      'result': 'done',
    });
    await settle();

    expect(state().busy, isFalse);
    current = workflow();
    final done = current!.agents.single;
    expect(done.phase, ChatWorkflowPhase.completed);
    expect(done.steps, isEmpty);
    expect(done.summary, 'Moved the parser into lib/parser.');
    expect(done.usage!.toolUses, 4);
    expect(current.completed, 1);
    expect(current.running, 0);
  });

  test('the delegation tool_result closes a task the CLI never named', () {
    chat.act('send', 'explore');
    emit(taskUse(id: 'toolu_only'));
    expect(workflow()!.agents.single.phase, ChatWorkflowPhase.starting);
    emit({
      'type': 'user',
      'session_id': 's1',
      'parent_tool_use_id': null,
      'message': {
        'role': 'user',
        'content': [
          {
            'type': 'tool_result',
            'tool_use_id': 'toolu_only',
            'content': [
              {'type': 'text', 'text': 'three call sites'},
            ],
          },
        ],
      },
    });
    final agent = workflow()!.agents.single;
    expect(agent.phase, ChatWorkflowPhase.completed);
    expect(agent.summary, 'three call sites');
  });

  test(
    'progress frames inside a subagent stay attributed to its task',
    () async {
      chat.act('send', 'explore');
      emit(taskUse());
      emit({
        'type': 'progress',
        'session_id': 's1',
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
      // A main-thread progress record must not invent a task.
      emit({
        'type': 'progress',
        'session_id': 's1',
        'toolUseID': 'toolu_main',
        'data': {'type': 'bash_progress', 'output': 'compiling'},
      });
      await settle();
      final current = workflow()!;
      expect(current.total, 1);
      expect(current.agents.single.steps, ['Grep startChatAgent']);
      expect(current.agents.single.phase, ChatWorkflowPhase.running);
    },
  );

  test('a new turn drops the previous turn tasks', () {
    chat.act('send', 'explore');
    emit(taskUse());
    emit({
      'type': 'result',
      'subtype': 'success',
      'is_error': false,
      'session_id': 's1',
    });
    expect(workflow(), isNotNull);
    expect(chat.act('send', 'next question'), isTrue);
    expect(workflow(), isNull);
  });

  test('an explicitly interrupted delegation result stops its task', () {
    chat.act('send', 'explore');
    emit(taskUse(id: 'toolu_task'));
    emit({
      'type': 'user',
      'session_id': 's1',
      'parent_tool_use_id': null,
      'message': {
        'role': 'user',
        'content': [
          {
            'type': 'tool_result',
            'tool_use_id': 'toolu_task',
            'is_error': false,
            'status': 'cancelled',
            'content': 'The user does not want to proceed.',
          },
        ],
      },
    });
    final agent = workflow()!.agents.single;
    expect(agent.phase, ChatWorkflowPhase.stopped);
    expect(workflow()!.completed, 0);
    expect(workflow()!.stopped, 1);
  });

  test('a new prompt freezes the previous turn workflow onto its row', () {
    chat.act('send', 'explore');
    emit(taskUse(id: 'toolu_done', description: 'Explore the parser'));
    emit({
      'type': 'system',
      'subtype': 'task_notification',
      'session_id': 's1',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_done',
      'status': 'completed',
      'summary': 'Moved the parser.',
    });
    emit(taskUse(id: 'toolu_left', description: 'Never reported'));
    emit({
      'type': 'result',
      'subtype': 'success',
      'is_error': false,
      'session_id': 's1',
    });
    // The current turn's roster lives in controls only, never in a row.
    expect(workflow()!.completed, 1);
    expect(workflow()!.stopped, 1);
    expect(state().rows.where((r) => r.workflowAfter != null), isEmpty);

    expect(chat.act('send', 'next question'), isTrue);

    // The live controls start the new turn empty; the previous turn keeps its
    // roster on one earlier row, so nothing is shown twice.
    expect(workflow(), isNull);
    final archived = state().rows
        .where((r) => r.workflowAfter != null)
        .toList();
    expect(archived, hasLength(1));
    final frozen = archived.single.workflowAfter!;
    expect(frozen.agents.map((a) => a.id).toList(), [
      'toolu_done',
      'toolu_left',
    ]);
    expect(frozen.agents.first.phase, ChatWorkflowPhase.completed);
    expect(frozen.agents.first.summary, 'Moved the parser.');
    expect(frozen.agents.last.phase, ChatWorkflowPhase.stopped);
    expect(frozen.running, 0);
    final prompt = state().rows.lastWhere(
      (r) => r.kind == ChatTranscriptRowKind.user,
    );
    expect(prompt.text, 'next question');
    expect(
      state().rows.indexWhere((r) => r.id == archived.single.id),
      lessThan(state().rows.indexWhere((r) => r.id == prompt.id)),
    );
  });

  test('a disconnect keeps completed tasks as frozen history', () async {
    chat.act('send', 'explore');
    emit(taskUse(id: 'toolu_done'));
    emit({
      'type': 'system',
      'subtype': 'task_notification',
      'session_id': 's1',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_done',
      'status': 'completed',
      'summary': 'done',
    });
    await events.close();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(chat.failed, isTrue);
    expect(workflow(), isNull);
    final archived = state().rows
        .where((r) => r.workflowAfter != null)
        .toList();
    expect(archived, hasLength(1));
    expect(
      archived.single.workflowAfter!.agents.single.phase,
      ChatWorkflowPhase.completed,
    );
  });

  test('an unchanged task frame does not publish again', () async {
    chat.act('send', 'explore');
    emit(taskUse());
    final progress = {
      'type': 'system',
      'subtype': 'task_progress',
      'session_id': 's1',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'last_tool_name': 'Read',
      'usage': {'total_tokens': 120, 'tool_uses': 1, 'duration_ms': 40},
    };
    emit(progress);
    await settle();

    var publishes = 0;
    chat.transcript.addListener(() => publishes++);
    emit(progress);
    await settle();
    expect(publishes, 0);
    expect(workflow()!.agents.single.usage!.totalTokens, 120);
  });

  test('a progress frame may name the task by its CLI task id', () async {
    chat.act('send', 'explore');
    emit(taskUse());
    emit({
      'type': 'system',
      'subtype': 'task_started',
      'session_id': 's1',
      'task_id': 'tk-1',
      'tool_use_id': 'toolu_task',
      'description': 'Explore the parser',
      'task_type': 'local_agent',
    });
    emit({
      'type': 'progress',
      'session_id': 's1',
      'toolUseID': 'toolu_sub',
      'parentToolUseID': 'tk-1',
      'data': {
        'type': 'agent_progress',
        'message': {
          'type': 'assistant',
          'message': {
            'role': 'assistant',
            'content': [
              {
                'type': 'tool_use',
                'id': 'toolu_sub',
                'name': 'Read',
                'input': {'file_path': 'lib/b.dart'},
              },
            ],
          },
        },
      },
    });
    await settle();
    final current = workflow()!;
    expect(current.total, 1);
    expect(current.agents.single.id, 'toolu_task');
    expect(current.agents.single.steps, ['Read lib/b.dart']);
  });

  test('the turn result stops a task the CLI never finished', () async {
    chat.act('send', 'explore');
    emit(taskUse());
    emit({
      'type': 'assistant',
      'session_id': 's1',
      'parent_tool_use_id': 'toolu_task',
      'message': {
        'role': 'assistant',
        'content': [
          {
            'type': 'tool_use',
            'id': 'toolu_sub',
            'name': 'Read',
            'input': {'file_path': 'lib/c.dart'},
          },
        ],
      },
    });
    await settle();
    expect(workflow()!.agents.single.steps, ['Read lib/c.dart']);
    expect(workflow()!.agents.single.phase, ChatWorkflowPhase.running);
    emit({
      'type': 'result',
      'subtype': 'success',
      'is_error': false,
      'session_id': 's1',
      'result': 'interrupted',
    });
    final done = workflow()!.agents.single;
    expect(done.phase, ChatWorkflowPhase.stopped);
    expect(done.steps, isEmpty);
    expect(workflow()!.running, 0);
  });

  test('a disconnected process leaves no subagent state behind', () async {
    chat.act('send', 'explore');
    emit(taskUse());
    expect(workflow(), isNotNull);
    await events.close();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(chat.failed, isTrue);
    expect(state().controls!.workflow, isNull);
    expect(state().controls!.failed, isTrue);
  });

  test('a failing tool_result is marked failed with its local duration', () {
    ChatTranscriptRow tool() =>
        state().rows.singleWhere((r) => r.kind == ChatTranscriptRowKind.tool);
    Map<String, Object?> call() => {
      'type': 'assistant',
      'session_id': 's1',
      'parent_tool_use_id': null,
      'message': {
        'role': 'assistant',
        'content': [
          {
            'type': 'tool_use',
            'id': 'toolu_1',
            'name': 'Bash',
            'input': {'command': 'false'},
          },
        ],
      },
    };
    chat.act('send', 'run it');
    emit(call());
    expect(tool().running, isTrue);
    expect(tool().durationMs, isNull);
    now = now.add(const Duration(milliseconds: 1500));
    emit({
      'type': 'user',
      'session_id': 's1',
      'parent_tool_use_id': null,
      'message': {
        'role': 'user',
        'content': [
          {
            'type': 'tool_result',
            'tool_use_id': 'toolu_1',
            'is_error': true,
            'content': 'exit 1',
          },
        ],
      },
    });
    expect(tool().failed, isTrue);
    expect(tool().running, isFalse);
    expect(tool().durationMs, 1500);
    expect(tool().text, 'exit 1');
    // The same call re-emitted while streaming cannot clear the failure.
    emit(call());
    expect(tool().failed, isTrue);
    expect(tool().durationMs, 1500);
  });

  test('a subsecond tool run reports no duration at all', () {
    chat.act('send', 'run it');
    emit({
      'type': 'assistant',
      'session_id': 's1',
      'parent_tool_use_id': null,
      'message': {
        'role': 'assistant',
        'content': [
          {
            'type': 'tool_use',
            'id': 'toolu_2',
            'name': 'Read',
            'input': {'file_path': 'a.txt'},
          },
        ],
      },
    });
    now = now.add(const Duration(milliseconds: 400));
    emit({
      'type': 'user',
      'session_id': 's1',
      'parent_tool_use_id': null,
      'message': {
        'role': 'user',
        'content': [
          {
            'type': 'tool_result',
            'tool_use_id': 'toolu_2',
            'is_error': false,
            'content': 'fine',
          },
        ],
      },
    });
    final row = state().rows.singleWhere(
      (r) => r.kind == ChatTranscriptRowKind.tool,
    );
    expect(row.failed, isFalse);
    expect(row.durationMs, isNull);
    expect(row.toJson().containsKey('durationMs'), isFalse);
  });

  Map<String, Object?> toolCall(String id) => {
    'type': 'assistant',
    'session_id': 's1',
    'parent_tool_use_id': null,
    'message': {
      'role': 'assistant',
      'content': [
        {
          'type': 'tool_use',
          'id': id,
          'name': 'Bash',
          'input': {'command': id},
        },
      ],
    },
  };

  Map<String, Object?> toolResult(
    String id, {
    bool isError = false,
    Map<String, Object?> extra = const {},
  }) => {
    'type': 'user',
    'session_id': 's1',
    'parent_tool_use_id': null,
    'message': {
      'role': 'user',
      'content': [
        {
          'type': 'tool_result',
          'tool_use_id': id,
          'is_error': isError,
          'content': isError ? 'exit 1' : 'ok',
          ...extra,
        },
      ],
    },
  };

  ChatTranscriptRow toolRow(String id) =>
      state().rows.singleWhere((r) => r.id == 'tool-$id');

  test(
    'explicit cancelled tool_result is interrupted while failures stay failed',
    () {
      chat.act('send', 'run');
      emit(toolCall('a'));
      emit(toolCall('b'));
      emit(toolResult('a', extra: {'status': 'cancelled'}));
      emit(toolResult('b', isError: true, extra: {'interrupted': true}));
      expect(toolRow('a').running, isFalse);
      expect(toolRow('a').interrupted, isTrue);
      expect(toolRow('a').failed, isFalse);
      expect(toolRow('b').running, isFalse);
      expect(toolRow('b').failed, isTrue);
      expect(toolRow('b').interrupted, isFalse);
    },
  );

  test('turn end interrupts dangling tools and keeps finished outcomes', () {
    chat.act('send', 'run');
    emit(toolCall('ok'));
    emit(toolCall('bad'));
    emit(toolCall('left'));
    emit(toolResult('ok'));
    emit(toolResult('bad', isError: true));
    expect(toolRow('left').running, isTrue);
    expect(toolRow('left').interrupted, isFalse);

    emit({
      'type': 'result',
      'subtype': 'success',
      'is_error': false,
      'session_id': 's1',
    });
    expect(toolRow('left').running, isFalse);
    expect(toolRow('left').interrupted, isTrue);
    expect(toolRow('left').failed, isFalse);
    expect(toolRow('ok').running, isFalse);
    expect(toolRow('ok').interrupted, isFalse);
    expect(toolRow('ok').failed, isFalse);
    expect(toolRow('bad').running, isFalse);
    expect(toolRow('bad').failed, isTrue);
    expect(toolRow('bad').interrupted, isFalse);

    // A late re-emitted tool_use cannot look alive or clear the outcome.
    emit(toolCall('left'));
    expect(toolRow('left').running, isFalse);
    expect(toolRow('left').interrupted, isTrue);
    expect(toolRow('left').failed, isFalse);
  });

  test(
    'disconnect interrupts dangling tools and keeps finished ones',
    () async {
      chat.act('send', 'run');
      emit(toolCall('done'));
      emit(toolCall('open'));
      emit(toolResult('done'));
      expect(toolRow('open').running, isTrue);
      await events.close();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(toolRow('open').running, isFalse);
      expect(toolRow('open').interrupted, isTrue);
      expect(toolRow('open').failed, isFalse);
      expect(toolRow('done').running, isFalse);
      expect(toolRow('done').interrupted, isFalse);
      expect(toolRow('done').failed, isFalse);
    },
  );
}
