import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_workflow.dart';
import 'package:teampilot/services/chat/pi_tool_progress.dart';

class _Clock {
  _Clock(this.ms);
  int ms;
  DateTime now() => DateTime.fromMillisecondsSinceEpoch(ms);
}

List<ChatWorkflowAgent> _agents(PiToolProgress progress) =>
    progress.workflow?.agents ?? const [];

ChatWorkflowAgent _one(PiToolProgress progress) => _agents(progress).single;

String _dump(PiToolProgress progress) =>
    jsonEncode(progress.workflow?.toJson() ?? const {});

Map<String, Object?> _start(String callId, String toolName, {Object? args}) => {
  'type': 'tool_execution_start',
  'toolCallId': callId,
  'toolName': toolName,
  if (args != null) 'args': args,
};

Map<String, Object?> _update(
  String callId,
  String toolName, {
  Object? details,
  String content = 'raw tool output',
}) => {
  'type': 'tool_execution_update',
  'toolCallId': callId,
  'toolName': toolName,
  'partialResult': {
    'content': [
      {'type': 'text', 'text': content},
    ],
    if (details != null) 'details': details,
  },
};

Map<String, Object?> _end(
  String callId,
  String toolName, {
  Object? details,
  bool isError = false,
  int? durationMs,
}) => {
  'type': 'tool_execution_end',
  'toolCallId': callId,
  'toolName': toolName,
  'result': {
    'content': [
      {'type': 'text', 'text': 'raw tool output'},
    ],
    if (details != null) 'details': details,
  },
  'isError': isError,
  if (durationMs != null) 'durationMs': durationMs,
};

Map<String, Object?> _resultMessage(
  String callId,
  String toolName, {
  Object? details,
  bool isError = false,
  Map<String, Object?>? usage,
}) => {
  'type': 'message_end',
  'message': {
    'role': 'toolResult',
    'toolCallId': callId,
    'toolName': toolName,
    'content': [
      {'type': 'text', 'text': 'raw tool output'},
    ],
    if (details != null) 'details': details,
    'isError': isError,
    if (usage != null) 'usage': usage,
  },
};

