import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/session_inbox_item.dart';
import 'package:teampilot/pages/pairing/pairing_workspace_group.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/utils/ui/app_keys.dart';
import 'package:teampilot/widgets/notification/session_signal_badge.dart';

const _build = PairingSessionNode(
  workspaceId: 'wsA',
  title: 'build',
  subtitle: '/home/dev/app',
  live: true,
  paneId: 'p1',
  catalogId: 'c1',
  cols: 120,
  rows: 40,
);
const _zsh = PairingSessionNode(
  workspaceId: 'wsA',
  title: 'zsh',
  subtitle: '/home/dev/app',
  live: true,
  paneId: 'p2',
  catalogId: 'c2',
  cols: 80,
  rows: 24,
);
const _agent = PairingSessionNode(
  workspaceId: 'wsA',
  title: 'claude',
  subtitle: '/home/dev/app',
  live: true,
  paneId: 'p3',
  catalogId: 'c3',
  cols: 100,
  rows: 30,
);
const _quiet = PairingSessionNode(
  workspaceId: 'wsA',
  title: 'logs',
  subtitle: '',
  live: true,
  paneId: 'p4',
  catalogId: 'c4',
);

const _workspace = PairingWorkspaceNode(
  workspaceId: 'wsA',
  title: 'Workspace A',
  panes: [_build, _zsh, _agent, _quiet],
);

SessionInboxItem _item(String catalogId, SessionSignal signal) =>
    SessionInboxItem(
      id: 'inbox-$catalogId',
      workspaceId: 'wsA',
      workspace: 'Workspace A',
      title: 'pane $catalogId',
      chat: true,
      signal: signal,
      atMs: 1000,
    );

/// Two panes waiting on the reader, one agent running, one quiet pane, plus an
/// entry whose catalog id belongs to no pane of this workspace (stale inbox row
/// after a pane closed) — that one must not leak into the counts.
final _signals = <String, SessionInboxItem>{
  'c1': _item('c1', SessionSignal.pending),
  'c2': _item('c2', SessionSignal.pending),
  'c3': _item('c3', SessionSignal.running),
  'gone:c9': _item('c9', SessionSignal.pending),
};

