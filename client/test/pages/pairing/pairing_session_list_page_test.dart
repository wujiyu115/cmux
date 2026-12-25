import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/pages/pairing/pairing_session_list_page.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/utils/ui/app_keys.dart';

class _TestCubit extends PairingClientCubit {
  _TestCubit() : super(settings: InMemoryPairingSettingsRepository());
  void set(PairingClientState s) => emit(s);

  int retries = 0;
  @override
  void retryNow() => retries++;

  final List<PairingSessionNode> activated = [];
  @override
  Future<void> activateAndOpen(PairingSessionNode node) async {
    activated.add(node);
  }

  final List<String> deletedWorkspaces = [];
  @override
  Future<PairingCallResult<void>> deleteWorkspace(String workspaceId) async {
    deletedWorkspaces.add(workspaceId);
    return const PairingCallResult<void>.ok(null);
  }

  final List<String> closedTerminals = [];
  @override
  Future<PairingCallResult<void>> closeTerminal(String paneId) async {
    closedTerminals.add(paneId);
    return const PairingCallResult<void>.ok(null);
  }
}

const _pane = PairingSessionNode(
  workspaceId: 'wsA',
  title: 'build',
  subtitle: '/home/dev/app',
  live: true,
  paneId: 'p1',
  catalogId: 'ws:p1',
  cols: 120,
  rows: 40,
);
const _secondPane = PairingSessionNode(
  workspaceId: 'wsA',
  title: 'zsh',
  subtitle: '/home/dev/app',
  live: true,
  paneId: 'p2',
  catalogId: 'ws:p2',
  cols: 80,
  rows: 24,
);

const _wsA = PairingWorkspaceNode(
  workspaceId: 'wsA',
  title: 'Workspace A',
  panes: [_pane, _secondPane],
);

const _dormant = PairingWorkspaceNode(workspaceId: 'wsB', title: 'Dormant');

