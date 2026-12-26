import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_workspace_diff_dialog.dart';

class _DialogGraph extends AgentTaskGraph {
  _DialogGraph() : super(workspaceId: 'work', lookup: _noChat);

  static RpcChat? _noChat(String id) => null;

  bool readAllowed = true;
  AgentWorkspaceDiff? result;
  Object? error;
  Completer<AgentWorkspaceDiff?>? pending;
  final readCalls = <(String, AgentWorkspaceDiffKind, String)>[];

  @override
  bool canReadWorkspaceDiff(String id, AgentWorkspaceReport expected) =>
      readAllowed && identical(task(id)?.report, expected);

  @override
  Future<AgentWorkspaceDiff?> readWorkspaceDiff(
    String id,
    AgentWorkspaceReport expected,
    AgentWorkspaceDiffKind kind,
    String path,
  ) {
    readCalls.add((id, kind, path));
    final failure = error;
    if (failure != null) return Future.error(failure);
    final waiting = pending;
    if (waiting != null) return waiting.future;
    return Future.value(result);
  }
}

const _report = AgentWorkspaceReport(
  sourceHead: 'abcdef1234567890',
  head: '1234567890abcdef',
  committed: ['lib/a.dart'],
  pending: ['lib/b.dart'],
  truncated: false,
  sourceDirty: false,
  merge: AgentMergeState.fastForward,
);

const _otherReport = AgentWorkspaceReport(
  sourceHead: '9999999999999999',
  head: '1234567890abcdef',
  committed: ['lib/a.dart'],
  pending: [],
  truncated: false,
  sourceDirty: false,
  merge: AgentMergeState.fastForward,
);

const _patch =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '@@ -1,2 +1,2 @@\n'
    ' context\n'
    '-old line\n'
    '+new line\n';

({_DialogGraph graph, AgentGraphTask task}) _setup({bool readAllowed = true}) {
  final graph = _DialogGraph()..readAllowed = readAllowed;
  final id = graph.add(title: 'dev', prompt: 'do the work', workerId: 'p1')!;
  final task = graph.task(id)!..report = _report;
  return (graph: graph, task: task);
}

