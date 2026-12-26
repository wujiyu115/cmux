import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mobile_graph_assignment.dart';

const List<Map<String, Object?>> _workers = [
  {'id': 'p1', 'label': 'Pane A'},
  {'id': 'p2', 'label': ''},
  {'id': 'p3', 'label': 'Pane C'},
];

const List<Map<String, Object?>> _tasks = [
  {'id': 't1', 'title': 'Fix bug'},
  {'id': 't2', 'title': ''},
  {'id': 't3', 'title': 'Ship'},
];

Map<String, Object?> _state({
  bool paused = true,
  int running = 0,
  bool workspaceMutation = false,
  int assignmentVersion = 1,
  List<Map<String, Object?>> workers = _workers,
  List<Map<String, Object?>> tasks = _tasks,
}) => {
  'paused': paused,
  'running': running,
  'workspaceMutation': workspaceMutation,
  'assignmentVersion': assignmentVersion,
  'workers': workers,
  'tasks': tasks,
};

List<Map<String, Object?>> _entries(List<String> panes) => [
  for (final (index, pane) in panes.indexed)
    {
      'task': _tasks[index]['id'],
      'pane': pane,
      'title': _tasks[index]['title'],
      'label': _workers.firstWhere((worker) => worker['id'] == pane)['label'],
    },
];

class _Host {
  _Host({Map<String, Object?>? state})
    : state = ValueNotifier(state ?? _state());

  final ValueNotifier<Map<String, Object?>> state;
  final calls = <Map<String, Object?>>[];
  int refreshCount = 0;
  bool refreshThrows = false;
  Future<Map<String, Object?>> Function(Map<String, Object?> args)? handler;

  Map<String, Object?> defaultResult(Map<String, Object?> args) {
    if (args['op'] == 'preview') {
      final panes = (args['panes'] as List).cast<String>();
      return {'ok': true, 'ticket': 'tk1', 'entries': _entries(panes)};
    }
    return const {'ok': true};
  }

  Future<Map<String, Object?>> call(Map<String, Object?> args) async {
    calls.add(Map<String, Object?>.of(args));
    final override = handler;
    if (override != null) return override(args);
    return defaultResult(args);
  }

  Future<void> refresh() async {
    refreshCount++;
    if (refreshThrows) throw StateError('refresh failed');
  }

  void dispose() => state.dispose();
}

class _App extends StatelessWidget {
  const _App({required this.host, this.enabled = true});

  final _Host host;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: ValueListenableBuilder<Map<String, Object?>>(
            valueListenable: host.state,
            builder: (context, state, _) => MobileGraphAssignment(
              state: state,
              call: host.call,
              refresh: host.refresh,
              enabled: enabled,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Host host, {
  bool enabled = true,
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_App(host: host, enabled: enabled));
  await tester.pumpAndSettle();
}

Future<void> _toggleHeader(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('mobileGraphAssignmentHeader')));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

TpButton _button(WidgetTester tester, String key) =>
    tester.widget<TpButton>(find.byKey(ValueKey(key)));

void main() {
  testWidgets('stays idle, then previews in pane order and applies on confirm', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    await _pump(tester, host);

    expect(host.calls, isEmpty);
    expect(find.text('Task assignment'), findsOneWidget);
    expect(find.text('Preview'), findsNothing);

    await _toggleHeader(tester);
    expect(host.calls, isEmpty, reason: 'expanding never requests anything');
    expect(
      find.text(
        'All panes share this workspace directory. Assigning only matches tasks to panes and never starts them.',
      ),
      findsOneWidget,
    );
    expect(_button(tester, 'mobileGraphAssignmentPreview').onPressed, isNull);
    expect(_button(tester, 'mobileGraphAssignmentApply').onPressed, isNull);
    expect(find.text('Pane A'), findsOneWidget);
    expect(find.text('Pane 2'), findsOneWidget);

    await _tapKey(tester, 'mobileGraphAssignmentPane:p2');
    await _tapKey(tester, 'mobileGraphAssignmentPane:p1');
    expect(find.text('1 · Pane 2'), findsOneWidget);
    expect(find.text('2 · Pane A'), findsOneWidget);
    expect(host.calls, isEmpty);

    await _tapKey(tester, 'mobileGraphAssignmentPreview');
    expect(host.calls, [
      {
        'op': 'preview',
        'panes': ['p2', 'p1'],
      },
    ]);
    expect(find.text('Fix bug → Pane 2'), findsOneWidget);
    expect(find.text('Task 2 → Pane A'), findsOneWidget);
    expect(_button(tester, 'mobileGraphAssignmentApply').onPressed, isNotNull);
    expect(host.refreshCount, 0);

    await _tapKey(tester, 'mobileGraphAssignmentApply');
    expect(host.calls.length, 1, reason: 'apply waits for confirmation');
    expect(find.text('Apply this assignment?'), findsOneWidget);
    expect(
      find.text(
        'Check each task and pane below. Nothing starts automatically.',
      ),
      findsOneWidget,
    );

    await _tapKey(tester, 'mobileGraphAssignmentConfirmCancel');
    expect(host.calls.length, 1);
    expect(find.text('Fix bug → Pane 2'), findsOneWidget);

    await _tapKey(tester, 'mobileGraphAssignmentApply');
    await _tapKey(tester, 'mobileGraphAssignmentConfirmApply');
    expect(host.calls, [
      {
        'op': 'preview',
        'panes': ['p2', 'p1'],
      },
      {'op': 'apply', 'ticket': 'tk1'},
    ]);
    expect(host.refreshCount, 1);
    expect(find.text('Assignment applied.'), findsOneWidget);
    expect(find.text('Fix bug → Pane 2'), findsNothing);
    expect(_button(tester, 'mobileGraphAssignmentPreview').onPressed, isNull);
    expect(_button(tester, 'mobileGraphAssignmentApply').onPressed, isNull);
  });