void main() {
  late _TestCubit cubit;

  setUp(() => cubit = _TestCubit());
  tearDown(() => cubit.close());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        // Production sets a compact desktop maximum, which mobile touch
        // targets must override together with their minimum height.
        theme: ThemeData(
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              maximumSize: const Size(double.infinity, 26),
            ),
          ),
        ),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<PairingClientCubit>.value(
          value: cubit,
          child: const PairingSessionListPage(),
        ),
      ),
    );
  }

  testWidgets('empty tree shows the no-workspaces notice', (tester) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Desk',
      ),
    );
    await pump(tester);

    expect(find.byKey(AppKeys.pairingSessionListPage), findsOneWidget);
    expect(find.text('No workspaces on this desktop.'), findsOneWidget);
  });

  testWidgets('workspace renders its live terminals with geometry badges', (
    tester,
  ) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA],
      ),
    );
    await pump(tester);

    expect(find.text('Studio'), findsOneWidget);
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')), findsOneWidget);

    // Every workspace starts collapsed, live panes or not, so a desktop with
    // several busy ones opens to a list of workspaces rather than screens of
    // terminal rows.
    expect(find.text('build'), findsNothing);
    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    expect(find.text('build'), findsOneWidget);
    expect(find.text('120×40'), findsOneWidget);
    expect(find.text('zsh'), findsOneWidget);
    expect(find.text('80×24'), findsOneWidget);
    expect(find.byKey(AppKeys.pairingSessionNode('ws:p2')), findsOneWidget);

    // Collapsing again drops the node rows.
    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    expect(find.text('build'), findsNothing);
    expect(find.byKey(AppKeys.pairingSessionNode('ws:p2')), findsNothing);
  });

  testWidgets('a workspace with nothing running offers to open a terminal', (
    tester,
  ) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_dormant],
      ),
    );
    await pump(tester);

    // Dormant workspaces start collapsed; open it to reach the action.
    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsB')));
    await tester.pumpAndSettle();

    expect(find.text('Open a terminal here'), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.pairingOpenTerminalButton('wsB')));
    await tester.pump();

    // No pane to reuse, so the host is asked to open one for this workspace.
    expect(cubit.activated.single.workspaceId, 'wsB');
    expect(cubit.activated.single.paneId, isNull);
  });

  testWidgets('a workspace with panes still offers a new terminal', (
    tester,
  ) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA],
      ),
    );
    await pump(tester);

    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    // wsA has live panes, and the button is there anyway, with the additive
    // label and no paneId — host-side activate with a null paneId opens a fresh
    // tab instead of reusing one.
    expect(find.text('New terminal'), findsOneWidget);
    expect(find.text('Open a terminal here'), findsNothing);
    await tester.tap(find.byKey(AppKeys.pairingOpenTerminalButton('wsA')));
    await tester.pump();

    expect(cubit.activated.single.workspaceId, 'wsA');
    expect(cubit.activated.single.paneId, isNull);
  });

  testWidgets('the connection row shows the URL that actually connected', (
    tester,
  ) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        activeHostUrl: 'ws://192.168.1.9:47821/pair/ws',
      ),
    );
    await pump(tester);

    expect(find.textContaining('Connected'), findsOneWidget);
    expect(find.text('ws://192.168.1.9:47821/pair/ws'), findsNothing);
    await tester.tap(find.byKey(AppKeys.pairingWorkspaceMoreButton));
    await tester.pumpAndSettle();
    expect(find.text('ws://192.168.1.9:47821/pair/ws'), findsOneWidget);
  });

  testWidgets(
    'brief handoffs stay quiet and extended drops offer one-tap retry',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 520);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const state = PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Laptop',
        workspaces: [_wsA],
      );
      cubit.set(state.copyWith(reconnecting: true));
      await pump(tester);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Retry now'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Retry now'));
      expect(cubit.retries, 1);
      cubit.set(state);
      await tester.pumpAndSettle();
      expect(find.text('Retry now'), findsNothing);
      await tester.enterText(
        find.byKey(AppKeys.pairingWorkspaceSearchField),
        'bui',
      );
      await tester.pumpAndSettle();
      expect(find.text('build'), findsOneWidget);
      expect(find.text('zsh'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tapping a node calls activateAndOpen', (tester) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        workspaces: [_wsA],
      ),
    );
    await pump(tester);
    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(AppKeys.pairingSessionNode('ws:p1')));
    await tester.pump();

    expect(cubit.activated.single.paneId, 'p1');
  });

  testWidgets('activating node shows a row spinner', (tester) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        workspaces: [_wsA],
        activatingKey: 'ws:p1',
      ),
    );
    await pump(tester);
    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    // Not pumpAndSettle: the row spinner this test is looking for never stops
    // animating, so settling would time out.
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('the back button cancels the flow', (tester) async {
    cubit.set(const PairingClientState(phase: PairingClientPhase.connected));
    await pump(tester);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pump();

    expect(cubit.state.phase, PairingClientPhase.idle);
  });

  testWidgets('long-pressing a workspace header offers delete; confirm '
      'forwards the id', (tester) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA],
      ),
    );
    await pump(tester);

    await tester.longPress(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.pairingDeleteSheet), findsOneWidget);
    expect(find.text('Delete Workspace'), findsOneWidget);
    expect(cubit.deletedWorkspaces, isEmpty);

    await tester.tap(find.byKey(AppKeys.pairingDeleteConfirmButton));
    await tester.pumpAndSettle();

    expect(cubit.deletedWorkspaces, ['wsA']);
    expect(find.byKey(AppKeys.pairingDeleteSheet), findsNothing);
  });

  testWidgets('long-pressing a terminal row offers close; confirm forwards '
      'the pane id', (tester) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA],
      ),
    );
    await pump(tester);
    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(AppKeys.pairingSessionNode('ws:p1')));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.pairingDeleteSheet), findsOneWidget);
    expect(find.text('Close terminal'), findsOneWidget);
    expect(cubit.closedTerminals, isEmpty);

    await tester.tap(find.byKey(AppKeys.pairingDeleteConfirmButton));
    await tester.pumpAndSettle();

    expect(cubit.closedTerminals, ['p1']);
    expect(find.byKey(AppKeys.pairingDeleteSheet), findsNothing);
  });

  testWidgets('cancelling the delete sheet forwards nothing', (tester) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA],
      ),
    );
    await pump(tester);

    await tester.longPress(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.pairingDeleteSheet), findsOneWidget);

    // The quiet cancel button under the destructive confirm.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.pairingDeleteSheet), findsNothing);
    expect(cubit.deletedWorkspaces, isEmpty);
    expect(cubit.closedTerminals, isEmpty);
  });

  testWidgets('tapping a workspace header never deletes — long-press only', (
    tester,
  ) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA],
      ),
    );
    await pump(tester);

    await tester.tap(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')));
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.pairingDeleteSheet), findsNothing);
    expect(cubit.deletedWorkspaces, isEmpty);
  });

  testWidgets('search narrows the tree to matching workspaces and terminals', (
    tester,
  ) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA, _dormant],
      ),
    );
    await pump(tester);
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')), findsOneWidget);
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsB')), findsOneWidget);

    await tester.enterText(
      find.byKey(AppKeys.pairingWorkspaceSearchField),
      'dormant',
    );
    await tester.pump();
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')), findsNothing);
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsB')), findsOneWidget);

    // Pane titles match too, not only workspace names.
    await tester.enterText(
      find.byKey(AppKeys.pairingWorkspaceSearchField),
      'zsh',
    );
    await tester.pump();
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')), findsOneWidget);
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsB')), findsNothing);

    await tester.enterText(
      find.byKey(AppKeys.pairingWorkspaceSearchField),
      'nothing matches this',
    );
    await tester.pump();
    expect(find.text('No workspaces match.'), findsOneWidget);
  });

  testWidgets('the online-only filter hides workspaces with no live panes', (
    tester,
  ) async {
    cubit.set(
      const PairingClientState(
        phase: PairingClientPhase.connected,
        activeHostName: 'Studio',
        workspaces: [_wsA, _dormant],
      ),
    );
    await pump(tester);

    await tester.tap(find.byKey(AppKeys.pairingOnlineOnlyToggle));
    await tester.pump();

    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsA')), findsOneWidget);
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsB')), findsNothing);

    await tester.tap(find.byKey(AppKeys.pairingOnlineOnlyToggle));
    await tester.pump();
    expect(find.byKey(AppKeys.pairingWorkspaceHeader('wsB')), findsOneWidget);
  });
}
