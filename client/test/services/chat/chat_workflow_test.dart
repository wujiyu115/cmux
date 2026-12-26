import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

void main() {
  test('clip collapses whitespace and never splits a surrogate pair', () {
    expect(clipWorkflowText('  a\n b  ', 10), 'a b');
    expect(clipWorkflowText('abcdef', 6), 'abcdef');
    expect(clipWorkflowText('abcdef', 5), 'abcd…');
    final clipped = clipWorkflowText('😀' * 10, 5);
    expect(clipped.runes.length, 5);
    expect(clipped.endsWith('…'), isTrue);
    expect(clipWorkflowText('anything', 0), isEmpty);
  });

  test('counts are derived from the tasks, never from a fake total', () {
    const state = ChatWorkflowState(
      agents: [
        ChatWorkflowAgent(id: 'a', phase: ChatWorkflowPhase.starting),
        ChatWorkflowAgent(id: 'b', phase: ChatWorkflowPhase.running),
        ChatWorkflowAgent(id: 'c', phase: ChatWorkflowPhase.completed),
        ChatWorkflowAgent(id: 'd', phase: ChatWorkflowPhase.completed),
        ChatWorkflowAgent(id: 'e', phase: ChatWorkflowPhase.failed),
        ChatWorkflowAgent(id: 'f', phase: ChatWorkflowPhase.stopped),
      ],
    );
    expect(state.total, 6);
    expect(state.running, 2);
    expect(state.completed, 2);
    expect(state.failed, 1);
    expect(state.stopped, 1);
    expect(state.active, isTrue);
    expect(const ChatWorkflowState().isEmpty, isTrue);
    expect(const ChatWorkflowState().active, isFalse);
  });

  test('a workflow survives the controls round trip the phone uses', () {
    const workflow = ChatWorkflowState(
      agents: [
        ChatWorkflowAgent(
          id: 'toolu_task',
          title: 'Refactor the parser',
          type: 'Explore',
          phase: ChatWorkflowPhase.running,
          lastTool: 'Grep',
          usage: ChatWorkflowUsage(
            totalTokens: 1200,
            toolUses: 3,
            durationMs: 4200,
          ),
          steps: ['Read lib/main.dart', 'Grep parser'],
        ),
        ChatWorkflowAgent(
          id: 'tk-2',
          toolUseId: 'toolu_linked',
          phase: ChatWorkflowPhase.completed,
          summary: 'Found two call sites.',
        ),
      ],
    );
    final controls = ChatControls(files: true, ready: true, workflow: workflow);
    final json = controls.toJson();
    expect(json['workflow'], isA<Map<String, Object?>>());
    final back = ChatControls.fromJson(json);
    expect(back.workflow, workflow);
    expect(back.workflow!.running, 1);
    expect(back.workflow!.completed, 1);
  });

  test('timestamps round trip and stay absent when unknown', () {
    const workflow = ChatWorkflowState(
      agents: [
        ChatWorkflowAgent(
          id: 'live',
          phase: ChatWorkflowPhase.running,
          startedAtMs: 1700000000000,
        ),
        ChatWorkflowAgent(
          id: 'settled',
          phase: ChatWorkflowPhase.completed,
          startedAtMs: 1700000000000,
          settledAtMs: 1700000004500,
        ),
      ],
    );
    final agents = workflow.toJson()['agents']! as List;
    expect((agents.first as Map).containsKey('settledAtMs'), isFalse);
    expect((agents.first as Map)['startedAtMs'], 1700000000000);
    expect((agents.last as Map)['settledAtMs'], 1700000004500);

    final back = ChatWorkflowState.fromJson(workflow.toJson())!;
    expect(back, workflow);
    expect(back.agents.first.startedAtMs, 1700000000000);
    expect(back.agents.first.settledAtMs, isNull);
    expect(back.agents.last.settledAtMs, 1700000004500);

    // A payload from before these fields existed parses to null, not 0.
    final legacy = ChatWorkflowState.fromJson({
      'agents': [
        {'id': 'legacy', 'phase': 'completed'},
      ],
    })!;
    expect(legacy.agents.single.startedAtMs, isNull);
    expect(legacy.agents.single.settledAtMs, isNull);
    expect(
      legacy.agents.single,
      const ChatWorkflowAgent(id: 'legacy', phase: ChatWorkflowPhase.completed),
    );

    // The millis take part in equality and hashCode.
    expect(
      const ChatWorkflowAgent(id: 'a', startedAtMs: 1),
      isNot(const ChatWorkflowAgent(id: 'a', startedAtMs: 2)),
    );
    expect(
      const ChatWorkflowAgent(id: 'a', settledAtMs: 1),
      isNot(const ChatWorkflowAgent(id: 'a', settledAtMs: 2)),
    );
    expect(
      const ChatWorkflowAgent(id: 'a', startedAtMs: 1, settledAtMs: 2).hashCode,
      const ChatWorkflowAgent(id: 'a', startedAtMs: 1, settledAtMs: 2).hashCode,
    );
  });

  test('controls without a workflow keep the payload unchanged', () {
    final json = const ChatControls(files: true).toJson();
    expect(json.containsKey('workflow'), isFalse);
    expect(ChatControls.fromJson(json).workflow, isNull);
  });

  test('parsing bounds the workflow a phone accepts', () {
    final agents = [
      for (var i = 0; i < 12; i++)
        {
          'id': 't$i',
          'phase': 'completed',
          'steps': [for (var s = 0; s < 9; s++) 'step $s'],
          'summary': 'x' * 400,
        },
    ];
    final state = ChatWorkflowState.fromJson({'agents': agents});
    expect(state, isNotNull);
    expect(state!.agents.length, ChatWorkflowBounds.agents);
    expect(state.agents.first.id, 't4');
    expect(state.agents.last.id, 't11');
    expect(state.agents.last.steps.length, ChatWorkflowBounds.steps);
    expect(state.agents.last.steps.first, 'step 3');
    expect(
      state.agents.last.summary.length,
      lessThanOrEqualTo(ChatWorkflowBounds.summary),
    );
    expect(ChatWorkflowState.fromJson({'agents': const []}), isNull);
    expect(ChatWorkflowState.fromJson('nope'), isNull);
  });
}
