import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_assignment.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';

class _Agent extends Mock implements RpcChat {}

class _RunningGraph extends AgentTaskGraph {
  _RunningGraph(Map<String, RpcChat> chats)
    : super(workspaceId: 'work', lookup: (id) => chats[id]);
  @override
  bool get running => true;
}

class _ActiveGraph extends AgentTaskGraph {
  _ActiveGraph(Map<String, RpcChat> chats)
    : super(workspaceId: 'work', lookup: (id) => chats[id]);
  @override
  bool get stopped => false;
}

class _MutatingGraph extends AgentTaskGraph {
  _MutatingGraph(Map<String, RpcChat> chats)
    : super(workspaceId: 'work', lookup: (id) => chats[id]);
  @override
  bool get workspaceMutation => true;
}

const _ready = ChatTranscriptSnapshot(controls: ChatControls(ready: true));

_Agent _chat([ValueNotifier<ChatTranscriptSnapshot>? state]) {
  final notifier = state ?? ValueNotifier(_ready);
  final chat = _Agent();
  when(() => chat.transcript).thenReturn(notifier);
  when(() => chat.directory).thenReturn('/work');
  return chat;
}

AgentTaskGraph _graph(Map<String, RpcChat> chats) =>
    AgentTaskGraph(workspaceId: 'work', lookup: (id) => chats[id]);

