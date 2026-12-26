import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/session_inbox_item.dart';
import 'package:teampilot/widgets/notification/session_inbox_panel.dart';
import 'package:teampilot/widgets/notification/session_signal_badge.dart';

final _l = lookupAppLocalizations(const Locale('en'));
final _atMs = DateTime(2024, 5, 6, 9, 30).millisecondsSinceEpoch;

SessionInboxItem _item({
  String id = 'a',
  String workspaceId = 'ws-a',
  String workspace = 'teampilot',
  String title = 'Fix inbox filters',
  bool chat = true,
  SessionSignal signal = SessionSignal.completed,
  int? atMs,
}) => SessionInboxItem(
  id: id,
  workspaceId: workspaceId,
  workspace: workspace,
  title: title,
  chat: chat,
  signal: signal,
  atMs: atMs ?? _atMs,
);

Widget _wrap({required Widget child, double width = 360, double height = 560}) {
  final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo);
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: ThemeData(colorScheme: scheme, useMaterial3: true),
    home: TpTheme(
      data: TpThemeData.fromColorScheme(scheme, scale: 1),
      child: Scaffold(
        body: Center(
          child: SizedBox(width: width, height: height, child: child),
        ),
      ),
    ),
  );
}

class _PanelCalls {
  final opened = <String>[];
  final toggled = <String>[];
  int markAll = 0;
  int clearRead = 0;
}

