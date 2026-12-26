import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/chat/terminal_commands_dialog.dart';
import 'package:teampilot/services/terminal/terminal_command_store.dart';

typedef _Opened = ({
  AppLocalizations l10n,
  String? Function() result,
  bool Function() done,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<_Opened> open(
    WidgetTester tester,
    TerminalCommandStore store, {
    Size size = const Size(900, 700),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext hostContext;
    final theme = ThemeData(useMaterial3: true);
    await tester.pumpWidget(
      TpTheme(
        data: TpThemeData.fromColorScheme(theme.colorScheme, scale: 1.0),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          theme: theme,
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Scaffold(body: SizedBox.expand());
            },
          ),
        ),
      ),
    );
    String? result;
    var done = false;
    showDialog<String>(
      context: hostContext,
      builder: (_) => TerminalCommandsDialog(store: store),
    ).then((value) {
      result = value;
      done = true;
    });
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(TerminalCommandsDialog)),
    );
    return (l10n: l10n, result: () => result, done: () => done);
  }

  Finder saveButton(AppLocalizations l10n) => find.ancestor(
    of: find.text(l10n.terminalCommandsSave),
    matching: find.byType(TpButton),
  );

  testWidgets(
    'shows the plain-text warning, no-credential hint, and empty state',
    (tester) async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      final opened = await open(tester, store);
      final l10n = opened.l10n;

      expect(find.text(l10n.terminalCommandsTitle), findsOneWidget);
      expect(find.text(l10n.terminalCommandsPlainTextHint), findsOneWidget);
      expect(find.text(l10n.terminalCommandsPasteHint), findsOneWidget);
      expect(find.text(l10n.terminalCommandsEmpty), findsOneWidget);
      expect(find.byType(TpInput), findsOneWidget);
      expect(find.byType(TpTextarea), findsOneWidget);
    },
  );

  testWidgets('lists only this workspace commands', (tester) async {
    await TerminalCommandStore(
      prefs,
      'ws-1',
    ).save(title: 'Status', command: 'git status -sb');
    await TerminalCommandStore(
      prefs,
      'ws-2',
    ).save(title: 'Other', command: 'echo other');

    await open(tester, TerminalCommandStore(prefs, 'ws-1'));

    expect(find.text('Status'), findsOneWidget);
    expect(find.text('git status -sb'), findsOneWidget);
    expect(find.text('Other'), findsNothing);
    expect(find.text('echo other'), findsNothing);
  });

  testWidgets('saves a command typed into the keyboard-editable fields', (
    tester,
  ) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.enterText(find.byType(TpInput).at(0), 'List changed files');
    await tester.enterText(find.byType(TpTextarea), 'git diff --name-only');
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();

    final saved = store.list();
    expect(saved, hasLength(1));
    expect(saved.single.title, 'List changed files');
    expect(saved.single.command, 'git diff --name-only');
    expect(find.text('git diff --name-only'), findsOneWidget);
    // Fields are cleared so the next command starts fresh.
    expect(
      tester.widget<TpTextarea>(find.byType(TpTextarea)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('refuses a command containing a line break', (tester) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.enterText(find.byType(TpInput).at(0), 'Dangerous');
    await tester.enterText(find.byType(TpTextarea), 'pwd\necho test');
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();

    expect(find.text(l10n.terminalCommandsErrorUnsafe), findsOneWidget);
    expect(store.list(), isEmpty);
    expect(
      tester.widget<TpInput>(find.byType(TpInput)).controller!.text,
      'Dangerous',
    );
  });

  testWidgets('refuses an escape sequence in a command', (tester) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.enterText(find.byType(TpInput).at(0), 'Sneaky');
    await tester.enterText(find.byType(TpTextarea), 'ls\u001b[2J');
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();

    expect(find.text(l10n.terminalCommandsErrorUnsafe), findsOneWidget);
    expect(store.list(), isEmpty);
  });

  testWidgets('refuses over-long names and commands', (tester) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.enterText(find.byType(TpInput).at(0), 'a' * 61);
    await tester.enterText(find.byType(TpTextarea), 'ls');
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();
    expect(find.text(l10n.terminalCommandsErrorNameTooLong), findsOneWidget);

    await tester.enterText(find.byType(TpInput).at(0), 'Long command');
    await tester.enterText(find.byType(TpTextarea), 'b' * 2001);
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();
    expect(find.text(l10n.terminalCommandsErrorCommandTooLong), findsOneWidget);
    expect(store.list(), isEmpty);
  });

  testWidgets('requires a name and a command', (tester) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();
    expect(find.text(l10n.terminalCommandsErrorNameRequired), findsOneWidget);

    await tester.enterText(find.byType(TpInput).at(0), 'Name');
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();
    expect(
      find.text(l10n.terminalCommandsErrorCommandRequired),
      findsOneWidget,
    );
    expect(store.list(), isEmpty);
  });

  testWidgets('deletes a saved command', (tester) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    await store.save(title: 'Doomed', command: 'echo bye');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.tap(find.byTooltip(l10n.terminalCommandsDelete));
    await tester.pumpAndSettle();

    expect(store.list(), isEmpty);
    expect(find.text('Doomed'), findsNothing);
    expect(find.text(l10n.terminalCommandsEmpty), findsOneWidget);
  });

  testWidgets('editing loads the row into the fields and saves in place', (
    tester,
  ) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    final saved = await store.save(title: 'Old', command: 'echo old');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.tap(find.byTooltip(l10n.terminalCommandsEdit));
    await tester.pumpAndSettle();
    expect(find.text(l10n.terminalCommandsEditing), findsOneWidget);
    expect(
      tester.widget<TpInput>(find.byType(TpInput).at(0)).controller!.text,
      'Old',
    );
    expect(
      tester.widget<TpTextarea>(find.byType(TpTextarea)).controller!.text,
      'echo old',
    );

    await tester.enterText(find.byType(TpInput).at(0), 'New');
    await tester.enterText(find.byType(TpTextarea), 'echo new');
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();

    final listed = store.list();
    expect(listed, hasLength(1));
    expect(listed.single.id, saved!.id);
    expect(listed.single.title, 'New');
    expect(listed.single.command, 'echo new');
  });

  testWidgets('choosing a command returns the text only, never a submit', (
    tester,
  ) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    await store.save(title: 'Status', command: 'git status');
    final opened = await open(tester, store);

    await tester.tap(find.text('Status'));
    await tester.pumpAndSettle();

    expect(opened.done(), isTrue);
    final returned = opened.result();
    expect(returned, 'git status');
    // Nothing is appended: the caller types it, the user presses Enter.
    expect(returned!.endsWith('\n'), isFalse);
    expect(returned.endsWith('\r'), isFalse);
    expect(isTerminalCommandTextSafe(returned), isTrue);
    // The dialog is gone, so nothing else can be triggered from it.
    expect(find.byType(TerminalCommandsDialog), findsNothing);
    expect(store.list(), hasLength(1));
  });

  testWidgets('closing returns no command', (tester) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    await store.save(title: 'Status', command: 'git status');
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    await tester.tap(find.text(l10n.terminalCommandsClose));
    await tester.pumpAndSettle();

    expect(opened.done(), isTrue);
    expect(opened.result(), isNull);
  });

  testWidgets('save failures and the 30-command cap keep the list intact', (
    tester,
  ) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    for (var i = 0; i < terminalCommandMaxCount; i++) {
      await store.save(title: 'c$i', command: 'echo $i');
    }
    final opened = await open(tester, store);
    final l10n = opened.l10n;

    expect(find.text(l10n.terminalCommandsLimitReached), findsOneWidget);
    expect(tester.widget<TpButton>(saveButton(l10n)).onPressed, isNull);
    expect(store.list(), hasLength(terminalCommandMaxCount));
    final edit = find.byTooltip(l10n.terminalCommandsEdit).first;
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.text(l10n.terminalCommandsLimitReached), findsNothing);
    await tester.enterText(find.byType(TpTextarea), 'echo updated');
    await tester.ensureVisible(saveButton(l10n));
    await tester.tap(saveButton(l10n));
    await tester.pumpAndSettle();
    expect(store.list(), hasLength(terminalCommandMaxCount));
    expect(store.list().first.command, 'echo updated');
  });

  testWidgets('fits a narrow screen with a full library', (tester) async {
    final store = TerminalCommandStore(prefs, 'ws-1');
    for (var i = 0; i < terminalCommandMaxCount; i++) {
      await store.save(
        title: 'Command number $i with a deliberately long name',
        command: 'echo "a fairly long command string for row $i" | wc -c',
      );
    }
    final opened = await open(tester, store, size: const Size(360, 640));

    expect(tester.takeException(), isNull);
    expect(find.text(opened.l10n.terminalCommandsTitle), findsOneWidget);
    // The editor stays reachable at the top of the scrollable body.
    expect(find.byType(TpInput), findsOneWidget);
    expect(find.byType(TpTextarea), findsOneWidget);
    await tester.enterText(find.byType(TpInput).at(0), 'Narrow');
    await tester.enterText(find.byType(TpTextarea), 'echo narrow');
    expect(tester.takeException(), isNull);
  });
}