void main() {
  test('filters panes to ready idle available native chats', () {
    final states = <String, ChatTranscriptSnapshot>{
      'ready': _ready,
      'busy': const ChatTranscriptSnapshot(
        busy: true,
        controls: ChatControls(ready: true),
      ),
      'dialog': const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true, dialog: {'kind': 'permission'}),
      ),
      'outbox': const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true, outbox: ['later']),
      ),
      'sending': const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true, outbox: ['x'], outboxSending: true),
      ),
      'steer': const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true, pendingSteers: 1),
      ),
      'follow': const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true, pendingFollowUps: 1),
      ),
      'unavailable': const ChatTranscriptSnapshot(
        unavailable: ChatTranscriptUnavailable.readFailed,
        controls: ChatControls(ready: true),
      ),
      'starting': const ChatTranscriptSnapshot(
        controls: ChatControls(ready: false),
      ),
      'failed': const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true, failed: true),
      ),
      'noControls': const ChatTranscriptSnapshot(),
    };
    final chats = <String, RpcChat>{
      for (final entry in states.entries)
        entry.key: _chat(ValueNotifier(entry.value)),
    };
    chats['replaced'] = _chat();
    final replacement = _chat();
    final graph = AgentTaskGraph(
      workspaceId: 'work',
      lookup: (id) => id == 'replaced' ? replacement : chats[id],
    );
    final panes = agentGraphAssignmentPanes(graph, chats);
    expect([for (final pane in panes) pane.id], ['ready']);
    expect(identical(panes.single.chat, chats['ready']), isTrue);
    expect(panes.single.state, _ready);
  });

  test('skips bound, attempted, settled and worktree tasks', () {
    final chats = {'p1': _chat()};
    final graph = _graph(chats);
    final free = graph.add(title: 'Free', prompt: 'do')!;
    graph.add(title: 'Bound', prompt: 'do', workerId: 'p1');
    final attempted = graph.add(title: 'Attempted', prompt: 'do')!;
    graph
        .task(attempted)!
        .attempts
        .add(AgentAttempt(number: 1, workerId: 'p1', worktree: null));
    final completed = graph.add(title: 'Completed', prompt: 'do')!;
    graph.task(completed)!.status = AgentNodeStatus.completed;
    final cancelled = graph.add(title: 'Cancelled', prompt: 'do')!;
    graph.task(cancelled)!.status = AgentNodeStatus.cancelled;
    final failed = graph.add(title: 'Failed', prompt: 'do')!;
    graph.task(failed)!.status = AgentNodeStatus.failed;
    final worktree = graph.add(title: 'Worktree', prompt: 'do')!;
    graph.task(worktree)!.workspace = const AgentWorkspace(
      source: '/src',
      directory: '/wt',
      branch: 'b',
      base: 'main',
      targetBranch: 'main',
    );
    final isolated = graph.add(title: 'Isolated', prompt: 'do')!;
    graph.task(isolated)!.isolationSource = 'p1';
    final busy = graph.add(title: 'Busy', prompt: 'do')!;
    graph.task(busy)!.workspaceBusy = true;
    final creating = graph.add(title: 'Creating', prompt: 'do')!;
    graph.task(creating)!.creatingWorkspace = true;
    final broken = graph.add(title: 'Broken', prompt: 'do')!;
    graph.task(broken)!.workspaceError = true;
    expect(
      [for (final task in agentGraphAssignmentTasks(graph)) task.id],
      [free],
    );
    expect(agentGraphAssignmentAvailable(graph), isFalse);
    graph.task(creating)!.creatingWorkspace = false;
    expect(agentGraphAssignmentAvailable(graph), isTrue);
  });

  test('assigns layer by layer round-robin in selected pane order', () {
    final chats = {'p1': _chat(), 'p2': _chat()};
    final graph = _graph(chats);
    final t1 = graph.add(title: 'T1', prompt: '1')!;
    final t2 = graph.add(title: 'T2', prompt: '2')!;
    final t3 = graph.add(title: 'T3', prompt: '3', dependsOn: [t1])!;
    final t4 = graph.add(title: 'T4', prompt: '4')!;
    final plan = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: chats,
      selectedPaneIds: ['p2', 'p1'],
    );
    expect(
      [for (final e in plan.entries) '${e.task.id}:${e.pane.id}'],
      ['$t1:p2', '$t2:p1', '$t4:p2', '$t3:p1'],
    );
    final reversed = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: chats,
      selectedPaneIds: ['p1', 'p2'],
    );
    expect(
      [for (final e in reversed.entries) '${e.task.id}:${e.pane.id}'],
      ['$t1:p1', '$t2:p2', '$t4:p1', '$t3:p2'],
    );
    final filtered = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: chats,
      selectedPaneIds: ['ghost', 'p2', 'p2'],
    );
    expect([for (final pane in filtered.selectedPanes) pane.id], ['p2']);
    expect(filtered.entries.every((e) => e.pane.id == 'p2'), isTrue);
  });

  test('apply assigns panes without running, retrying or approving', () async {
    final chats = {'p1': _chat(), 'p2': _chat()};
    final graph = _graph(chats);
    final first = graph.add(
      title: 'First',
      prompt: 'one',
      requireApproval: true,
    )!;
    final second = graph.add(
      title: 'Second',
      prompt: 'two',
      dependsOn: [first],
    )!;
    final task = graph.task(first)!;
    task.approved = true;
    final ticket = task.approvalTicket;
    final selected = ['p1', 'p2'];
    final plan = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: chats,
      selectedPaneIds: selected,
    );
    expect(plan.entries, hasLength(2));
    var updates = 0;
    graph.addListener(() {
      updates++;
      expect(graph.tasks.map((t) => t.workerId), ['p1', 'p2']);
    });
    final applied = applyAgentGraphAssignmentPlan(
      plan: plan,
      graph: graph,
      chats: chats,
      selectedPaneIds: selected,
    );
    expect(applied, isTrue);
    expect(updates, 1);
    await Future<void>.delayed(Duration.zero);
    expect(task.workerId, 'p1');
    expect(graph.task(second)!.workerId, 'p2');
    expect(task.approved, isFalse);
    expect(task.approvalTicket, isNot(ticket));
    expect(graph.stopped, isTrue);
    expect(graph.running, isFalse);
    expect(task.status, AgentNodeStatus.ready);
    expect(graph.task(second)!.status, AgentNodeStatus.blocked);
    expect(task.attempts, isEmpty);
    for (final chat in chats.values) {
      verifyNever(
        () => chat.dispatch(any(), any(), requestId: any(named: 'requestId')),
      );
      verifyNever(
        () => chat.dispatchConfirmed(
          any(),
          any(),
          requestId: any(named: 'requestId'),
        ),
      );
    }
    expect(
      isAgentGraphAssignmentPlanCurrent(
        plan: plan,
        graph: graph,
        chats: chats,
        selectedPaneIds: selected,
      ),
      isFalse,
    );
  });

  test('is unavailable while running, active or mutating workspaces', () {
    final chats = {'p1': _chat()};
    for (final graph in <AgentTaskGraph>[
      _RunningGraph(chats),
      _ActiveGraph(chats),
      _MutatingGraph(chats),
    ]) {
      graph.add(title: 'Task', prompt: 'do');
      expect(agentGraphAssignmentAvailable(graph), isFalse);
      final plan = buildAgentGraphAssignmentPlan(
        graph: graph,
        chats: chats,
        selectedPaneIds: ['p1'],
      );
      expect(plan.isEmpty, isTrue);
    }
  });

  test('rejects stale previews on task and selection changes', () {
    final state = ValueNotifier(_ready);
    final chats = <String, RpcChat>{'p1': _chat(state)};
    final graph = _graph(chats);
    final task = graph.add(title: 'Task', prompt: 'do')!;
    final selected = ['p1'];
    final plan = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: chats,
      selectedPaneIds: selected,
    );
    bool current(List<String> selection) => isAgentGraphAssignmentPlanCurrent(
      plan: plan,
      graph: graph,
      chats: chats,
      selectedPaneIds: selection,
    );
    expect(current(selected), isTrue);
    expect(current(['p2']), isFalse);

    graph.add(title: 'New', prompt: 'do');
    expect(current(selected), isFalse);
    expect(
      applyAgentGraphAssignmentPlan(
        plan: plan,
        graph: graph,
        chats: chats,
        selectedPaneIds: selected,
      ),
      isFalse,
    );
    expect(graph.task(task)!.workerId, isNull);
  });

  test('rejects stale previews on dependency changes', () {
    final chats = {'p1': _chat()};
    final graph = _graph(chats);
    final first = graph.add(title: 'First', prompt: 'do')!;
    final second = graph.add(title: 'Second', prompt: 'do')!;
    final selected = ['p1'];
    final plan = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: chats,
      selectedPaneIds: selected,
    );
    expect(
      isAgentGraphAssignmentPlanCurrent(
        plan: plan,
        graph: graph,
        chats: chats,
        selectedPaneIds: selected,
      ),
      isTrue,
    );
    expect(graph.setDependencies(second, [first]), isTrue);
    expect(
      isAgentGraphAssignmentPlanCurrent(
        plan: plan,
        graph: graph,
        chats: chats,
        selectedPaneIds: selected,
      ),
      isFalse,
    );
    expect(
      applyAgentGraphAssignmentPlan(
        plan: plan,
        graph: graph,
        chats: chats,
        selectedPaneIds: selected,
      ),
      isFalse,
    );
    expect(graph.task(second)!.workerId, isNull);
  });

  test('rejects stale previews on pane state or instance changes', () {
    final state = ValueNotifier(_ready);
    final chat = _chat(state);
    final chats = <String, RpcChat>{'p1': chat};
    final graph = _graph(chats);
    final task = graph.add(title: 'Task', prompt: 'do')!;
    final selected = ['p1'];
    final plan = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: chats,
      selectedPaneIds: selected,
    );
    bool current() => isAgentGraphAssignmentPlanCurrent(
      plan: plan,
      graph: graph,
      chats: chats,
      selectedPaneIds: selected,
    );
    expect(current(), isTrue);
    state.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true),
    );
    expect(current(), isFalse);
    expect(
      applyAgentGraphAssignmentPlan(
        plan: plan,
        graph: graph,
        chats: chats,
        selectedPaneIds: selected,
      ),
      isFalse,
    );
    expect(graph.task(task)!.workerId, isNull);

    state.value = _ready;
    expect(current(), isTrue);
    chats['p1'] = _chat(ValueNotifier(_ready));
    expect(current(), isFalse);
  });

  test(
    'rejects previews once the graph is active or workspace blocked',
    () async {
      final chats = {'p1': _chat()};
      final graph = _graph(chats);
      final task = graph.add(title: 'Task', prompt: 'do')!;
      final selected = ['p1'];
      final plan = buildAgentGraphAssignmentPlan(
        graph: graph,
        chats: chats,
        selectedPaneIds: selected,
      );
      await graph.start();
      expect(
        isAgentGraphAssignmentPlanCurrent(
          plan: plan,
          graph: graph,
          chats: chats,
          selectedPaneIds: selected,
        ),
        isFalse,
      );
      expect(
        applyAgentGraphAssignmentPlan(
          plan: plan,
          graph: graph,
          chats: chats,
          selectedPaneIds: selected,
        ),
        isFalse,
      );
      expect(graph.task(task)!.workerId, isNull);
      graph.pause();
      expect(
        isAgentGraphAssignmentPlanCurrent(
          plan: plan,
          graph: graph,
          chats: chats,
          selectedPaneIds: selected,
        ),
        isTrue,
      );
      graph.task(task)!.workspace = const AgentWorkspace(
        source: '/src',
        directory: '/wt',
        branch: 'b',
        base: 'main',
        targetBranch: 'main',
      );
      expect(
        applyAgentGraphAssignmentPlan(
          plan: plan,
          graph: graph,
          chats: chats,
          selectedPaneIds: selected,
        ),
        isFalse,
      );
      expect(graph.task(task)!.workerId, isNull);
    },
  );
}
