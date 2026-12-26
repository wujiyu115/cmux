import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_workspace_card.dart';

class _CardGraph extends AgentTaskGraph {
  _CardGraph() : super(workspaceId: 'work', lookup: _noChat);

  static RpcChat? _noChat(String id) => null;

  bool isolateAllowed = true;
  bool mergeAllowed = false;
  bool readAllowed = false;
  AgentWorkspaceDiff? diffResult;
  Completer<AgentWorkspaceDiff?>? pendingRead;
  final isolateCalls = <String>[];
  final inspectCalls = <String>[];
  final mergeCalls = <(String, AgentWorkspaceReport)>[];
  final canReadCalls = <(String, AgentWorkspaceReport)>[];
  final readCalls = <(String, AgentWorkspaceDiffKind, String)>[];

  @override
  bool canIsolate(String id) => isolateAllowed;

  @override
  bool canMerge(String id) => mergeAllowed;

  @override
  Future<bool> isolate(String id) async {
    isolateCalls.add(id);
    return true;
  }

  @override
  Future<bool> inspectWorkspace(String id) async {
    inspectCalls.add(id);
    return true;
  }

  @override
  Future<bool> mergeWorkspace(String id, AgentWorkspaceReport expected) async {
    mergeCalls.add((id, expected));
    return true;
  }

  @override
  bool canReadWorkspaceDiff(String id, AgentWorkspaceReport expected) {
    canReadCalls.add((id, expected));
    return readAllowed && identical(task(id)?.report, expected);
  }

  @override
  Future<AgentWorkspaceDiff?> readWorkspaceDiff(
    String id,
    AgentWorkspaceReport expected,
    AgentWorkspaceDiffKind kind,
    String path,
  ) {
    readCalls.add((id, kind, path));
    final pending = pendingRead;
    if (pending != null) return pending.future;
    return Future.value(diffResult);
  }
}

const _workspace = AgentWorkspace(
  source: '/repo',
  directory: '/wt/t1',
  branch: 'agent/t1',
  base: 'base1234',
  targetBranch: 'main',
);

const _report = AgentWorkspaceReport(
  sourceHead: 'abcdef1234567890',
  head: '1234567890abcdef',
  committed: ['lib/a.dart'],
  pending: ['lib/b.dart'],
  truncated: true,
  sourceDirty: true,
  merge: AgentMergeState.fastForward,
);

const _cleanReport = AgentWorkspaceReport(
  sourceHead: 'abcdef1234567890',
  head: '1234567890abcdef',
  committed: ['lib/a.dart'],
  pending: [],
  truncated: false,
  sourceDirty: false,
  merge: AgentMergeState.fastForward,
);

({_CardGraph graph, AgentGraphTask task}) _setup({
  bool isolateAllowed = true,
  bool mergeAllowed = false,
}) {
  final graph = _CardGraph()
    ..isolateAllowed = isolateAllowed
    ..mergeAllowed = mergeAllowed;
  final id = graph.add(title: 'dev', prompt: 'do the work', workerId: 'p1')!;
  return (graph: graph, task: graph.task(id)!);
}

Widget _app(AgentTaskGraph graph, AgentGraphTask task) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AgentWorkspaceCard(graph: graph, task: task),
    ),
  ),
);

TpButton _button(WidgetTester tester, String label) =>
    tester.widget<TpButton>(find.widgetWithText(TpButton, label));