Widget _host(
  _DialogGraph graph,
  AgentGraphTask task, {
  AgentWorkspaceDiffKind kind = AgentWorkspaceDiffKind.committed,
  String path = 'lib/a.dart',
  AgentWorkspaceReport expected = _report,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: Builder(
      builder: (context) => TpButton(
        onPressed: () => showAgentWorkspaceDiffDialog(
          context: context,
          graph: graph,
          taskId: task.id,
          expected: expected,
          kind: kind,
          path: path,
        ),
        child: const Text('open diff'),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open diff'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets('loads once on demand and renders the parsed diff', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph.pending = Completer<AgentWorkspaceDiff?>();
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    expect(graph.readCalls, isEmpty);

    await _open(tester);
    expect(find.text('Read-only file diff'), findsOneWidget);
    expect(find.text('lib/a.dart'), findsOneWidget);
    expect(find.text('Loading diff…'), findsOneWidget);
    expect(graph.readCalls, [
      (task.id, AgentWorkspaceDiffKind.committed, 'lib/a.dart'),
    ]);

    graph.pending!.complete(const AgentWorkspaceDiff(patch: _patch));
    await tester.pumpAndSettle();
    expect(find.text('context'), findsOneWidget);
    expect(find.text('old line'), findsOneWidget);
    expect(find.text('new line'), findsOneWidget);
    expect(graph.readCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the failure state when no diff is available', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(
      find.text('This file cannot be previewed (untracked or sensitive file).'),
      findsOneWidget,
    );
    expect(find.text('Loading diff…'), findsNothing);
    expect(graph.readCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the failure state when the read throws', (tester) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph.error = StateError('boom');
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be previewed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('never reads when the graph no longer allows reading', (
    tester,
  ) async {
    final (:graph, :task) = _setup(readAllowed: false);
    addTearDown(graph.dispose);
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(graph.readCalls, isEmpty);
    expect(find.textContaining('cannot be previewed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows binary, truncated and empty states', (tester) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);

    graph.result = const AgentWorkspaceDiff(patch: '', binary: true);
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Binary file — no text diff available.'), findsOneWidget);
    expect(find.text('old line'), findsNothing);

    // Remove the route so the next fixture opens a fresh dialog.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    graph.result = const AgentWorkspaceDiff(patch: _patch, truncated: true);
    await tester.pumpWidget(_host(graph, task, path: 'lib/b.dart'));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(
      find.text('Diff truncated — only the beginning is shown.'),
      findsOneWidget,
    );
    expect(find.text('new line'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    graph.result = const AgentWorkspaceDiff(patch: '');
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(find.text('No textual changes to show.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hints the base points and short IDs per category', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph.result = const AgentWorkspaceDiff(patch: _patch);

    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Base commit → task commit'), findsOneWidget);
    expect(find.text('Base commit'), findsOneWidget);
    expect(find.text('Task commit'), findsOneWidget);
    expect(find.text('abcdef12'), findsOneWidget);
    expect(find.text('12345678'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(
        graph,
        task,
        kind: AgentWorkspaceDiffKind.pending,
        path: 'lib/b.dart',
      ),
    );
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(
      find.text('Task HEAD → current tracked file content'),
      findsOneWidget,
    );
    expect(find.text('Task HEAD'), findsOneWidget);
    expect(find.text('12345678'), findsOneWidget);
    expect(find.text('abcdef12'), findsNothing);
    expect(find.text('lib/b.dart'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(graph, task, kind: AgentWorkspaceDiffKind.conflict),
    );
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Target commit → task commit (conflict preview, not the merged result)',
      ),
      findsOneWidget,
    );
    expect(find.text('Target commit'), findsOneWidget);
    expect(find.text('Task commit'), findsOneWidget);
    expect(find.text('abcdef12'), findsOneWidget);
    expect(find.text('12345678'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drops a stale report and ignores the late diff', (tester) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph.pending = Completer<AgentWorkspaceDiff?>();
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    expect(find.text('Loading diff…'), findsOneWidget);

    task.report = _otherReport;
    graph.notifyListeners();
    await tester.pump();
    expect(
      find.text('The workspace report changed. Reopen the diff.'),
      findsOneWidget,
    );
    expect(find.text('Loading diff…'), findsNothing);

    graph.pending!.complete(const AgentWorkspaceDiff(patch: _patch));
    await tester.pumpAndSettle();
    expect(
      find.text('The workspace report changed. Reopen the diff.'),
      findsOneWidget,
    );
    expect(find.text('new line'), findsNothing);
    expect(graph.readCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('ignores a diff arriving after the dialog closed', (
    tester,
  ) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph.pending = Completer<AgentWorkspaceDiff?>();
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);
    expect(find.text('Read-only file diff'), findsOneWidget);

    await tester.tap(find.widgetWithText(TpButton, 'Close'));
    await tester.pumpAndSettle();
    expect(find.text('Read-only file diff'), findsNothing);

    graph.pending!.complete(const AgentWorkspaceDiff(patch: _patch));
    await tester.pumpAndSettle();
    expect(find.text('new line'), findsNothing);
    expect(graph.readCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('notifications and rebuilds do not read twice', (tester) async {
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph.pending = Completer<AgentWorkspaceDiff?>();
    await tester.pumpWidget(_host(graph, task));
    await tester.pumpAndSettle();
    await _open(tester);

    graph.notifyListeners();
    graph.notifyListeners();
    await tester.pump();
    expect(find.text('Loading diff…'), findsOneWidget);
    expect(graph.readCalls, hasLength(1));

    graph.pending!.complete(const AgentWorkspaceDiff(patch: _patch));
    await tester.pumpAndSettle();
    graph.notifyListeners();
    await tester.pump();
    expect(graph.readCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a narrow dialog with long paths', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final (:graph, :task) = _setup();
    addTearDown(graph.dispose);
    graph.result = const AgentWorkspaceDiff(patch: _patch);
    await tester.pumpWidget(
      _host(
        graph,
        task,
        kind: AgentWorkspaceDiffKind.conflict,
        path: 'lib/a/very/long/path/that/keeps/wrapping/on/narrow/screens.dart',
      ),
    );
    await tester.pumpAndSettle();
    await _open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Read-only file diff'), findsOneWidget);
    expect(find.text('new line'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
