import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/agent_workspace_ops.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';

class _Pi extends Mock implements RpcChat {}

const tree = AgentWorkspace(
  source: '/repo',
  directory: '/checkout',
  branch: 'work',
  targetBranch: 'main',
  base: 'base',
);
AgentWorkspaceReport snapshot({bool dirty = false}) => AgentWorkspaceReport(
  sourceHead: 'a' * 40,
  head: 'b' * 40,
  committed: const ['README'],
  pending: const [],
  truncated: false,
  sourceDirty: dirty,
  merge: AgentMergeState.fastForward,
);

class _Ops implements AgentWorkspaceOps, AgentWorkspaceDiffOps {
  int diffReads = 0;
  Completer<void>? diffGate;
  bool? validAtEnd;
  @override
  Future<AgentWorkspaceDiff?> readDiff(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    AgentWorkspaceDiffKind kind,
    String path, {
    required bool Function() active,
  }) async {
    diffReads++;
    await diffGate?.future;
    validAtEnd = active();
    return const AgentWorkspaceDiff(patch: 'diff content');
  }

  int creations = 0, launches = 0, reads = 0, merges = 0;
  bool failLaunch = false, active = true, dirty = false, valid = true;
  Completer<void>? creationGate, mergeGate;
  @override
  bool canCreate(String group, String pane) =>
      active && group == 'g' && pane == 'source';
  @override
  bool idle(String group, AgentWorkspace tree) => active;
  @override
  bool matches(String group, String pane, AgentWorkspace tree) =>
      valid && group == 'g' && pane == 'target';
  @override
  Future<AgentWorkspace> create(String group, String pane) async {
    creations++;
    await creationGate?.future;
    return tree;
  }

  @override
  Future<String?> open(String group, String pane, AgentWorkspace tree) async {
    launches++;
    return failLaunch ? null : 'target';
  }

  @override
  Future<AgentWorkspaceReport> inspect(AgentWorkspace tree) async {
    reads++;
    return snapshot(dirty: dirty);
  }

  @override
  Future<void> merge(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    bool Function() current,
  ) async {
    await mergeGate?.future;
    if (!current()) throw StateError('cancelled');
    merges++;
  }
}

