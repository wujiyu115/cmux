import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_graph_timeline.dart';

AgentGraphTask _task(
  String id,
  String title, {
  List<String> deps = const [],
  AgentNodeStatus status = AgentNodeStatus.blocked,
}) => AgentGraphTask(
  id: id,
  title: title,
  prompt: 'secret prompt for $id',
  dependsOn: deps,
)..status = status;

AgentAttempt _attempt(
  int number,
  DateTime startedAt, {
  Duration? elapsed,
  AgentAttemptOutcome outcome = AgentAttemptOutcome.completed,
  String? detail,
}) {
  final attempt =
      AgentAttempt(
          number: number,
          workerId: 'pane-1',
          worktree: '/wt/secret-path',
          startedAt: startedAt,
        )
        ..outcome = outcome
        ..detail = detail;
  if (elapsed != null) attempt.finishedAt = startedAt.add(elapsed);
  return attempt;
}

Widget _app(
  List<AgentGraphTask> tasks, {
  bool expanded = false,
  AgentGraphTimelineLimits limits = const AgentGraphTimelineLimits(),
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AgentGraphTimelineSection(
        tasks: tasks,
        limits: limits,
        initiallyExpanded: expanded,
      ),
    ),
  ),
);

void _surface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

List<List<String>> _layerIds(AgentGraphTimelineSnapshot snapshot) => [
  for (final layer in snapshot.layers)
    [for (final task in layer.tasks) task.id],
];