void main() {
  testWidgets('hides the entry when the task cannot be isolated yet', (
    tester,
  ) async {
    final (:graph, :task) = _setup(isolateAllowed: false);
    addTearDown(graph.dispose);
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();
    expect(find.text('Isolated worktree'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('creates, disables while busy, and retries after failure', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();
    expect(find.text('Isolated worktree'), findsOneWidget);
    expect(find.textContaining('committed HEAD only'), findsOneWidget);
    expect(find.textContaining('keeps the original pane'), findsOneWidget);
    expect(find.textContaining('keeps the new worktree'), findsOneWidget);

    await tester.tap(find.text('Create worktree and Pi pane'));
    await tester.pumpAndSettle();
    expect(graph.isolateCalls, [task.id]);

    task
      ..workspaceBusy = true
      ..workspaceError = false;
    graph.notifyListeners();
    await tester.pump();
    expect(find.text('Working…'), findsOneWidget);
    expect(_button(tester, 'Create worktree and Pi pane').onPressed, isNull);

    task
      ..workspaceBusy = false
      ..workspaceError = true;
    graph.notifyListeners();
    await tester.pump();
    expect(find.text('Worktree operation failed.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(graph.isolateCalls, [task.id, task.id]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows branch, path, files, conflicts, truncation and dirty hint',
    (tester) async {
      final (:graph, :task) = _setup();
      addTearDown(graph.dispose);
      task
        ..workspace = _workspace
        ..report = const AgentWorkspaceReport(
          sourceHead: 'abcdef1234567890',
          head: '1234567890abcdef',
          committed: ['lib/a.dart'],
          pending: ['lib/b.dart'],
          truncated: true,
          sourceDirty: true,
          merge: AgentMergeState.conflict,
          conflicts: ['lib/c.dart'],
        )
        ..workspaceBusy = true;
      await tester.pumpWidget(_app(graph, task));
      await tester.pumpAndSettle();

      expect(find.text('agent/t1'), findsOneWidget);
      expect(find.text('/wt/t1'), findsOneWidget);
      expect(find.text('Target branch'), findsOneWidget);
      expect(find.text('main'), findsOneWidget);
      expect(find.text('Committed files'), findsOneWidget);
      expect(find.text('lib/a.dart'), findsOneWidget);
      expect(find.text('Uncommitted files'), findsOneWidget);
      expect(find.text('lib/b.dart'), findsOneWidget);
      expect(find.text('Conflicts'), findsOneWidget);
      expect(find.text('lib/c.dart'), findsOneWidget);
      expect(find.text('File list truncated.'), findsOneWidget);
      expect(find.textContaining('Uncommitted changes remain'), findsOneWidget);
      expect(find.text('Working…'), findsOneWidget);
      expect(_button(tester, 'Refresh preflight').onPressed, isNull);
      expect(_button(tester, 'Fast-forward target branch').onPressed, isNull);
      expect(tester.takeException(), isNull);

      task.workspaceBusy = false;
      graph.notifyListeners();
      await tester.pump();
      await tester.tap(find.text('Refresh preflight'));
      await tester.pumpAndSettle();
      expect(graph.inspectCalls, [task.id]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('only allows preflight when merge is not available', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    task
      ..workspace = _workspace
      ..report = _report;
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('only available when the graph is paused'),
      findsOneWidget,
    );
    expect(_button(tester, 'Fast-forward target branch').onPressed, isNull);
    expect(_button(tester, 'Refresh preflight').onPressed, isNotNull);
    await tester.tap(find.text('Refresh preflight'));
    await tester.pumpAndSettle();
    expect(graph.inspectCalls, [task.id]);
    expect(graph.mergeCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('requires explicit confirmation before fast-forward', (
    tester,
  ) async {
    final (:graph, :task) = _setup(mergeAllowed: true);
    addTearDown(graph.dispose);
    task
      ..workspace = _workspace
      ..report = _cleanReport;
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fast-forward target branch'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm fast-forward'), findsOneWidget);
    expect(find.text('main'), findsNWidgets(2));
    expect(find.text('abcdef12'), findsOneWidget);
    expect(find.text('12345678'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm fast-forward'), findsNothing);
    expect(graph.mergeCalls, isEmpty);

    await tester.tap(find.text('Fast-forward target branch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fast-forward'));
    await tester.pumpAndSettle();
    expect(graph.mergeCalls, hasLength(1));
    expect(graph.mergeCalls.single.$1, task.id);
    expect(graph.mergeCalls.single.$2, same(_cleanReport));
    expect(tester.takeException(), isNull);
  });

  testWidgets('drops a stale confirmation when the report changes', (
    tester,
  ) async {
    final (:graph, :task) = _setup(mergeAllowed: true);
    addTearDown(graph.dispose);
    task
      ..workspace = _workspace
      ..report = _cleanReport;
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fast-forward target branch'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm fast-forward'), findsOneWidget);

    task.report = const AgentWorkspaceReport(
      sourceHead: 'abcdef1234567890',
      head: '9999999999999999',
      committed: ['lib/a.dart'],
      pending: [],
      truncated: false,
      sourceDirty: false,
      merge: AgentMergeState.fastForward,
    );
    graph.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Confirm fast-forward'), findsNothing);
    expect(graph.mergeCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only offers file entries when diffs are readable', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    task
      ..workspace = _workspace
      ..report = _report;
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();
    expect(find.text('lib/a.dart'), findsOneWidget);
    expect(find.widgetWithText(TpButton, 'lib/a.dart'), findsNothing);
    expect(find.textContaining('preview its read-only diff'), findsNothing);

    graph.readAllowed = true;
    graph.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TpButton, 'lib/a.dart'), findsOneWidget);
    expect(find.widgetWithText(TpButton, 'lib/b.dart'), findsOneWidget);
    expect(find.textContaining('preview its read-only diff'), findsOneWidget);
    expect(graph.readCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reads a file diff on demand and ignores repeated taps', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph
      ..readAllowed = true
      ..pendingRead = Completer<AgentWorkspaceDiff?>();
    task
      ..workspace = _workspace
      ..report = _report;
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TpButton, 'lib/b.dart'));
    await tester.tap(
      find.widgetWithText(TpButton, 'lib/b.dart'),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(graph.readCalls, [
      (task.id, AgentWorkspaceDiffKind.pending, 'lib/b.dart'),
    ]);
    expect(graph.canReadCalls.every((c) => identical(c.$2, _report)), isTrue);
    expect(find.text('Read-only file diff'), findsOneWidget);
    expect(find.text('Loading diff…'), findsOneWidget);
    expect(graph.inspectCalls, isEmpty);
    expect(graph.mergeCalls, isEmpty);

    graph.pendingRead!.complete(
      const AgentWorkspaceDiff(
        patch:
            'diff --git a/lib/b.dart b/lib/b.dart\n'
            '@@ -1,1 +1,1 @@\n'
            '-old line\n'
            '+new line\n',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('old line'), findsOneWidget);
    expect(find.text('new line'), findsOneWidget);
    expect(graph.readCalls, hasLength(1));

    await tester.tap(find.widgetWithText(TpButton, 'Close'));
    await tester.pumpAndSettle();
    expect(find.text('Read-only file diff'), findsNothing);
    expect(graph.mergeCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits narrow screens including long paths and files', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (:graph, :task) = _setup(mergeAllowed: true);
    addTearDown(graph.dispose);
    task
      ..workspace = const AgentWorkspace(
        source: '/repo',
        directory:
            '/very/long/workspace/root/with/many/segments/worktrees/agent-task-1',
        branch: 'agent/a-very-long-branch-name-for-narrow-screens',
        base: 'base1234',
        targetBranch: 'main',
      )
      ..report = const AgentWorkspaceReport(
        sourceHead: 'abcdef1234567890',
        head: '1234567890abcdef',
        committed: [
          'lib/a/very/long/path/that/keeps/wrapping/on/narrow/screens.dart',
        ],
        pending: ['lib/b.dart'],
        truncated: false,
        sourceDirty: false,
        merge: AgentMergeState.fastForward,
      );
    await tester.pumpWidget(_app(graph, task));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fast-forward target branch'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm fast-forward'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