void main() {
  late _Ops ops;
  late AgentTaskGraph graph;
  late ValueNotifier<ChatTranscriptSnapshot> state;
  late String id;
  late List<String> prompts;
  setUp(() {
    ops = _Ops();
    prompts = [];
    final pi = _Pi();
    state = ValueNotifier(
      const ChatTranscriptSnapshot(controls: ChatControls(ready: true)),
    );
    when(() => pi.transcript).thenReturn(state);
    when(() => pi.directory).thenReturn(tree.directory);
    when(
      () => pi.dispatchConfirmed(
        'send',
        any(),
        requestId: any(named: 'requestId'),
      ),
    ).thenAnswer((call) {
      prompts.add(call.positionalArguments[1] as String);
      state.value = const ChatTranscriptSnapshot(
        busy: true,
        controls: ChatControls(ready: true),
      );
      return true;
    });
    graph = AgentTaskGraph(
      workspaceId: 'g',
      lookup: (pane) => pane == 'target' ? pi : null,
      workspaceOps: ops,
    );
    id = graph.add(title: 'task', prompt: 'do it', workerId: 'source')!;
  });
  tearDown(() {
    graph.dispose();
    state.dispose();
  });
  Future<void> settle() async {
    expect(await graph.isolate(id), isTrue);
    await graph.start();
    await Future<void>.delayed(Duration.zero);
    expect(prompts, ['do it']);
    expect(graph.canMerge(id), isFalse);
    state.value = const ChatTranscriptSnapshot(
      controls: ChatControls(ready: true, turnOutcome: 'completed'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(graph.task(id)!.status, AgentNodeStatus.completed);
    graph.pause();
  }

  test(
    'concurrent creation and launch failure never dispatch into the source pane',
    () async {
      ops
        ..creationGate = Completer<void>()
        ..failLaunch = true;
      final first = graph.isolate(id);
      expect(await graph.isolate(id), isFalse);
      expect(graph.remove(id), isFalse);
      await graph.start();
      expect(graph.stopped, isTrue);
      graph.cancel(id);
      ops.creationGate!.complete();
      expect(await first, isFalse);
      expect(graph.task(id)!.workspace, tree);
      expect(graph.task(id)!.workerId, isNull);
      expect(graph.task(id)!.workspaceError, isTrue);
      expect(prompts, isEmpty);
      ops.failLaunch = false;
      expect(await graph.isolate(id), isTrue);
      expect(ops.creations, 1);
      expect(ops.launches, 2);
      expect(graph.canIsolate(id), isFalse);
      graph.assign(id, 'source');
      expect(graph.task(id)!.workerId, 'target');
      expect(ops.reads, 1); // Revalidate the existing tree before reopening.
    },
  );
  test('review only opens a file in the exact report category', () async {
    await settle();
    final report = graph.task(id)!.report!;
    expect(graph.canReadWorkspaceDiff(id, report), isTrue);
    expect(graph.canReadWorkspaceDiff(id, snapshot()), isFalse);
    expect(
      await graph.readWorkspaceDiff(
        id,
        report,
        AgentWorkspaceDiffKind.pending,
        'README',
      ),
      isNull,
    );
    expect(
      await graph.readWorkspaceDiff(
        id,
        report,
        AgentWorkspaceDiffKind.committed,
        'other',
      ),
      isNull,
    );
    final result = await graph.readWorkspaceDiff(
      id,
      report,
      AgentWorkspaceDiffKind.committed,
      'README',
    );
    expect(result?.patch, 'diff content');
    expect(ops.diffReads, 1);
    expect(ops.merges, 0);
    expect(graph.task(id)!.report, same(report));
  });

  test(
    'refreshing a report invalidates the outstanding diff without blocking the graph',
    () async {
      await settle();
      final report = graph.task(id)!.report!;
      ops.diffGate = Completer<void>();
      final result = graph.readWorkspaceDiff(
        id,
        report,
        AgentWorkspaceDiffKind.committed,
        'README',
      );
      expect(await graph.inspectWorkspace(id), isTrue);
      ops.diffGate!.complete();
      expect(await result, isNull);
      expect(ops.validAtEnd, isFalse);
      expect(graph.canReadWorkspaceDiff(id, report), isFalse);
      expect(graph.canReadWorkspaceDiff(id, graph.task(id)!.report!), isTrue);
    },
  );

  test('closing the source mid-create cannot launch a replacement', () async {
    ops.creationGate = Completer<void>();
    final first = graph.isolate(id);
    ops.active = false;
    ops.creationGate!.complete();
    expect(await first, isFalse);
    expect(ops.launches, 0);
    expect(graph.task(id)!.workspaceError, isTrue);
  });
  test(
    'completion inspects once, refreshed or dirty reports cannot be approved',
    () async {
      await settle();
      final prior = graph.task(id)!.report!;
      expect(ops.reads, 1);
      expect(graph.canMerge(id), isTrue);
      ops.dirty = true;
      await graph.inspectWorkspace(id);
      expect(graph.canMerge(id), isFalse);
      ops.dirty = false;
      await graph.inspectWorkspace(id);
      expect(await graph.mergeWorkspace(id, prior), isFalse);
      expect(ops.merges, 0);
      final current = graph.task(id)!.report!;
      ops.mergeGate = Completer<void>();
      final pending = graph.mergeWorkspace(id, current);
      expect(await graph.mergeWorkspace(id, current), isFalse);
      await graph.start();
      expect(graph.stopped, isTrue);
      ops.mergeGate!.complete();
      expect(await pending, isTrue);
      expect(ops.merges, 1);
      expect(await graph.mergeWorkspace(id, current), isFalse);
    },
  );
  test(
    'a new active turn during preflight invalidates the operation',
    () async {
      await settle();
      ops.mergeGate = Completer<void>();
      final check = graph.mergeWorkspace(id, graph.task(id)!.report!);
      ops.active = false;
      ops.mergeGate!.complete();
      expect(await check, isFalse);
      expect(ops.merges, 0);
      expect(graph.task(id)!.workspaceError, isTrue);
    },
  );
}