void main() {
  testWidgets('stays collapsed until expanded, then groups parallel layers', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1400));
    final tasks = [
      _task('t1', 'Collect notes', status: AgentNodeStatus.completed),
      _task('t2', 'Scan diff', status: AgentNodeStatus.completed),
      _task(
        't3',
        'Merge findings',
        deps: ['t1', 't2'],
        status: AgentNodeStatus.ready,
      ),
      _task('t4', 'Ship report', deps: ['t3']),
    ];

    await tester.pumpWidget(_app(tasks));
    await tester.pumpAndSettle();
    expect(find.text('Execution timeline'), findsOneWidget);
    expect(find.text('Collect notes'), findsNothing);
    expect(find.textContaining('Layer 1'), findsNothing);
    expect(find.textContaining('Attempt'), findsNothing);

    await tester.tap(find.text('Execution timeline'));
    await tester.pumpAndSettle();

    expect(find.text('Layer 1'), findsOneWidget);
    expect(find.text('Layer 2'), findsOneWidget);
    expect(find.text('Layer 3'), findsOneWidget);
    expect(
      find.text('2 tasks in this layer can run in parallel'),
      findsOneWidget,
    );
    // Layer 1 holds both independent tasks; the dependents follow below.
    final layer1 = tester.getTopLeft(find.text('Layer 1')).dy;
    final collect = tester.getTopLeft(find.text('Collect notes')).dy;
    final scan = tester.getTopLeft(find.text('Scan diff')).dy;
    final layer2 = tester.getTopLeft(find.text('Layer 2')).dy;
    final merge = tester.getTopLeft(find.text('Merge findings')).dy;
    final layer3 = tester.getTopLeft(find.text('Layer 3')).dy;
    expect(layer1, lessThan(collect));
    expect(collect, lessThan(scan));
    expect(scan, lessThan(layer2));
    expect(layer2, lessThan(merge));
    expect(merge, lessThan(layer3));
    expect(find.text('Depends on: Collect notes, Scan diff'), findsOneWidget);
    expect(find.text('No attempts yet'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('lays tasks out by dependency depth and flags parallel layers', () {
    final tasks = [
      _task('t1', 'A', status: AgentNodeStatus.completed),
      _task('t2', 'B', status: AgentNodeStatus.completed),
      _task('t3', 'C', deps: ['t1'], status: AgentNodeStatus.ready),
      _task('t4', 'D', deps: ['t1', 't2'], status: AgentNodeStatus.ready),
      _task('t5', 'E', deps: ['t3', 't4']),
    ];
    final snapshot = buildAgentGraphTimeline(tasks);
    expect(_layerIds(snapshot), [
      ['t1', 't2'],
      ['t3', 't4'],
      ['t5'],
    ]);
    expect([for (final layer in snapshot.layers) layer.number], [1, 2, 3]);
    expect(
      [for (final layer in snapshot.layers) layer.parallel],
      [true, true, false],
    );
    expect(snapshot.taskCount, 5);
    expect(snapshot.truncated, isFalse);
    final c = snapshot.layers[1].tasks.first;
    expect(c.dependencies, ['A']);
    expect(c.waitingOn, isEmpty);
    final e = snapshot.layers.last.tasks.single;
    expect(e.waitingOn, ['C', 'D']);
  });

  testWidgets('lists attempts newest first and never shows prompts or errors', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1400));
    final start = DateTime(2026, 3, 4, 10);
    final task = _task('t1', 'Draft release', status: AgentNodeStatus.failed)
      ..attempts.addAll([
        _attempt(
          1,
          start,
          elapsed: const Duration(seconds: 30),
          outcome: AgentAttemptOutcome.failed,
          detail: 'raw provider error token',
        ),
        _attempt(
          2,
          start.add(const Duration(minutes: 5)),
          elapsed: const Duration(seconds: 95),
          outcome: AgentAttemptOutcome.completed,
        ),
        _attempt(
          3,
          start.add(const Duration(minutes: 9)),
          elapsed: const Duration(seconds: 12),
          outcome: AgentAttemptOutcome.failed,
          detail: 'raw provider error token',
        ),
      ]);

    await tester.pumpWidget(_app([task], expanded: true));
    await tester.pumpAndSettle();

    expect(find.textContaining('Attempt 3'), findsOneWidget);
    expect(find.textContaining('Attempt 2'), findsOneWidget);
    expect(find.textContaining('Attempt 1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.textContaining('Attempt 3')).dy,
      lessThan(tester.getTopLeft(find.textContaining('Attempt 2')).dy),
    );
    expect(
      tester.getTopLeft(find.textContaining('Attempt 2')).dy,
      lessThan(tester.getTopLeft(find.textContaining('Attempt 1')).dy),
    );
    expect(find.textContaining('12s'), findsOneWidget);
    expect(find.textContaining('1m 35s'), findsOneWidget);
    expect(find.textContaining('30s'), findsOneWidget);
    expect(find.textContaining('10:09:12'), findsOneWidget);
    // Prompts, raw errors and worktree paths must stay off the timeline.
    expect(find.textContaining('secret prompt'), findsNothing);
    expect(find.textContaining('raw provider error'), findsNothing);
    expect(find.textContaining('secret-path'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falls back to an empty state when the graph has no tasks', (
    tester,
  ) async {
    _surface(tester, const Size(700, 900));
    await tester.pumpWidget(_app(const []));
    await tester.pumpAndSettle();
    expect(find.text('Execution timeline'), findsOneWidget);
    expect(find.text('No tasks yet'), findsNothing);

    await tester.tap(find.text('Execution timeline'));
    await tester.pumpAndSettle();
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.textContaining('Layer'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stacks long titles and deep chains on a narrow screen', (
    tester,
  ) async {
    _surface(tester, const Size(320, 900));
    final long = List.filled(10, 'very long task title').join(' ');
    final tasks = <AgentGraphTask>[
      for (var index = 0; index < 12; index++)
        _task(
          't$index',
          '$long $index',
          deps: [if (index > 0) 't${index - 1}'],
        ),
    ];
    await tester.pumpWidget(_app(tasks, expanded: true));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final title = tester.widget<Text>(find.text('$long 0'));
    expect(title.overflow, TextOverflow.ellipsis);
    expect(title.maxLines, 1);
    expect(find.text('Layer 8'), findsOneWidget);
    expect(find.text('Layer 9'), findsNothing);
    expect(find.text('4 more layers not shown'), findsOneWidget);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('caps layers, tasks per layer and attempts', () {
    final stacked = [
      for (var index = 0; index < 5; index++) _task('t$index', 'Task $index'),
    ];
    final snapshot = buildAgentGraphTimeline(
      stacked,
      limits: const AgentGraphTimelineLimits(maxLayers: 2, maxTasksPerLayer: 2),
    );
    expect(_layerIds(snapshot), [
      ['t0', 't1'],
    ]);
    expect(snapshot.taskCount, 5);
    expect(snapshot.layers.single.taskCount, 5);
    expect(snapshot.layers.single.parallel, isTrue);
    expect(snapshot.layers.single.hiddenTasks, 3);
    expect(snapshot.truncated, isTrue);

    final chain = [
      _task('c1', 'One'),
      _task('c2', 'Two', deps: ['c1']),
      _task('c3', 'Three', deps: ['c2']),
    ];
    final deep = buildAgentGraphTimeline(
      chain,
      limits: const AgentGraphTimelineLimits(maxLayers: 2),
    );
    expect(_layerIds(deep), [
      ['c1'],
      ['c2'],
    ]);
    expect(deep.hiddenLayerCount, 1);
    expect(deep.truncated, isTrue);

    final start = DateTime(2026, 3, 4, 10);
    final retried = _task('t9', 'Retried')
      ..attempts.addAll([
        for (var number = 1; number <= 3; number++)
          _attempt(
            number,
            start.add(Duration(minutes: number)),
            elapsed: const Duration(seconds: 5),
          ),
      ]);
    final capped = buildAgentGraphTimeline([
      retried,
    ], limits: const AgentGraphTimelineLimits(maxAttemptsPerTask: 1));
    final task = capped.layers.single.tasks.single;
    expect(task.attempts.single.number, 3);
    expect(task.hiddenAttempts, 2);
  });

  testWidgets('reports hidden attempts and hidden tasks', (tester) async {
    _surface(tester, const Size(900, 1600));
    final start = DateTime(2026, 3, 4, 10);
    final tasks = [
      _task('t1', 'Alpha')
        ..attempts.addAll([
          _attempt(1, start, elapsed: const Duration(seconds: 5)),
          _attempt(
            2,
            start.add(const Duration(minutes: 1)),
            elapsed: const Duration(seconds: 7),
          ),
        ]),
      _task('t2', 'Beta'),
    ];
    await tester.pumpWidget(
      _app(
        tasks,
        expanded: true,
        limits: const AgentGraphTimelineLimits(
          maxTasksPerLayer: 1,
          maxAttemptsPerTask: 1,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
    expect(find.text('1 more tasks not shown'), findsOneWidget);
    expect(find.text('1 earlier attempts not shown'), findsOneWidget);
    expect(find.textContaining('Attempt 2'), findsOneWidget);
    expect(find.textContaining('Attempt 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('degrades on cyclic, self, unknown and duplicate dependencies', () {
    final tasks = [
      _task('t1', 'First', deps: ['t2']),
      _task('t2', 'Second', deps: ['t1']),
      _task('t3', 'Independent', deps: ['ghost']),
      _task('t4', 'Self', deps: ['t4']),
      _task('t1', 'First duplicate'),
    ];
    final snapshot = buildAgentGraphTimeline(tasks);
    expect(snapshot.taskCount, 4);
    expect(snapshot.layers.first.tasks.map((task) => task.id), ['t3']);
    expect(snapshot.layers.first.tasks.single.dependencies, ['ghost']);
    expect(snapshot.layers.first.tasks.single.waitingOn, ['ghost']);
    expect(snapshot.layers.last.unresolved, isTrue);
    expect(snapshot.layers.last.tasks.map((task) => task.id), [
      't1',
      't2',
      't4',
    ]);
    expect(snapshot.empty, isFalse);
  });

  test('falls back on blank titles and unusable attempt times', () {
    final start = DateTime(2026, 3, 4, 10);
    final task = _task('t1', '   ')
      ..attempts.addAll([
        _attempt(1, start, outcome: AgentAttemptOutcome.running),
        _attempt(
          2,
          start,
          elapsed: const Duration(seconds: -5),
          outcome: AgentAttemptOutcome.failed,
        ),
        _attempt(
          3,
          start.add(const Duration(minutes: 1)),
          outcome: AgentAttemptOutcome.failed,
        ),
      ]);
    final snapshot = buildAgentGraphTimeline([task]);
    final built = snapshot.layers.single.tasks.single;
    expect(built.title, 't1');
    expect(built.attempts.map((attempt) => attempt.number), [3, 2, 1]);
    expect(built.attempts[0].timeAnomaly, isTrue);
    expect(built.attempts[0].duration, isNull);
    expect(built.attempts[1].timeAnomaly, isTrue);
    expect(built.attempts[1].duration, isNull);
    expect(built.attempts[2].timeAnomaly, isFalse);
    expect(built.attempts[2].duration, isNull);
    expect(formatAgentGraphDuration(const Duration(milliseconds: -1)), '—');
    expect(
      formatAgentGraphDuration(const Duration(milliseconds: 400)),
      '400ms',
    );
    expect(formatAgentGraphDuration(const Duration(seconds: 42)), '42s');
    expect(
      formatAgentGraphDuration(const Duration(minutes: 2, seconds: 3)),
      '2m 3s',
    );
    expect(
      formatAgentGraphDuration(const Duration(hours: 1, minutes: 5)),
      '1h 5m',
    );
  });
}