void main() {
  Future<void> pumpGroup(
    WidgetTester tester, {
    Map<String, SessionInboxItem> signals = const {},
    String search = '',
    bool offline = false,
    bool pinned = false,
    String? selectedCatalogId,
    String? activatingKey,
    VoidCallback? onPin,
    VoidCallback? onNewChat,
    ValueChanged<PairingSessionNode>? onOpenNode,
    ValueChanged<PairingWorkspaceNode>? onDeleteWorkspace,
    ValueChanged<PairingSessionNode>? onDeleteNode,
    double width = 360,
    double textScale = 1.0,
  }) async {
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(
                child: PairingWorkspaceGroup(
                  workspace: _workspace,
                  search: search,
                  offline: offline,
                  pinned: pinned,
                  selectedCatalogId: selectedCatalogId,
                  activatingKey: activatingKey,
                  signals: signals,
                  onPin: onPin,
                  onNewChat: onNewChat,
                  onOpenNode: onOpenNode ?? (_) {},
                  onDeleteWorkspace: onDeleteWorkspace ?? (_) {},
                  onDeleteNode: onDeleteNode ?? (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder header() => find.byKey(AppKeys.pairingWorkspaceHeader('wsA'));

  Finder inHeader(String text) =>
      find.descendant(of: header(), matching: find.text(text));

  Finder badgeOn(String nodeKey) => find.descendant(
    of: find.byKey(AppKeys.pairingSessionNode(nodeKey)),
    matching: find.byType(SessionSignalBadge),
  );

  testWidgets('collapsed workspace advertises needs-input, running and pane '
      'counts without building pane rows', (tester) async {
    await pumpGroup(tester, signals: _signals);

    expect(header(), findsOneWidget);
    // Needs-input count (c1 + c2, the stale entry excluded), the compact
    // running indicator (c3) and the pane count kept from the old row.
    expect(inHeader('2'), findsOneWidget);
    expect(inHeader('1'), findsOneWidget);
    expect(inHeader('4'), findsOneWidget);

    // Nothing nested is mounted while collapsed.
    expect(find.byType(SessionSignalBadge), findsNothing);
    expect(find.byKey(AppKeys.pairingSessionNode('c1')), findsNothing);
    expect(find.text('build'), findsNothing);
  });

  testWidgets('a quiet workspace shows only its pane count', (tester) async {
    await pumpGroup(tester);

    expect(inHeader('4'), findsOneWidget);
    expect(inHeader('0'), findsNothing);
    expect(find.byType(SessionSignalBadge), findsNothing);
  });

  testWidgets('expanding nests compact pane rows with per-pane signal badges '
      'and geometry', (tester) async {
    await pumpGroup(tester, signals: _signals);
    await tester.tap(header());
    await tester.pumpAndSettle();

    // Geometry badges survive the compact layout.
    expect(find.text('120×40'), findsOneWidget);
    expect(find.text('80×24'), findsOneWidget);
    expect(find.text('build'), findsOneWidget);

    // One badge per signalled pane, none on the quiet pane.
    expect(find.byType(SessionSignalBadge), findsNWidgets(3));
    expect(badgeOn('c1'), findsOneWidget);
    expect(badgeOn('c2'), findsOneWidget);
    expect(badgeOn('c3'), findsOneWidget);
    expect(badgeOn('c4'), findsNothing);

    // The aggregate counter is a number, so nothing is duplicated as text.
    expect(inHeader('2'), findsOneWidget);
  });

  testWidgets('searching a pane title auto-expands and keeps that badge', (
    tester,
  ) async {
    await pumpGroup(tester, signals: _signals, search: 'build');

    expect(find.byKey(AppKeys.pairingSessionNode('c1')), findsOneWidget);
    expect(badgeOn('c1'), findsOneWidget);
    expect(find.byKey(AppKeys.pairingSessionNode('c2')), findsNothing);
    expect(find.text('zsh'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a selection opens the workspace and a later external selection '
      'reopens it after a manual collapse', (tester) async {
    await pumpGroup(tester, signals: _signals, selectedCatalogId: 'c2');
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.pairingSessionNode('c2')), findsOneWidget);
    expect(find.text('80×24'), findsOneWidget);

    await tester.tap(header());
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.pairingSessionNode('c2')), findsNothing);

    await pumpGroup(tester, signals: _signals, selectedCatalogId: 'c1');
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.pairingSessionNode('c1')), findsOneWidget);
  });

  testWidgets('pin, delete, long press and both new-tab actions still work', (
    tester,
  ) async {
    final opened = <PairingSessionNode>[];
    final closed = <PairingSessionNode>[];
    final deleted = <PairingWorkspaceNode>[];
    var pins = 0;
    var newChats = 0;
    await pumpGroup(
      tester,
      signals: _signals,
      onPin: () => pins++,
      onNewChat: () => newChats++,
      onOpenNode: opened.add,
      onDeleteNode: closed.add,
      onDeleteWorkspace: deleted.add,
    );

    await tester.tap(find.byTooltip('Pin on this device'));
    await tester.pump();
    expect(pins, 1);

    await tester.longPress(header());
    await tester.pump();
    expect(deleted, [_workspace]);

    await tester.tap(header());
    await tester.pumpAndSettle();

    await tester.tap(find.text('New tab'));
    await tester.pump();
    expect(newChats, 1);

    await tester.tap(find.byKey(AppKeys.pairingOpenTerminalButton('wsA')));
    await tester.pump();
    expect(opened.single.workspaceId, 'wsA');
    expect(opened.single.paneId, isNull);
    opened.clear();

    await tester.tap(find.byKey(AppKeys.pairingSessionNode('c1')));
    await tester.pump();
    expect(opened.single.catalogId, 'c1');

    await tester.longPress(find.byKey(AppKeys.pairingSessionNode('c3')));
    await tester.pumpAndSettle();
    expect(closed.single.catalogId, 'c3');
  });

  testWidgets('an offline host refuses pane taps and workspace deletes', (
    tester,
  ) async {
    final opened = <PairingSessionNode>[];
    final deleted = <PairingWorkspaceNode>[];
    await pumpGroup(
      tester,
      signals: _signals,
      offline: true,
      selectedCatalogId: 'c1',
      onOpenNode: opened.add,
      onDeleteWorkspace: deleted.add,
    );

    await tester.longPress(header());
    await tester.pump();
    expect(deleted, isEmpty);

    await tester.tap(
      find.byKey(AppKeys.pairingSessionNode('c1')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(opened, isEmpty);

    // The activity it could not act on is still advertised.
    expect(inHeader('2'), findsOneWidget);
  });

  testWidgets('activating a pane swaps its geometry for a spinner', (
    tester,
  ) async {
    await pumpGroup(tester, signals: _signals, activatingKey: 'c1');

    await tester.tap(header());
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('120×40'), findsNothing);
    expect(badgeOn('c1'), findsOneWidget);
  });

  testWidgets('compact rows fit a 250dp column at large text scale', (
    tester,
  ) async {
    await pumpGroup(
      tester,
      signals: _signals,
      selectedCatalogId: 'c1',
      pinned: true,
      onPin: () {},
      textScale: 2.5,
      width: 250,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Every control stays reachable and the counters stay readable.
    expect(find.byTooltip('Unpin on this device'), findsOneWidget);
    expect(find.byKey(AppKeys.pairingSessionNode('c1')), findsOneWidget);
    expect(badgeOn('c1'), findsOneWidget);
    expect(find.text('build'), findsOneWidget);
    expect(inHeader('2'), findsOneWidget);

    // Collapsing at the same size must not overflow either.
    await tester.tap(header());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(AppKeys.pairingSessionNode('c1')), findsNothing);
  });
}
