import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mobile_graph_timeline.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_graph_timeline.dart';

Map<String, Object?> _attempt(
  int number, {
  String outcome = 'completed',
  Object? startedAt = '2025-01-02T03:04:05.000Z',
  Object? finishedAt,
}) => {
  'number': number,
  'workerId': 'pane-secret',
  'outcome': outcome,
  'startedAt': startedAt,
  if (finishedAt != null) 'finishedAt': finishedAt,
  'detail': 'secret attempt detail $number',
};

Map<String, Object?> _task(
  String id,
  String title, {
  List<Object?> deps = const [],
  Object? status = 'blocked',
  bool? awaitingApproval,
  List<Object?> attempts = const [],
}) => {
  'id': id,
  'title': title,
  'prompt': 'secret prompt for $id',
  'dependsOn': deps,
  'workerId': 'pane-1',
  'status': status,
  if (awaitingApproval != null) 'awaitingApproval': awaitingApproval,
  'attempts': attempts,
  'workspace': {
    'branch': 'secret-branch',
    'targetBranch': 'main',
    'committed': ['secret/file.dart'],
  },
};

Widget _app(List<Map<String, Object?>> tasks) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: SingleChildScrollView(child: MobileGraphTimeline(tasks: tasks)),
  ),
);

void _surface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _expand(WidgetTester tester) async {
  await tester.tap(find.text('Execution timeline'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('stays collapsed, then shows parallel dependency layers', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1600));
    final tasks = [
      _task('t1', 'Collect notes', status: 'completed'),
      _task('t2', 'Scan diff', status: 'completed'),
      _task('t3', 'Merge findings', deps: ['t1', 't2'], status: 'ready'),
      _task('t4', 'Ship report', deps: ['t3']),
    ];

    await tester.pumpWidget(_app(tasks));
    await tester.pumpAndSettle();
    expect(find.text('Execution timeline'), findsOneWidget);
    expect(find.text('Collect notes'), findsNothing);
    expect(find.textContaining('Layer 1'), findsNothing);

    await _expand(tester);
    expect(find.text('Layer 1'), findsOneWidget);
    expect(find.text('Layer 2'), findsOneWidget);
    expect(find.text('Layer 3'), findsOneWidget);
    expect(
      find.text('2 tasks in this layer can run in parallel'),
      findsOneWidget,
    );
    expect(find.text('Depends on: Collect notes, Scan diff'), findsOneWidget);
    expect(find.text('No attempts yet'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('collapse hides rows and re-expand shows them again', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1200));
    await tester.pumpWidget(_app([_task('t1', 'Collect notes')]));
    await _expand(tester);
    expect(find.text('Collect notes'), findsOneWidget);

    await tester.tap(find.text('Execution timeline'));
    await tester.pumpAndSettle();
    expect(find.text('Collect notes'), findsNothing);

    await _expand(tester);
    expect(find.text('Collect notes'), findsOneWidget);
  });

  testWidgets('lazy section does not build snapshot while collapsed', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1200));
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: AgentGraphTimelineSection.lazy(
            buildSnapshot: () {
              calls++;
              return const AgentGraphTimelineSnapshot(
                layers: [],
                taskCount: 0,
                hiddenLayerCount: 0,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 0);

    await _expand(tester);
    expect(calls, greaterThan(0));
  });

  testWidgets('shows recent retries newest first and caps at five', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1800));
    final attempts = [
      for (var i = 1; i <= 7; i++)
        _attempt(
          i,
          outcome: i == 7 ? 'running' : 'failed',
          startedAt: '2025-01-02T03:0$i:00.000Z',
          finishedAt: i == 7 ? null : '2025-01-02T03:0$i:30.000Z',
        ),
    ];
    await tester.pumpWidget(
      _app([_task('t1', 'Retry task', status: 'running', attempts: attempts)]),
    );
    await _expand(tester);

    expect(find.textContaining('Attempt 7'), findsOneWidget);
    expect(find.textContaining('Attempt 3'), findsOneWidget);
    expect(find.textContaining('Attempt 2'), findsNothing);
    expect(find.textContaining('Attempt 1'), findsNothing);

    final first = tester.getTopLeft(find.textContaining('Attempt 7')).dy;
    final last = tester.getTopLeft(find.textContaining('Attempt 3')).dy;
    expect(first, lessThan(last));
    expect(tester.takeException(), isNull);
  });

  testWidgets('handles UTC, invalid and missing times safely', (tester) async {
    _surface(tester, const Size(900, 1600));
    final started = DateTime.utc(2025, 1, 2, 3, 4, 5);
    await tester.pumpWidget(
      _app([
        _task(
          't1',
          'Broken times',
          status: 'failed',
          attempts: [
            _attempt(1, startedAt: 'not-a-time'),
            _attempt(2, startedAt: ''), // empty
            _attempt(3, startedAt: 123), // wrong type
            _attempt(4, startedAt: 'x' * 200), // overlong
            _attempt(5, startedAt: started.toIso8601String()),
            _attempt(
              6,
              startedAt: '2025-02-01T00:00:00.000Z',
              finishedAt: '2025-01-01T00:00:00.000Z',
            ),
          ],
        ),
      ]),
    );
    await _expand(tester);

    expect(find.textContaining('Attempt 5'), findsOneWidget);
    expect(find.textContaining('Attempt 1 '), findsNothing);
    expect(find.textContaining('Attempt 2'), findsNothing);
    expect(find.textContaining(formatAgentGraphTime(started)), findsWidgets);
    // Settled attempts without a usable end time show an anomaly dash.
    expect(find.textContaining('—'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long title survives a narrow screen', (tester) async {
    _surface(tester, const Size(320, 900));
    final longTitle = 'A' * 200;
    await tester.pumpWidget(
      _app([
        _task(
          't1',
          longTitle,
          attempts: [_attempt(1, startedAt: '2025-01-02T03:04:05.000Z')],
        ),
      ]),
    );
    await _expand(tester);

    final title = tester.widget<Text>(find.text('A' * 120));
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });

  testWidgets('never renders prompts, worker ids, details or workspace data', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1600));
    await tester.pumpWidget(
      _app([
        _task(
          't1',
          'Visible title',
          status: 'ready',
          awaitingApproval: true,
          attempts: [_attempt(1)],
        ),
        {
          ..._task('t2', 'No approval', status: 'ready'),
          'requireApproval': true,
          'approved': true,
          'ticket': 'secret-ticket',
        },
      ]),
    );
    await _expand(tester);

    expect(find.text('Visible title'), findsOneWidget);
    expect(find.text('Awaiting approval'), findsOneWidget);
    expect(find.text('No approval'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.textContaining('pane-1'), findsNothing);
    expect(find.textContaining('secret-branch'), findsNothing);
    expect(find.textContaining('file.dart'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('follows task updates without mixing graphs', (tester) async {
    _surface(tester, const Size(900, 1400));
    await tester.pumpWidget(_app([_task('a', 'Alpha task')]));
    await _expand(tester);
    expect(find.text('Alpha task'), findsOneWidget);

    await tester.pumpWidget(_app([_task('b', 'Beta task')]));
    await tester.pumpAndSettle();
    expect(find.text('Beta task'), findsOneWidget);
    expect(find.text('Alpha task'), findsNothing);
  });

  testWidgets('accepts a legacy host payload with only id, title and status', (
    tester,
  ) async {
    _surface(tester, const Size(900, 1200));
    await tester.pumpWidget(
      _app([
        {'id': 't1', 'title': 'Legacy task', 'status': 'completed'},
      ]),
    );
    await _expand(tester);
    expect(find.text('Legacy task'), findsOneWidget);
    expect(find.text('No attempts yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ignores corrupt entries and caps tasks and dependencies', (
    tester,
  ) async {
    _surface(tester, const Size(900, 2400));
    final deps = [for (var i = 1; i <= 55; i++) 'dep-$i'];
    final tasks = <Map<String, Object?>>[
      {'id': null, 'title': 'Missing id'},
      {'id': '  ', 'title': 'Blank id'},
      {'id': 'x', 'title': null, 'dependsOn': 'not-a-list', 'attempts': 7},
      for (var i = 1; i <= 60; i++)
        _task(
          't$i',
          'Task $i',
          deps: i == 1 ? deps : const ['t1'],
          status: i == 1 ? 'ready' : 'blocked',
        ),
    ];
    await tester.pumpWidget(_app(tasks));
    await _expand(tester);

    expect(find.text('Task 1'), findsOneWidget);
    expect(find.textContaining('dep-49'), findsOneWidget);
    expect(find.textContaining('dep-50'), findsNothing);
    // The valid id with a missing title uses its id as the fallback and
    // counts towards the same 50-task limit.
    expect(find.text('x'), findsOneWidget);
    expect(find.text('Task 49'), findsOneWidget);
    expect(find.text('Task 50'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
