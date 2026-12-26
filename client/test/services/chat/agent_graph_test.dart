import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_task_board.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';

class _Agent extends Mock implements RpcChat {}

const _ready = ChatTranscriptSnapshot(controls: ChatControls(ready: true));

/// Idle worker pane. [outcome] is null for agents that predate turnOutcome.
_Agent _worker(String dir, {ValueNotifier<ChatTranscriptSnapshot>? state}) {
  final agent = _Agent();
  when(() => agent.transcript).thenReturn(state ?? ValueNotifier(_ready));
  when(() => agent.directory).thenReturn(dir);
  when(
    () => agent.dispatchConfirmed(
      any(),
      any(),
      requestId: any(named: 'requestId'),
    ),
  ).thenReturn(true);
  return agent;
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void _finish(ValueNotifier<ChatTranscriptSnapshot> state, String outcome) {
  state.value = const ChatTranscriptSnapshot(
    busy: true,
    controls: ChatControls(ready: true),
  );
  state.value = ChatTranscriptSnapshot(
    controls: ChatControls(ready: true, turnOutcome: outcome),
  );
}

void main() {
  late ValueNotifier<ChatTranscriptSnapshot> a, b, c;
  late _Agent wa, wb, wc;
  late AgentTaskBoard board;
  late AgentTaskGraph graph;

  setUp(() {
    a = ValueNotifier(_ready);
    b = ValueNotifier(_ready);
    c = ValueNotifier(_ready);
    wa = _worker('/wt/a', state: a);
    wb = _worker('/wt/b', state: b);
    wc = _worker('/wt/test', state: c);
    final chats = <String, RpcChat>{'a': wa, 'b': wb, 'c': wc};
    board = AgentTaskBoard((id) => chats[id]);
    graph = board.graphFor('work');
  });

  test('two parallel nodes gate one successor and record attempts', () async {
    final first = graph.add(title: 'dev a', prompt: 'do a', workerId: 'a')!;
    final second = graph.add(title: 'dev b', prompt: 'do b', workerId: 'b')!;
    final test = graph.add(
      title: 'test',
      prompt: 'verify',
      dependsOn: [first, second],
      workerId: 'c',
    )!;
    expect(graph.task(test)!.status, AgentNodeStatus.blocked);

    await graph.start();
    expect(graph.task(first)!.status, AgentNodeStatus.running);
    expect(graph.task(second)!.status, AgentNodeStatus.running);
    expect(graph.task(test)!.status, AgentNodeStatus.blocked);
    verify(
      () => wa.dispatchConfirmed(
        'send',
        'do a',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
    verifyNever(
      () => wc.dispatchConfirmed(
        'send',
        any(),
        requestId: any(named: 'requestId'),
      ),
    );

    _finish(a, 'completed');
    await _flush();
    expect(graph.task(first)!.status, AgentNodeStatus.completed);
    expect(
      graph.task(first)!.lastAttempt!.outcome,
      AgentAttemptOutcome.completed,
    );
    expect(graph.task(first)!.lastAttempt!.worktree, '/wt/a');
    // One dependency still outstanding, so the successor stays blocked.
    expect(graph.task(test)!.status, AgentNodeStatus.blocked);

    _finish(b, 'completed');
    await _flush();
    expect(graph.task(test)!.status, AgentNodeStatus.running);
    verify(
      () => wc.dispatchConfirmed(
        'send',
        'verify',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);

    _finish(c, 'completed');
    await _flush();
    expect(graph.task(test)!.status, AgentNodeStatus.completed);
    expect(graph.toJson()['workspaceId'], 'work');
    expect((graph.toJson()['tasks'] as List), hasLength(3));
  });

  test('concurrency limit and a single worker serialize work', () async {
    graph.setConcurrency(1);
    final first = graph.add(title: 'a', prompt: 'one', workerId: 'a')!;
    final second = graph.add(title: 'b', prompt: 'two', workerId: 'b')!;
    await graph.start();
    expect(graph.task(first)!.status, AgentNodeStatus.running);
    expect(graph.task(second)!.status, AgentNodeStatus.ready);
    _finish(a, 'completed');
    await _flush();
    expect(graph.task(second)!.status, AgentNodeStatus.running);

    graph.setConcurrency(2);
    final third = graph.add(title: 'c', prompt: 'three', workerId: 'a')!;
    final fourth = graph.add(title: 'd', prompt: 'four', workerId: 'a')!;
    await _flush();
    expect(graph.task(third)!.status, AgentNodeStatus.running);
    // One pane cannot take two prompts at once, even with a free slot.
    expect(graph.task(fourth)!.status, AgentNodeStatus.ready);
    _finish(b, 'completed');
    await _flush();
    expect(graph.task(fourth)!.status, AgentNodeStatus.ready);
    _finish(a, 'completed');
    await _flush();
    expect(graph.task(fourth)!.status, AgentNodeStatus.running);
  });

  test('failure blocks successors and only the failed node reruns', () async {
    final first = graph.add(title: 'dev', prompt: 'dev', workerId: 'a')!;
    final next = graph.add(
      title: 'test',
      prompt: 'test',
      dependsOn: [first],
      workerId: 'c',
    )!;
    await graph.start();
    a.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true),
    );
    a.value = const ChatTranscriptSnapshot(
      controls: ChatControls(
        ready: true,
        failed: true,
        error: 'boom',
        turnOutcome: 'failed',
      ),
    );
    await _flush();
    expect(graph.task(first)!.status, AgentNodeStatus.failed);
    expect(graph.task(first)!.lastAttempt!.detail, 'boom');
    expect(graph.task(next)!.status, AgentNodeStatus.blocked);
    verifyNever(
      () => wc.dispatchConfirmed(
        'send',
        any(),
        requestId: any(named: 'requestId'),
      ),
    );

    expect(graph.retry(first), isTrue);
    await _flush();
    expect(graph.task(first)!.status, AgentNodeStatus.ready);
    a.value = _ready; // Reconnected workers may accept a retry.
    await _flush();
    expect(graph.task(first)!.status, AgentNodeStatus.running);
    expect(graph.task(first)!.attempts, hasLength(2));

    _finish(a, 'completed');
    await _flush();
    expect(graph.task(next)!.status, AgentNodeStatus.running);
    verify(
      () => wa.dispatchConfirmed(
        'send',
        'dev',
        requestId: any(named: 'requestId'),
      ),
    ).called(2);
    verify(
      () => wc.dispatchConfirmed(
        'send',
        'test',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
  });

  test('cancelled and unconfirmed turns never release successors', () async {
    final first = graph.add(title: 'dev', prompt: 'dev', workerId: 'a')!;
    final next = graph.add(
      title: 'test',
      prompt: 'test',
      dependsOn: [first],
      workerId: 'c',
    )!;
    await graph.start();
    _finish(a, 'cancelled');
    await _flush();
    expect(
      graph.task(first)!.lastAttempt!.outcome,
      AgentAttemptOutcome.cancelled,
    );
    expect(graph.task(next)!.status, AgentNodeStatus.blocked);

    graph.cancel(next);
    expect(graph.task(next)!.status, AgentNodeStatus.cancelled);
    expect(graph.remove(first), isFalse);
    expect(graph.remove(next), isTrue);
    expect(graph.remove(first), isTrue);
  });

  test('legacy agents fall back to controls error', () async {
    final first = graph.add(title: 'dev', prompt: 'dev', workerId: 'a')!;
    await graph.start();
    a.value = const ChatTranscriptSnapshot(
      controls: ChatControls(ready: true, error: '501 unused', failed: true),
    );
    await _flush();
    expect(graph.task(first)!.status, AgentNodeStatus.failed);
    expect(graph.retry(first), isTrue);
    await _flush();
    a.value = _ready;
    await _flush();
    expect(graph.task(first)!.status, AgentNodeStatus.running);
    a.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true),
    );
    a.value = _ready;
    await _flush();
    expect(graph.task(first)!.status, AgentNodeStatus.completed);
  });

  test(
    'unaccepted dispatch fails the attempt, release detaches listeners',
    () async {
      final pending = Completer<bool>();
      final delayed = _Agent();
      final state = ValueNotifier(_ready);
      when(() => delayed.transcript).thenReturn(state);
      when(() => delayed.directory).thenReturn('/wt/d');
      when(
        () => delayed.dispatchConfirmed(
          any(),
          any(),
          requestId: any(named: 'requestId'),
        ),
      ).thenAnswer((_) => pending.future);
      final local = AgentTaskBoard(
        (id) => id == 'd' ? delayed : null,
      ).graphFor('other');
      final task = local.add(title: 'dev', prompt: 'go', workerId: 'd')!;
      unawaited(local.start());
      await _flush();
      expect(local.task(task)!.status, AgentNodeStatus.running);
      local.release();
      await _flush();
      expect(local.task(task)!.status, AgentNodeStatus.failed);
      expect(
        local.task(task)!.lastAttempt!.outcome,
        AgentAttemptOutcome.unconfirmed,
      );
      expect(local.task(task)!.lastAttempt!.detail, 'released');
      pending.complete(false);
      await _flush();
      expect(local.task(task)!.status, AgentNodeStatus.failed);
    },
  );

  test('graphs are isolated per workspace and reject cycles', () async {
    final other = board.graphFor('other');
    expect(identical(graph, other), isFalse);
    final first = graph.add(title: 'a', prompt: 'p', workerId: 'a')!;
    expect(graph.add(title: 'b', prompt: 'p', dependsOn: ['missing']), isNull);
    expect(graph.add(title: ' ', prompt: 'p'), isNull);
    expect(graph.setDependencies(first, [first]), isFalse);
    expect(other.tasks, isEmpty);
    expect(board.graphJson('work')!['tasks'], hasLength(1));
    expect(board.graphJson('other')!['tasks'], isEmpty);
    expect(board.graphJson('unknown'), isNull);
  });

  test('scheduled runs read the turn outcome and built-in prechecks', () async {
    final state = ValueNotifier(_ready);
    final worker = _worker('/wt/s', state: state);
    final scheduled = AgentTaskBoard((id) => id == 's' ? worker : null);
    expect(scheduled.schedule({'s': worker}, 'nightly', 30), {'s'});
    final job = scheduled.scheduleFor('s')!;

    await scheduled.runScheduledNow('s');
    expect(job.history.first.status, AgentRunStatus.running);
    // A stale error on an otherwise completed turn must not fail the run.
    state.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true, error: 'old notice'),
    );
    _finish(state, 'completed');
    expect(job.history.first.status, AgentRunStatus.completed);

    scheduled.setPrecheck('s', AgentPrecheck.skipWhenUnchanged);
    await scheduled.runScheduledNow('s');
    expect(job.history.first.status, AgentRunStatus.skipped);
    expect(job.history, hasLength(2));

    state.value = const ChatTranscriptSnapshot(
      controls: ChatControls(ready: true),
      rows: [
        ChatTranscriptRow(
          id: 'u2',
          kind: ChatTranscriptRowKind.user,
          text: 'new input',
        ),
      ],
    );
    await scheduled.runScheduledNow('s');
    expect(job.history.first.status, AgentRunStatus.running);
    _finish(state, 'cancelled');
    expect(job.history.first.status, AgentRunStatus.failed);
    expect(job.history.first.detail, 'cancelled');

    scheduled.setPrecheck('s', AgentPrecheck.pauseOnFailure);
    await scheduled.runScheduledNow('s');
    expect(job.paused, isTrue);
    expect(job.history, hasLength(3));
    job.cancel();
  });
}