void main() {
  test('a plain tool shows its name and status, never its arguments', () {
    final progress = PiToolProgress();
    expect(progress.workflow, isNull);

    final changed = progress.onRecord(
      _start(
        'call_1',
        'bash',
        args: {
          'command': 'cat /etc/shadow',
          'env': {'API_KEY': 'sk-live-secret'},
        },
      ),
    );

    expect(changed, isTrue);
    final agent = _one(progress);
    expect(agent.id, 'call_1');
    expect(agent.toolUseId, 'call_1');
    expect(agent.title, 'bash');
    // A plain tool is never labelled as an agent type.
    expect(agent.type, isEmpty);
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(agent.steps, isEmpty);
    expect(agent.summary, isEmpty);
    expect(agent.lastTool, isEmpty);

    final dumped = _dump(progress);
    expect(dumped, isNot(contains('/etc/shadow')));
    expect(dumped, isNot(contains('sk-live-secret')));
    expect(dumped, isNot(contains('API_KEY')));
    expect(dumped, isNot(contains('command')));
    // `toJson` keeps toolUseId only when it differs from the id.
    expect(dumped, isNot(contains('toolUseId')));
  });

  test('a replayed start frame does not republish', () {
    final progress = PiToolProgress();
    final frame = _start('call_1', 'read', args: {'path': 'a.dart'});
    expect(progress.onRecord(frame), isTrue);
    expect(progress.onRecord(frame), isFalse);
  });

  test('end and the toolResult message fold into one row', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_1', 'bash'));

    expect(progress.onRecord(_end('call_1', 'bash', durationMs: 1200)), isTrue);
    final finished = _one(progress);
    expect(finished.phase, ChatWorkflowPhase.completed);
    expect(finished.usage?.durationMs, 1200);

    // Pi sends both channels for the same call: the duplicate must be quiet.
    expect(
      progress.onRecord(
        _resultMessage('call_1', 'bash', usage: {'totalTokens': 42}),
      ),
      isFalse,
    );
    expect(_one(progress).phase, ChatWorkflowPhase.completed);
    expect(_agents(progress), hasLength(1));
  });

  test('a toolResult message finishes a call whose start was never seen', () {
    final progress = PiToolProgress();
    expect(
      progress.onRecord(
        _resultMessage(
          'call_9',
          'grep',
          usage: {'totalTokens': 7, 'durationMs': 30},
        ),
      ),
      isTrue,
    );
    final agent = _one(progress);
    expect(agent.title, 'grep');
    expect(agent.phase, ChatWorkflowPhase.completed);
    expect(
      agent.usage,
      const ChatWorkflowUsage(totalTokens: 7, durationMs: 30),
    );
  });

  test('isError on either channel is a failure, and never flips back', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_1', 'bash'));
    expect(progress.onRecord(_end('call_1', 'bash', isError: true)), isTrue);
    expect(_one(progress).phase, ChatWorkflowPhase.failed);

    // First terminal outcome wins; a later success frame cannot rewrite it.
    expect(progress.onRecord(_resultMessage('call_1', 'bash')), isFalse);
    expect(_one(progress).phase, ChatWorkflowPhase.failed);

    progress.onRecord(_start('call_2', 'bash'));
    expect(
      progress.onRecord(_resultMessage('call_2', 'bash', isError: true)),
      isTrue,
    );
    expect(_agents(progress).last.phase, ChatWorkflowPhase.failed);
  });

  test('concurrent calls stay separate rows keyed by toolCallId', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_a', 'read'));
    progress.onRecord(_start('call_b', 'bash'));
    progress.onRecord(
      _start(
        'call_c',
        'multi_tool_use.parallel',
        args: {
          'tool_uses': [
            {
              'recipient_name': 'functions.grep',
              'parameters': {'pattern': 'x'},
            },
          ],
        },
      ),
    );

    expect(_agents(progress).map((a) => a.id), [
      'call_a',
      'call_b',
      'call_c#0',
    ]);
    expect(progress.workflow!.running, 3);

    progress.onRecord(_update('call_b', 'bash'));
    progress.onRecord(_end('call_a', 'read'));
    progress.onRecord(_end('call_c', 'multi_tool_use.parallel', isError: true));

    final agents = _agents(progress);
    expect(agents.first.phase, ChatWorkflowPhase.completed);
    expect(agents[1].phase, ChatWorkflowPhase.running);
    expect(agents.last.phase, ChatWorkflowPhase.failed);
    expect(progress.workflow!.active, isTrue);
  });

  test('a partial result keeps a call running and echoes no output', () {
    final progress = PiToolProgress();
    expect(
      progress.onRecord(
        _update('call_1', 'bash', content: 'FAIL src/secret.test.ts'),
      ),
      isTrue,
    );

    var agent = _one(progress);
    expect(agent.title, 'bash');
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(agent.summary, isEmpty);
    expect(agent.steps, isEmpty);
    expect(_dump(progress), isNot(contains('FAIL src/secret.test.ts')));

    // The same partial result repeated is not a new frame.
    expect(progress.onRecord(_update('call_1', 'bash')), isFalse);

    // A tool that already reported work stays quiet on further progress: no
    // title and no status moved, so there is nothing to republish.
    progress.onRecord(_start('call_2', 'bash', args: {'command': 'npm test'}));
    expect(progress.onRecord(_update('call_2', 'bash')), isFalse);
    agent = _agents(progress).last;
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(_dump(progress), isNot(contains('npm test')));
  });

  test('multi_tool_use.parallel expands into one row per parallel tool', () {
    final progress = PiToolProgress();
    final args = {
      'tool_uses': [
        {
          'recipient_name': 'functions.bash',
          'parameters': {'command': 'curl http://internal'},
        },
        {
          'recipient_name': 'functions.read',
          'parameters': {'path': 'lib/secret.dart'},
        },
      ],
    };
    expect(
      progress.onRecord(
        _start('call_p', 'multi_tool_use.parallel', args: args),
      ),
      isTrue,
    );

    var agents = _agents(progress);
    expect(agents.map((a) => a.id), ['call_p#0', 'call_p#1']);
    expect(agents.map((a) => a.title), ['bash', 'read']);
    // The wrapper itself is plumbing, and its children are tools, not agents.
    expect(agents.every((a) => a.type.isEmpty), isTrue);
    expect(agents.every((a) => a.toolUseId == 'call_p'), isTrue);
    expect(_dump(progress), isNot(contains('http://internal')));
    expect(_dump(progress), isNot(contains('lib/secret.dart')));

    // Replayed args on update do not duplicate the children.
    progress.onRecord(_start('call_p', 'multi_tool_use.parallel', args: args));
    expect(_agents(progress), hasLength(2));

    expect(
      progress.onRecord(_end('call_p', 'multi_tool_use.parallel')),
      isTrue,
    );
    agents = _agents(progress);
    expect(agents.every((a) => a.phase == ChatWorkflowPhase.completed), isTrue);
  });

  test('a parallel wrapper that fails fails every child', () {
    final progress = PiToolProgress();
    progress.onRecord(
      _start(
        'call_p',
        'multi_tool_use.parallel',
        args: {
          'tool_uses': [
            {
              'recipient_name': 'bash',
              'parameters': {'command': 'ls'},
            },
            {
              'recipient_name': 'read',
              'parameters': {'path': 'a'},
            },
          ],
        },
      ),
    );
    progress.onRecord(
      _end('call_p', 'multi_tool_use.parallel', isError: true, durationMs: 500),
    );

    final agents = _agents(progress);
    expect(agents, hasLength(2));
    expect(agents.every((a) => a.phase == ChatWorkflowPhase.failed), isTrue);
    expect(agents.every((a) => a.usage?.durationMs == 500), isTrue);
  });

  test('pi-subagents-shaped details.results opens one row per agent', () {
    final progress = PiToolProgress();
    progress.onRecord(
      _start('call_s', 'subagent', args: {'prompt': 'audit the diff'}),
    );
    // While the batch runs, the wrapper's own row is gone: only its agents
    // are shown.
    progress.onRecord(
      _update(
        'call_s',
        'subagent',
        details: {
          'results': [
            {
              'id': 'a1',
              'agent': 'code-reviewer',
              'description': 'review the diff',
              'status': 'running',
              'usage': {'totalTokens': 120},
            },
            {
              'id': 'a2',
              'agent': 'tester',
              'description': 'run the suite',
              'status': 'pending',
            },
          ],
        },
      ),
    );

    var agents = _agents(progress);
    expect(agents.map((a) => a.id), ['call_s#a1', 'call_s#a2']);
    expect(agents.map((a) => a.title), ['review the diff', 'run the suite']);
    expect(agents.map((a) => a.type), ['code-reviewer', 'tester']);
    expect(agents.first.phase, ChatWorkflowPhase.running);
    expect(agents.first.usage?.totalTokens, 120);
    expect(agents.last.phase, ChatWorkflowPhase.starting);

    // The end frame repeats the same ids: no new rows, statuses update.
    expect(
      progress.onRecord(
        _end(
          'call_s',
          'subagent',
          durationMs: 1500,
          details: {
            'results': [
              {
                'id': 'a1',
                'agent': 'code-reviewer',
                'description': 'review the diff',
                'status': 'completed',
                'durationMs': 900,
              },
              {
                'id': 'a2',
                'agent': 'tester',
                'description': 'run the suite',
                'status': 'failed',
                'error': 'suite crashed',
              },
            ],
          },
        ),
      ),
      isTrue,
    );

    agents = _agents(progress);
    expect(agents, hasLength(2));
    expect(agents.first.phase, ChatWorkflowPhase.completed);
    expect(agents.first.usage?.durationMs, 900);
    expect(agents.last.phase, ChatWorkflowPhase.failed);
    // The agent's own duration wins over the wrapper's.
    expect(agents.last.usage?.durationMs, 1500);
    // Entry error text is status evidence only, never a summary.
    expect(agents.last.summary, isEmpty);
    expect(_dump(progress), isNot(contains('suite crashed')));
  });

  test('a generic tool details.results is not turned into subagents', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_w', 'web_search', args: {'query': 'pi'}));
    progress.onRecord(
      _end(
        'call_w',
        'web_search',
        details: {
          'results': [
            {'title': 'first hit', 'url': 'https://example.invalid/1'},
            {'title': 'second hit', 'url': 'https://example.invalid/2'},
          ],
        },
      ),
    );

    final agent = _one(progress);
    expect(agent.id, 'call_w');
    expect(agent.title, 'web_search');
    expect(agent.type, isEmpty);
    expect(agent.phase, ChatWorkflowPhase.completed);
  });

  test('details.results with an agent marker is expanded for any tool', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_d', 'delegate'));
    progress.onRecord(
      _end(
        'call_d',
        'delegate',
        details: {
          'results': [
            {
              'agentName': 'explorer',
              'description': 'find the callers',
              'status': 'completed',
            },
          ],
        },
      ),
    );

    final agent = _one(progress);
    expect(agent.id, 'call_d#0');
    expect(agent.title, 'find the callers');
    expect(agent.type, 'explorer');
    expect(agent.phase, ChatWorkflowPhase.completed);
  });

  test('a long turn stays bounded and evicted calls cannot resurrect', () {
    final progress = PiToolProgress();
    for (var i = 0; i < 12; i++) {
      final id = 'call_$i';
      progress.onRecord(_start(id, 'read'));
      progress.onRecord(_end(id, 'read'));
    }

    var agents = _agents(progress);
    expect(agents, hasLength(ChatWorkflowBounds.agents));
    expect(agents.first.id, 'call_4');
    expect(agents.last.id, 'call_11');

    // A late frame for an evicted call must not push a live row out.
    final dumped = _dump(progress);
    expect(progress.onRecord(_end('call_0', 'read')), isFalse);
    expect(progress.onRecord(_update('call_0', 'read')), isFalse);
    expect(_dump(progress), dumped);
  });

  test('finish stops unfinished tools and keeps finished ones', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_done', 'read'));
    progress.onRecord(_end('call_done', 'read'));
    progress.onRecord(
      _start(
        'call_live',
        'multi_tool_use.parallel',
        args: {
          'tool_uses': [
            {'recipient_name': 'bash'},
          ],
        },
      ),
    );
    expect(progress.workflow!.active, isTrue);

    progress.finish(aborted: true);

    final agents = _agents(progress);
    expect(agents.first.phase, ChatWorkflowPhase.completed);
    expect(agents.last.phase, ChatWorkflowPhase.stopped);
    expect(progress.workflow!.active, isFalse);

    // Nothing can finish after the turn is over.
    expect(
      progress.onRecord(_end('call_live', 'multi_tool_use.parallel')),
      isFalse,
    );
    expect(_agents(progress).last.phase, ChatWorkflowPhase.stopped);
  });

  test('finish without an abort is just as terminal', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_1', 'bash'));
    progress.finish();
    expect(_one(progress).phase, ChatWorkflowPhase.stopped);
  });

  test('clear drops dead state so a reconnect starts empty', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_1', 'bash'));
    progress.finish();
    expect(progress.workflow, isNotNull);

    progress.clear();
    expect(progress.workflow, isNull);

    // A reconnected process reusing the id starts from scratch.
    expect(progress.onRecord(_start('call_1', 'bash')), isTrue);
    final agent = _one(progress);
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(agent.usage, isNull);
  });

  test('a tool row stamps start while live and settle once', () {
    final clock = _Clock(1000);
    final progress = PiToolProgress(clock: clock.now);
    progress.onRecord(_start('call_1', 'bash'));
    var agent = _one(progress);
    expect(agent.startedAtMs, 1000);
    expect(agent.settledAtMs, isNull);

    clock.ms = 2000;
    expect(progress.onRecord(_update('call_1', 'bash')), isFalse);
    agent = _one(progress);
    expect(agent.phase, ChatWorkflowPhase.running);
    expect(agent.startedAtMs, 1000);
    expect(agent.settledAtMs, isNull);

    clock.ms = 4000;
    expect(progress.onRecord(_end('call_1', 'bash', durationMs: 3000)), isTrue);
    agent = _one(progress);
    expect(agent.startedAtMs, 1000);
    expect(agent.settledAtMs, 4000);

    // The toolResult message is the second channel for the same call: inert,
    // and it must not move the settle time.
    clock.ms = 9000;
    expect(progress.onRecord(_resultMessage('call_1', 'bash')), isFalse);
    agent = _one(progress);
    expect(agent.settledAtMs, 4000);
  });

  test('parallel batch children are stamped individually', () {
    final clock = _Clock(100);
    final progress = PiToolProgress(clock: clock.now);
    progress.onRecord(
      _start(
        'call_p',
        'multi_tool_use.parallel',
        args: {
          'tool_uses': [
            {
              'recipient_name': 'bash',
              'parameters': {'command': 'ls'},
            },
            {
              'recipient_name': 'read',
              'parameters': {'path': 'a'},
            },
          ],
        },
      ),
    );
    var agents = _agents(progress);
    expect(agents.map((a) => a.startedAtMs), [100, 100]);
    expect(agents.every((a) => a.settledAtMs == null), isTrue);

    clock.ms = 250;
    progress.onRecord(_end('call_p', 'multi_tool_use.parallel', isError: true));
    agents = _agents(progress);
    expect(agents.map((a) => a.phase), [
      ChatWorkflowPhase.failed,
      ChatWorkflowPhase.failed,
    ]);
    expect(agents.map((a) => a.startedAtMs), [100, 100]);
    expect(agents.map((a) => a.settledAtMs), [250, 250]);
  });

  test('a results child stamps the moment its row was opened', () {
    final clock = _Clock(10);
    final progress = PiToolProgress(clock: clock.now);
    progress.onRecord(
      _start('call_s', 'subagent', args: {'prompt': 'audit the diff'}),
    );
    clock.ms = 60;
    progress.onRecord(
      _update(
        'call_s',
        'subagent',
        details: {
          'results': [
            {'id': 'a1', 'description': 'review', 'status': 'running'},
            {'id': 'a2', 'description': 'test', 'status': 'pending'},
          ],
        },
      ),
    );
    var agents = _agents(progress);
    expect(agents.map((a) => a.id), ['call_s#a1', 'call_s#a2']);
    expect(agents.map((a) => a.startedAtMs), [60, 60]);
    expect(agents.every((a) => a.settledAtMs == null), isTrue);

    clock.ms = 90;
    progress.onRecord(
      _update(
        'call_s',
        'subagent',
        details: {
          'results': [
            {'id': 'a1', 'description': 'review', 'status': 'completed'},
            {'id': 'a2', 'description': 'test', 'status': 'pending'},
          ],
        },
      ),
    );
    agents = _agents(progress);
    expect(agents.first.phase, ChatWorkflowPhase.completed);
    expect(agents.first.settledAtMs, 90);
    expect(agents.last.phase, ChatWorkflowPhase.starting);
    expect(agents.last.settledAtMs, isNull);
  });

  test('finish stamps only the rows still working', () {
    final clock = _Clock(500);
    final progress = PiToolProgress(clock: clock.now);
    progress.onRecord(_start('call_done', 'bash'));
    clock.ms = 600;
    progress.onRecord(_end('call_done', 'bash'));
    progress.onRecord(_start('call_live', 'read'));

    clock.ms = 900;
    progress.finish();
    final agents = _agents(progress);
    expect(agents.map((a) => a.id), ['call_done', 'call_live']);
    expect(agents.map((a) => a.phase), [
      ChatWorkflowPhase.completed,
      ChatWorkflowPhase.stopped,
    ]);
    expect(agents.map((a) => a.startedAtMs), [500, 600]);
    expect(agents.map((a) => a.settledAtMs), [600, 900]);

    // A second finish at a later time cannot move a settle time.
    clock.ms = 1500;
    progress.finish();
    expect(_agents(progress).map((a) => a.settledAtMs), [600, 900]);
  });

  test('timestamps survive serialization', () {
    final clock = _Clock(70);
    final progress = PiToolProgress(clock: clock.now);
    progress.onRecord(_start('call_1', 'bash'));
    clock.ms = 130;
    progress.onRecord(_end('call_1', 'bash', durationMs: 60));
    final state = progress.workflow!;
    final restored = ChatWorkflowState.fromJson(state.toJson())!;
    expect(restored, state);
    expect(restored.agents.single.startedAtMs, 70);
    expect(restored.agents.single.settledAtMs, 130);
  });

  test('unrelated and malformed frames are ignored', () {
    final progress = PiToolProgress();
    expect(progress.onRecord({'type': 'agent_start'}), isFalse);
    expect(
      progress.onRecord({'type': 'agent_settled', 'aborted': false}),
      isFalse,
    );
    expect(progress.onRecord({'type': 'message_update'}), isFalse);
    expect(
      progress.onRecord({
        'type': 'message_end',
        'message': {'role': 'assistant', 'content': 'hi'},
      }),
      isFalse,
    );
    expect(progress.onRecord({'type': 'tool_execution_start'}), isFalse);
    expect(progress.onRecord({'type': 'tool_execution_end'}), isFalse);
    expect(
      progress.onRecord({
        'type': 'message_end',
        'message': {'role': 'toolResult'},
      }),
      isFalse,
    );
    expect(progress.workflow, isNull);
  });

  test('titles are clipped and the aggregate survives serialization', () {
    final progress = PiToolProgress();
    final long = 'a' * 400;
    progress.onRecord(
      _start('call_1', 'subagent', args: {'description': long}),
    );
    final agent = _one(progress);
    expect(agent.title.length, ChatWorkflowBounds.title);
    expect(agent.title.endsWith('…'), isTrue);

    final restored = ChatWorkflowState.fromJson(jsonDecode(_dump(progress)))!;
    expect(restored.agents, hasLength(1));
    expect(restored.agents.single.id, agent.id);
    expect(restored.agents.single.title, agent.title);
    expect(restored.agents.single.phase, agent.phase);
  });

  test('mixed, repeated and late IDs retain separate subagent results', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('s', 'subagent'));
    void frame(List<String> ids, {String? failed}) {
      progress.onRecord(
        _update(
          's',
          'subagent',
          details: {
            'results': [
              for (final id in ids)
                {
                  if (id.isNotEmpty) 'id': id,
                  'agent': 'reviewer',
                  'status': id == failed ? 'failed' : 'running',
                },
            ],
          },
        ),
      );
    }

    frame(['a', '', 'a']);
    final original = _agents(progress).map((a) => a.id).toList();
    expect(original.toSet(), hasLength(3));
    frame(['a', 'b', 'a']);
    frame(['b', 'a', 'a'], failed: 'b');
    expect(_agents(progress).map((a) => a.id), original);
    expect(
      _agents(
        progress,
      ).singleWhere((a) => a.phase == ChatWorkflowPhase.failed).id,
      original[1],
    );
  });

  test('details.results entries keep their rows when ids appear later', () {
    final progress = PiToolProgress();
    progress.onRecord(
      _start('call_s', 'subagent', args: {'prompt': 'audit the diff'}),
    );
    progress.onRecord(
      _update(
        'call_s',
        'subagent',
        details: {
          'results': [
            {
              'agent': 'code-reviewer',
              'description': 'review the diff',
              'status': 'running',
            },
            {
              'agent': 'tester',
              'description': 'run the suite',
              'status': 'pending',
            },
          ],
        },
      ),
    );
    expect(_agents(progress).map((a) => a.id), ['call_s#0', 'call_s#1']);

    // The same two agents now carry ids: still two rows, in place.
    progress.onRecord(
      _end(
        'call_s',
        'subagent',
        details: {
          'results': [
            {'id': 'a1', 'agent': 'code-reviewer', 'status': 'completed'},
            {'id': 'a2', 'agent': 'tester', 'status': 'completed'},
          ],
        },
      ),
    );
    final agents = _agents(progress);
    expect(agents.map((a) => a.id), ['call_s#0', 'call_s#1']);
    expect(agents.map((a) => a.type), ['code-reviewer', 'tester']);
    expect(agents.every((a) => a.phase == ChatWorkflowPhase.completed), isTrue);
  });

  test('details.results entries that lose their id keep their row', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_t', 'subagent'));
    progress.onRecord(
      _update(
        'call_t',
        'subagent',
        details: {
          'results': [
            {'id': 'a1', 'description': 'review', 'status': 'running'},
            {'id': 'a2', 'description': 'test', 'status': 'running'},
          ],
        },
      ),
    );
    progress.onRecord(
      _end(
        'call_t',
        'subagent',
        details: {
          'results': [
            {'description': 'review', 'status': 'completed'},
            {'description': 'test', 'status': 'completed'},
          ],
        },
      ),
    );
    final agents = _agents(progress);
    expect(agents.map((a) => a.id), ['call_t#a1', 'call_t#a2']);
    expect(agents.every((a) => a.phase == ChatWorkflowPhase.completed), isTrue);
  });

  test('an explicit abort status stops a tool result', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_1', 'bash'));
    expect(
      progress.onRecord(
        _end('call_1', 'bash', details: {'status': 'aborted'}, durationMs: 400),
      ),
      isTrue,
    );
    final agent = _one(progress);
    expect(agent.phase, ChatWorkflowPhase.stopped);
    expect(agent.usage?.durationMs, 400);

    progress.onRecord(_start('call_2', 'bash'));
    progress.onRecord(
      _resultMessage('call_2', 'bash', details: {'aborted': true}),
    );
    expect(_agents(progress).last.phase, ChatWorkflowPhase.stopped);
  });

  test('a reported error wins over an abort status', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_1', 'bash'));
    progress.onRecord(
      _end('call_1', 'bash', isError: true, details: {'status': 'aborted'}),
    );
    expect(_one(progress).phase, ChatWorkflowPhase.failed);
  });

  test('a completed or failed row is never relabelled stopped', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_1', 'bash'));
    progress.onRecord(_end('call_1', 'bash'));
    progress.onRecord(_start('call_2', 'bash'));
    progress.onRecord(_end('call_2', 'bash', isError: true));
    progress.finish(aborted: true);

    final agents = _agents(progress);
    expect(agents.first.phase, ChatWorkflowPhase.completed);
    expect(agents.last.phase, ChatWorkflowPhase.failed);
    expect(progress.workflow!.active, isFalse);
  });

  test('an interrupted subagent stops instead of completing', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_s', 'subagent'));
    progress.onRecord(
      _end(
        'call_s',
        'subagent',
        details: {
          'results': [
            {
              'id': 'a1',
              'agent': 'reviewer',
              'aborted': true,
              'isError': false,
            },
            {'id': 'a2', 'agent': 'tester', 'status': 'completed'},
          ],
        },
      ),
    );
    final agents = _agents(progress);
    expect(agents.first.phase, ChatWorkflowPhase.stopped);
    expect(agents.last.phase, ChatWorkflowPhase.completed);
  });

  test('a subagent that already finished keeps its outcome on abort', () {
    final progress = PiToolProgress();
    progress.onRecord(_start('call_s', 'subagent'));
    progress.onRecord(
      _update(
        'call_s',
        'subagent',
        details: {
          'results': [
            {'id': 'a1', 'agent': 'reviewer', 'status': 'completed'},
            {'id': 'a2', 'agent': 'tester', 'status': 'failed'},
          ],
        },
      ),
    );
    progress.finish(aborted: true);
    final agents = _agents(progress);
    expect(agents.first.phase, ChatWorkflowPhase.completed);
    expect(agents.last.phase, ChatWorkflowPhase.failed);
  });
}