Future<_PanelCalls> _pump(
  WidgetTester tester, {
  required List<SessionInboxItem> items,
  bool mobile = false,
  bool enabled = true,
  Set<String> readKeys = const {},
  String? selectedId,
  double width = 360,
  double height = 560,
  _PanelCalls? calls,
}) async {
  final recorded = calls ?? _PanelCalls();
  await tester.pumpWidget(
    _wrap(
      width: width,
      height: height,
      child: SessionInboxPanel(
        items: items,
        mobile: mobile,
        enabled: enabled,
        readKeys: readKeys,
        selectedId: selectedId,
        onOpen: (item) => recorded.opened.add(item.id),
        onToggleRead: (item) => recorded.toggled.add(item.id),
        onMarkAllRead: () => recorded.markAll++,
        onClearRead: () => recorded.clearRead++,
      ),
    ),
  );
  return recorded;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('unread rules', () {
    test('needs input is always unread and running is never unread', () {
      final pending = _item(signal: SessionSignal.pending);
      expect(sessionInboxIsUnread(pending, const {}), isTrue);
      expect(sessionInboxIsUnread(pending, {pending.eventKey}), isTrue);

      final running = _item(signal: SessionSignal.running);
      expect(sessionInboxIsUnread(running, const {}), isFalse);
      expect(sessionInboxIsUnread(running, {running.eventKey}), isFalse);
    });

    test('settled row is unread until its event key is read', () {
      final item = _item(signal: SessionSignal.completed);
      expect(sessionInboxIsUnread(item, const {}), isTrue);
      expect(sessionInboxIsUnread(item, {item.eventKey}), isFalse);
    });
  });

  testWidgets('shows the empty state when there are no items', (tester) async {
    await _pump(tester, items: const []);

    expect(find.text(_l.inboxEmpty), findsOneWidget);
    expect(find.byType(SessionSignalBadge), findsNothing);
    expect(find.text(_l.inboxSearch), findsOneWidget);
    expect(find.byTooltip(_l.notificationMarkAllRead), findsOneWidget);
    expect(find.byTooltip(_l.inboxClearRead), findsOneWidget);
  });

  testWidgets(
    'renders rows with metadata and never lets pending/running mark read',
    (tester) async {
      final pending = _item(
        id: 'p',
        title: 'Waiting on approval',
        signal: SessionSignal.pending,
        workspace: 'api',
      );
      final running = _item(
        id: 'r',
        title: 'Running build',
        signal: SessionSignal.running,
        chat: false,
        workspace: 'web',
      );
      final settled = _item(
        id: 's',
        title: 'Done task',
        signal: SessionSignal.completed,
        workspace: 'docs',
      );
      final read = _item(
        id: 'k',
        title: 'Old task',
        signal: SessionSignal.completed,
        workspace: 'old',
      );
      await _pump(
        tester,
        items: [pending, running, settled, read],
        readKeys: {read.eventKey},
      );

      expect(find.text('Waiting on approval'), findsOneWidget);
      expect(find.text('Running build'), findsOneWidget);
      expect(find.text('Done task'), findsOneWidget);
      expect(find.text('api'), findsOneWidget);
      expect(find.byType(SessionSignalBadge), findsNWidgets(4));
      expect(find.byIcon(Icons.forum_outlined), findsNWidgets(3));
      expect(find.byIcon(Icons.terminal), findsOneWidget);

      // Unread dots: pending + unread settled only (not running, not read).
      expect(
        find.byKey(const ValueKey('session-inbox-unread-p')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('session-inbox-unread-r')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('session-inbox-unread-s')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('session-inbox-unread-k')),
        findsNothing,
      );

      // Only settled rows expose the read toggle.
      expect(find.byTooltip(_l.inboxMarkRead), findsOneWidget);
      expect(find.byTooltip(_l.inboxMarkUnread), findsOneWidget);
    },
  );

  testWidgets('read toggle and row tap report the tapped item', (tester) async {
    final unread = _item(
      id: 'u',
      title: 'Needs review',
      signal: SessionSignal.completed,
    );
    final read = _item(
      id: 'r',
      title: 'Already seen',
      signal: SessionSignal.completed,
    );
    final calls = await _pump(
      tester,
      items: [unread, read],
      readKeys: {read.eventKey},
    );

    await tester.tap(find.byTooltip(_l.inboxMarkRead));
    await tester.pump();
    expect(calls.toggled, ['u']);

    await tester.tap(find.byTooltip(_l.inboxMarkUnread));
    await tester.pump();
    expect(calls.toggled, ['u', 'r']);

    await tester.tap(find.text('Needs review'));
    await tester.pump();
    expect(calls.opened, ['u']);
  });

  testWidgets('toolbar actions call back and stay inert when disabled', (
    tester,
  ) async {
    final calls = await _pump(tester, items: [_item()]);

    await tester.tap(find.byTooltip(_l.notificationMarkAllRead));
    await tester.tap(find.byTooltip(_l.inboxClearRead));
    await tester.pump();
    expect(calls.markAll, 1);
    expect(calls.clearRead, 1);

    await _pump(tester, items: [_item()], enabled: false, calls: calls);
    await tester.tap(
      find.byTooltip(_l.notificationMarkAllRead),
      warnIfMissed: false,
    );
    await tester.tap(find.byTooltip(_l.inboxClearRead), warnIfMissed: false);
    await tester.tap(find.text('Fix inbox filters'), warnIfMissed: false);
    await tester.pump();
    expect(calls.markAll, 1);
    expect(calls.clearRead, 1);
    expect(calls.opened, isEmpty);
  });

  testWidgets('chips filter by needs you, unread and running', (tester) async {
    final pending = _item(
      id: 'p',
      title: 'Pending task',
      signal: SessionSignal.pending,
    );
    final running = _item(
      id: 'r',
      title: 'Running task',
      signal: SessionSignal.running,
    );
    final done = _item(
      id: 'd',
      title: 'Done task',
      signal: SessionSignal.completed,
    );
    await _pump(tester, items: [pending, running, done]);

    Future<void> tapChip(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tapChip(_l.inboxNeedsYou);
    expect(find.text('Pending task'), findsOneWidget);
    expect(find.text('Running task'), findsNothing);
    expect(find.text('Done task'), findsNothing);

    await tapChip(_l.inboxRunning);
    expect(find.text('Running task'), findsOneWidget);
    expect(find.text('Pending task'), findsNothing);

    await tapChip(_l.inboxUnread);
    expect(find.text('Pending task'), findsOneWidget);
    expect(find.text('Done task'), findsOneWidget);
    expect(find.text('Running task'), findsNothing);

    await tapChip(_l.inboxAll);
    expect(find.text('Pending task'), findsOneWidget);
    expect(find.text('Running task'), findsOneWidget);
    expect(find.text('Done task'), findsOneWidget);
  });

  testWidgets('search matches title or workspace and reports no matches', (
    tester,
  ) async {
    await _pump(
      tester,
      items: [
        _item(id: 'a', title: 'Refactor inbox', workspace: 'teampilot'),
        _item(id: 'b', title: 'Ship release', workspace: 'panel'),
      ],
    );

    await tester.enterText(find.byType(TextField), 'refactor');
    await tester.pumpAndSettle();
    expect(find.text('Refactor inbox'), findsOneWidget);
    expect(find.text('Ship release'), findsNothing);

    await tester.enterText(find.byType(TextField), 'panel');
    await tester.pumpAndSettle();
    expect(find.text('Ship release'), findsOneWidget);
    expect(find.text('Refactor inbox'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text(_l.inboxNoMatches), findsOneWidget);
  });

  testWidgets('selected row is highlighted and layout fits narrow widths', (
    tester,
  ) async {
    final items = [
      _item(
        id: 'a',
        title: 'A very long session title that must truncate',
        signal: SessionSignal.pending,
        workspace: 'a very long workspace name',
      ),
      _item(
        id: 'b',
        title: 'Running something long',
        signal: SessionSignal.running,
        chat: false,
      ),
      _item(id: 'c', title: 'Settled work', signal: SessionSignal.completed),
    ];

    for (final mobile in [false, true]) {
      for (final width in [190.0, 240.0, 320.0, 430.0]) {
        await _pump(
          tester,
          items: items,
          mobile: mobile,
          width: width,
          height: 420,
          selectedId: 'b',
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'mobile=$mobile width=$width',
        );
      }
    }

    final selectedRow = tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(const ValueKey('session-inbox-row-b')),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(selectedRow.color, isNot(Colors.transparent));
  });

  testWidgets('mobile rows expose the same callbacks at phone width', (
    tester,
  ) async {
    final item = _item(
      id: 'm',
      title: 'Phone session',
      signal: SessionSignal.completed,
    );
    final calls = await _pump(
      tester,
      items: [item],
      mobile: true,
      width: 360,
      height: 480,
    );

    await tester.tap(find.text('Phone session'));
    await tester.pump();
    expect(calls.opened, ['m']);

    await tester.tap(find.byTooltip(_l.inboxMarkRead));
    await tester.pump();
    expect(calls.toggled, ['m']);
  });
}