  testWidgets('changing the selection discards the preview', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    await _pump(tester, host);
    await _toggleHeader(tester);

    await _tapKey(tester, 'mobileGraphAssignmentPane:p1');
    await _tapKey(tester, 'mobileGraphAssignmentPreview');
    expect(find.text('Fix bug → Pane A'), findsOneWidget);

    await _tapKey(tester, 'mobileGraphAssignmentPane:p2');
    expect(find.text('Fix bug → Pane A'), findsNothing);
    expect(_button(tester, 'mobileGraphAssignmentApply').onPressed, isNull);
    expect(find.text('1 · Pane A'), findsOneWidget);
    expect(find.text('2 · Pane 2'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('mobileGraphAssignmentApply')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(host.calls.where((call) => call['op'] == 'apply'), isEmpty);

    await _tapKey(tester, 'mobileGraphAssignmentPreview');
    expect(host.calls.last, {
      'op': 'preview',
      'panes': ['p1', 'p2'],
    });
  });

  testWidgets('drops late answers after collapse and after a graph change', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    final pending = Completer<Map<String, Object?>>();
    host.handler = (args) => args['op'] == 'preview'
        ? pending.future
        : Future<Map<String, Object?>>.value(const {'ok': true});
    await _pump(tester, host);
    await _toggleHeader(tester);
    await _tapKey(tester, 'mobileGraphAssignmentPane:p1');

    await tester.tap(
      find.byKey(const ValueKey('mobileGraphAssignmentPreview')),
    );
    await tester.pump();
    expect(find.text('Building preview…'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('mobileGraphAssignmentPreview')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(host.calls.length, 1, reason: 'double tap must not re-request');

    await _toggleHeader(tester);
    pending.complete({
      'ok': true,
      'ticket': 'tk-late',
      'entries': _entries(const ['p1']),
    });
    await tester.pumpAndSettle();
    expect(find.text('Fix bug → Pane A'), findsNothing);

    await _toggleHeader(tester);
    expect(_button(tester, 'mobileGraphAssignmentPreview').onPressed, isNull);
    expect(find.textContaining('Could not'), findsNothing);

    final late = Completer<Map<String, Object?>>();
    host.handler = (args) => args['op'] == 'preview'
        ? late.future
        : Future<Map<String, Object?>>.value(const {'ok': true});
    await _tapKey(tester, 'mobileGraphAssignmentPane:p1');
    await tester.tap(
      find.byKey(const ValueKey('mobileGraphAssignmentPreview')),
    );
    await tester.pump();

    host.state.value = _state(tasks: [_tasks[0]]);
    await tester.pumpAndSettle();
    late.complete({
      'ok': true,
      'ticket': 'tk-stale',
      'entries': _entries(const ['p1']),
    });
    await tester.pumpAndSettle();
    expect(find.text('Fix bug → Pane A'), findsNothing);
    expect(
      find.text(
        'The graph changed, so the preview was discarded. Preview again.',
      ),
      findsOneWidget,
    );
    expect(_button(tester, 'mobileGraphAssignmentApply').onPressed, isNull);
  });

  testWidgets('reports failures and never replays a ticket', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.handler = (args) async => throw StateError('disconnected');
    await _pump(tester, host);
    await _toggleHeader(tester);
    await _tapKey(tester, 'mobileGraphAssignmentPane:p1');
    await _tapKey(tester, 'mobileGraphAssignmentPreview');
    expect(
      find.text('Could not build the preview. Refresh and try again.'),
      findsOneWidget,
    );
    expect(_button(tester, 'mobileGraphAssignmentApply').onPressed, isNull);

    host.handler = (args) async => args['op'] == 'apply'
        ? <String, Object?>{'ok': false}
        : host.defaultResult(args);
    await _tapKey(tester, 'mobileGraphAssignmentPreview');
    expect(find.text('Fix bug → Pane A'), findsOneWidget);
    await _tapKey(tester, 'mobileGraphAssignmentApply');
    await _tapKey(tester, 'mobileGraphAssignmentConfirmApply');
    expect(
      find.text('Could not apply the assignment. Refresh and try again.'),
      findsOneWidget,
    );
    expect(find.text('Fix bug → Pane A'), findsNothing);
    expect(_button(tester, 'mobileGraphAssignmentApply').onPressed, isNull);
    expect(host.calls.where((call) => call['op'] == 'apply').length, 1);
    expect(host.refreshCount, 0);

    await tester.tap(
      find.byKey(const ValueKey('mobileGraphAssignmentApply')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(host.calls.where((call) => call['op'] == 'apply').length, 1);

    host.handler = null;
    host.refreshThrows = true;
    await _tapKey(tester, 'mobileGraphAssignmentPreview');
    await _tapKey(tester, 'mobileGraphAssignmentApply');
    await _tapKey(tester, 'mobileGraphAssignmentConfirmApply');
    expect(
      find.text(
        'The assignment was applied, but the graph could not be refreshed. Refresh and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Assignment applied.'), findsNothing);
    expect(host.calls.last, {'op': 'apply', 'ticket': 'tk1'});
    expect(host.refreshCount, 1);
  });

  testWidgets('is available only when paused and idle', (tester) async {
    final host = _Host(state: _state(paused: false, running: 1));
    addTearDown(host.dispose);
    await _pump(tester, host);
    await _toggleHeader(tester);

    expect(
      find.text(
        'Pause scheduling and wait for running tasks before assigning panes.',
      ),
      findsOneWidget,
    );
    await _tapKey(tester, 'mobileGraphAssignmentPane:p1');
    expect(_button(tester, 'mobileGraphAssignmentPreview').onPressed, isNull);
    expect(host.calls, isEmpty);

    host.state.value = _state(workspaceMutation: true);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'A work tree operation is still running. Try again when it finishes.',
      ),
      findsOneWidget,
    );
    expect(_button(tester, 'mobileGraphAssignmentPreview').onPressed, isNull);

    host.state.value = _state();
    await tester.pumpAndSettle();
    expect(
      _button(tester, 'mobileGraphAssignmentPreview').onPressed,
      isNotNull,
    );

    host.state.value = _state(paused: false);
    await tester.pumpAndSettle();
    expect(_button(tester, 'mobileGraphAssignmentPreview').onPressed, isNull);
  });

  testWidgets('unsupported host explains unavailability and never requests', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    await _pump(tester, host, enabled: false);
    expect(
      find.text('This desktop version cannot assign panes from here.'),
      findsOneWidget,
    );
    await _toggleHeader(tester);
    expect(host.calls, isEmpty);
    expect(find.text('Preview'), findsNothing);

    await _pump(tester, host);
    expect(
      find.text('This desktop version cannot assign panes from here.'),
      findsNothing,
    );
    host.state.value = _state(assignmentVersion: 0);
    await tester.pumpAndSettle();
    expect(
      find.text('This desktop version cannot assign panes from here.'),
      findsOneWidget,
    );
    await _toggleHeader(tester);
    expect(host.calls, isEmpty);
    expect(find.text('Preview'), findsNothing);
  });

  testWidgets('stays usable on a narrow screen', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    await _pump(tester, host, size: const Size(320, 560));
    await _toggleHeader(tester);

    await _tapKey(tester, 'mobileGraphAssignmentPane:p3');
    await _tapKey(tester, 'mobileGraphAssignmentPreview');
    expect(find.text('Fix bug → Pane C'), findsOneWidget);

    await _tapKey(tester, 'mobileGraphAssignmentApply');
    expect(find.text('Apply this assignment?'), findsOneWidget);
    await _tapKey(tester, 'mobileGraphAssignmentConfirmApply');
    expect(host.calls.last, {'op': 'apply', 'ticket': 'tk1'});
    expect(host.refreshCount, 1);
    expect(find.text('Assignment applied.'), findsOneWidget);
  });
}
