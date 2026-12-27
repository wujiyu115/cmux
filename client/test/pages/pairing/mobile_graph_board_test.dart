import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mobile_workbench.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/theme/app_theme.dart';
import 'package:teampilot/theme/mobile_control_theme.dart';

class _Mobile extends PairingClientCubit {
  _Mobile(this.graph) : super(settings: InMemoryPairingSettingsRepository()) {
    emit(
      const PairingClientState(
        phase: PairingClientPhase.mirroring,
        activeCatalogId: 'ws:1',
        workspaces: [
          PairingWorkspaceNode(
            workspaceId: 'w',
            title: 'Demo',
            panes: [
              PairingSessionNode(
                workspaceId: 'w',
                title: 'Shell',
                subtitle: '/repo',
                live: true,
                catalogId: 'ws:1',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Map<String, Object?> graph;
  final graphCalls = <Map<String, Object?>>[];
  final templateCalls = <Map<String, Object?>>[];
  Future<Map<String, Object?>> Function(Map<String, Object?>)? templates;

  @override
  Future<Map<String, Object?>> workbench(
    String catalogId,
    String action, [
    Map<String, Object?> args = const {},
  ]) async {
    expect(catalogId, 'ws:1');
    if (action == 'graphTemplates') {
      templateCalls.add(Map.of(args));
      return templates!(args);
    }
    if (action == 'graph') {
      graphCalls.add(Map<String, Object?>.of(args));
      return graph;
    }
    return {};
  }
}

Map<String, Object?> _snapshot({
  bool paused = true,
  bool persistent = false,
  bool persistenceAvailable = true,
  bool restored = false,
  bool saveFailed = false,
  List<Map<String, Object?>> workers = const [
    {'id': 'p1', 'label': 'Agent A'},
  ],
  List<Map<String, Object?>> tasks = const [],
}) => {
  'ok': true,
  'concurrency': 2,
  'paused': paused,
  'running': 0,
  'more': false,
  'workers': workers,
  'approvalVersion': 1,
  'persistent': persistent,
  'persistenceAvailable': persistenceAvailable,
  'restored': restored,
  'saveFailed': saveFailed,
  'tasks': tasks,
};

Future<void> _pump(WidgetTester tester, _Mobile client) async {
  tester.view.physicalSize = const Size(480, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MobileWorkbench(
        cubit: client,
        catalogId: 'ws:1',
        chat: false,
        supported: true,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openGraph(WidgetTester tester) async {
  await tester.tap(find.text('Task graph').last);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mobile task form uses touch sized controls at 320dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _Mobile(_snapshot(tasks: []));
    addTearDown(client.close);
    final theme = mobileControlTheme(buildDarkTheme());
    final scheme = theme.colorScheme;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: theme,
        home: TpTheme(
          data: mobileTpTheme(
            scheme,
            TpToastTheme.fromColorScheme(
              scheme,
              backgroundColor: scheme.surface,
            ),
          ),
          child: MobileWorkbench(
            cubit: client,
            catalogId: 'ws:1',
            chat: false,
            supported: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openGraph(tester);
    final field = tester.getRect(
      find.byKey(const ValueKey('mobileGraphTitle')),
    );
    expect(field.height, greaterThanOrEqualTo(48));
    expect(field.width, greaterThanOrEqualTo(288));
    expect(
      tester.getSize(find.byType(TpButton).first).height,
      greaterThanOrEqualTo(48),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'timeline is local and only expanded template controls fetch shared names',
    (tester) async {
      final client = _Mobile({
        ..._snapshot(
          tasks: [
            {
              'id': 't1',
              'title': 'First task',
              'prompt': 'do work',
              'dependsOn': <String>[],
              'workerId': null,
              'status': 'ready',
              'attempts': const [],
            },
          ],
        ),
        'templateVersion': 1,
        'templateTicket': 'v1',
        'workspaceMutation': false,
      });
      addTearDown(client.close);
      client.templates = (args) async {
        if (args['op'] == 'apply') {
          client.graph = {...client.graph, 'templateTicket': 'v2'};
          return {'ok': true};
        }
        return {
          'ok': true,
          'templateTicket': client.graph['templateTicket'],
          'items': [
            {'id': 'shared', 'name': 'Workspace plan', 'count': 1},
          ],
        };
      };
      await _pump(tester, client);
      await _openGraph(tester);
      expect(client.templateCalls, isEmpty);
      await _tapVisible(tester, find.text('Execution timeline'));
      expect(client.graphCalls, hasLength(1));
      expect(client.templateCalls, isEmpty);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('mobileGraphTemplateHeader')),
      );
      expect(find.text('Workspace plan'), findsOneWidget);
      expect(client.templateCalls, [
        {'op': 'list'},
      ]);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('mobileGraphTemplateApply:shared')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('mobileGraphTemplateConfirmApply')),
      );
      expect(client.templateCalls, [
        {'op': 'list'},
        {'op': 'apply', 'id': 'shared', 'ticket': 'v1'},
        {'op': 'list'},
      ]);
      expect(client.graphCalls.map((a) => a['op']), ['state', 'state']);
      expect(find.text('Workspace plan'), findsOneWidget);
    },
  );

  testWidgets('creates a gated task and approves one node', (tester) async {
    final client = _Mobile(
      _snapshot(
        tasks: [
          {
            'id': 't1',
            'title': 'Gated task',
            'prompt': 'do the thing',
            'dependsOn': const <String>[],
            'workerId': 'p1',
            'status': 'ready',
            'includeSummaries': true,
            'requireApproval': true,
            'awaitingApproval': true,
            'ticket': 42,
            'attempts': const [],
          },
        ],
      ),
    );
    addTearDown(client.close);
    await _pump(tester, client);
    await _openGraph(tester);

    expect(find.textContaining('Waiting for approval'), findsOneWidget);
    expect(find.textContaining('Approval required'), findsNothing);
    expect(find.textContaining('Includes dependency replies'), findsOneWidget);

    await _tapVisible(tester, find.widgetWithText(ExpansionTile, 'Gated task'));
    await _tapVisible(tester, find.widgetWithText(TpButton, 'Approve'));
    expect(client.graphCalls.last, {'op': 'approve', 'id': 't1', 'ticket': 42});

    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphTitle')),
      'Next',
    );
    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphPrompt')),
      'follow up',
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('mobileGraphIncludeSummaries')),
    );
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('mobileGraphRequireApproval')),
    );
    await _tapVisible(tester, find.widgetWithText(TpButton, 'Add task'));
    final sent = client.graphCalls.last;
    expect(sent['op'], 'add');
    expect(sent['title'], 'Next');
    expect(sent['prompt'], 'follow up');
    expect(sent['includeSummaries'], isTrue);
    expect(sent['requireApproval'], isTrue);
  });

  testWidgets('restored graph reports persistence read-only and reassigns', (
    tester,
  ) async {
    final client = _Mobile(
      _snapshot(
        persistent: true,
        restored: true,
        saveFailed: true,
        workers: const [
          {'id': 'p1', 'label': 'Agent A'},
          {'id': 'p2', 'label': 'Agent B'},
        ],
        tasks: [
          {
            'id': 't1',
            'title': 'Interrupted',
            'prompt': 'run it',
            'dependsOn': const <String>[],
            'workerId': null,
            'status': 'failed',
            'includeSummaries': false,
            'requireApproval': false,
            'awaitingApproval': false,
            'attempts': [
              {'number': 1, 'workerId': 'p1', 'outcome': 'unconfirmed'},
            ],
          },
        ],
      ),
    );
    addTearDown(client.close);
    await _pump(tester, client);
    await _openGraph(tester);

    expect(find.textContaining('Restored from this computer'), findsOneWidget);
    expect(find.textContaining('stored as plain text'), findsOneWidget);
    expect(
      find.textContaining('Could not save the task graph'),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.textContaining('stored as plain text'),
        matching: find.byType(Switch),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.textContaining('stored as plain text'),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );
    expect(find.textContaining('Assign a pane'), findsOneWidget);

    await _tapVisible(
      tester,
      find.widgetWithText(ExpansionTile, 'Interrupted'),
    );
    await _tapVisible(tester, find.widgetWithText(ActionChip, 'Agent B'));
    expect(client.graphCalls.last, {
      'op': 'assign',
      'id': 't1',
      'workerId': 'p2',
    });
    await _tapVisible(tester, find.widgetWithText(TpButton, 'Retry'));
    expect(client.graphCalls.last, {'op': 'retry', 'id': 't1'});
    expect(
      client.graphCalls.where(
        (call) => call['op'] == 'persistent' || call['op'] == 'setPersistent',
      ),
      isEmpty,
    );
  });

  testWidgets(
    'unnamed worker stays selectable and completed tasks do not ask for approval',
    (tester) async {
      final client = _Mobile(
        _snapshot(
          workers: const [
            {'id': 'p1', 'label': '   '},
          ],
          tasks: const [
            {
              'id': 't1',
              'title': 'Done',
              'workerId': 'p1',
              'status': 'completed',
              'prompt': 'check',
              'requireApproval': true,
            },
          ],
        ),
      );
      addTearDown(client.close);
      await _pump(tester, client);
      await _openGraph(tester);
      expect(find.text('Worker pane 1'), findsOneWidget);
      expect(find.textContaining('Completed · Worker pane 1'), findsOneWidget);
      expect(find.textContaining('Approval required'), findsNothing);
      expect(find.textContaining('Waiting for approval'), findsNothing);
    },
  );

  testWidgets('worktree snapshot is read-only and says it is cached', (
    tester,
  ) async {
    final client = _Mobile(
      _snapshot(
        tasks: [
          {
            'id': 't1',
            'title': 'Worktree task',
            'prompt': 'commit the change',
            'dependsOn': const <String>[],
            'workerId': 'p1',
            'status': 'completed',
            'attempts': const [],
            'workspace': const {
              'branch': 'feature/mobile',
              'targetBranch': 'main',
              'merge': 'conflict',
              'busy': false,
              'error': false,
              'committedCount': 3,
              'pendingCount': 1,
              'conflictsCount': 1,
              'committed': ['lib/a.dart', 'lib/b.dart', 'lib/c.dart'],
              'pending': ['lib/d.dart'],
              'conflicts': ['lib/a.dart'],
              'truncated': true,
              'sourceDirty': true,
            },
          },
        ],
      ),
    );
    addTearDown(client.close);
    await _pump(tester, client);
    await _openGraph(tester);

    expect(
      find.textContaining('feature/mobile · Merge conflicts'),
      findsOneWidget,
    );
    await _tapVisible(
      tester,
      find.widgetWithText(ExpansionTile, 'Worktree task'),
    );
    final card = find.byKey(const ValueKey('mobileWorkspace-t1'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('cached on this computer'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('read-only')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('feature/mobile'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('Committed: 3')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('Pending: 1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('Conflicts: 1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('lib/c.dart')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('uncommitted changes'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('truncated the file list'),
      ),
      findsOneWidget,
    );
    // Read-only: the snapshot never offers an action or another graph call.
    expect(
      find.descendant(of: card, matching: find.byType(TpButton)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byType(ActionChip)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byType(FilterChip)),
      findsNothing,
    );
    expect(client.graphCalls, isNotEmpty);
    expect(client.graphCalls.every((call) => call['op'] == 'state'), isTrue);
  });

  testWidgets('busy or failed worktree reads only show a status line', (
    tester,
  ) async {
    final client = _Mobile(
      _snapshot(
        tasks: const [
          {
            'id': 't1',
            'title': 'Reading worktree',
            'prompt': 'wait',
            'workerId': 'p1',
            'status': 'running',
            'workspace': {
              'branch': 'w1',
              'targetBranch': 'w1',
              'merge': 'unavailable',
              'busy': true,
              'error': true,
              'committed': <String>[],
              'pending': <String>[],
              'conflicts': <String>[],
            },
          },
        ],
      ),
    );
    addTearDown(client.close);
    await _pump(tester, client);
    await _openGraph(tester);
    await _tapVisible(
      tester,
      find.widgetWithText(ExpansionTile, 'Reading worktree'),
    );
    final card = find.byKey(const ValueKey('mobileWorkspace-t1'));
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('Could not read the worktree'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('Refreshing the snapshot'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('Merge state unavailable'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('Branch w1')),
      findsOneWidget,
    );
    expect(client.graphCalls, isNotEmpty);
    expect(client.graphCalls.every((call) => call['op'] == 'state'), isTrue);
  });

  testWidgets('old desktop without a workspace field stays unchanged', (
    tester,
  ) async {
    final client = _Mobile(
      _snapshot(
        tasks: [
          {
            'id': 't1',
            'title': 'Legacy task',
            'prompt': 'older host',
            'dependsOn': const <String>[],
            'workerId': 'p1',
            'status': 'ready',
            'attempts': const [],
          },
        ],
      ),
    );
    addTearDown(client.close);
    await _pump(tester, client);
    await _openGraph(tester);
    await _tapVisible(
      tester,
      find.widgetWithText(ExpansionTile, 'Legacy task'),
    );
    expect(find.byKey(const ValueKey('mobileWorkspace-t1')), findsNothing);
    expect(find.textContaining('cached on this computer'), findsNothing);
    expect(find.textContaining('Merge'), findsNothing);
  });

  testWidgets('old desktop without the new fields still renders', (
    tester,
  ) async {
    final client = _Mobile({
      'ok': true,
      'concurrency': 2,
      'paused': true,
      'running': 0,
      'more': false,
      'workers': const [
        {'id': 'p1', 'label': 'Agent A'},
      ],
      'tasks': [
        {
          'id': 't1',
          'title': 'Legacy task',
          'prompt': 'older host',
          'dependsOn': const <String>[],
          'workerId': 'p1',
          'status': 'ready',
          'attempts': const [],
        },
      ],
    });
    addTearDown(client.close);
    await _pump(tester, client);
    await _openGraph(tester);

    expect(find.widgetWithText(ExpansionTile, 'Legacy task'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mobileGraphRequireApproval')),
      findsNothing,
    );
    expect(find.textContaining('Waiting for approval'), findsNothing);
    expect(find.textContaining('Approval required'), findsNothing);
    expect(find.textContaining('Includes dependency replies'), findsNothing);
    expect(find.textContaining('Restored from this computer'), findsNothing);
    expect(find.textContaining('Not saved on this computer'), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });
}
