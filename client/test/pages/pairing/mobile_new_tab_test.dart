import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/pages/pairing/mobile_new_tab.dart';
import 'package:teampilot/theme/app_theme.dart';
import 'package:teampilot/theme/app_typography_scale.dart';

class _Recorder {
  final modeChanges = <PaneMode?>[];
  String? value;
  bool returned = false;
}

Widget _wrap(Widget child) {
  final theme = buildDarkTheme();
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme,
    home: TpTheme(
      data: TpThemeData.fromColorScheme(
        theme.colorScheme,
        scale: 1.0,
        controlScale: AppTypographyScale.standard.multiplier,
      ),
      child: child,
    ),
  );
}

/// Opens the sheet from a screen that owns the callback and the returned
/// launch value, since a modal route cannot hand its result back to itself.
Future<_Recorder> _open(
  WidgetTester tester, {
  Map<String, PaneMode> defaults = const {},
  bool supportsCli = true,
  PaneMode? initialMode,
}) async {
  final recorder = _Recorder();
  await tester.pumpWidget(
    _wrap(
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                final value = await pickMobileLaunch(
                  context,
                  defaults: defaults,
                  supportsCli: supportsCli,
                  initialMode: initialMode,
                  onModeChanged: recorder.modeChanges.add,
                );
                recorder.value = value;
                recorder.returned = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return recorder;
}

Future<void> _tapRow(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapSegment(WidgetTester tester, String label) async {
  final finder = find.descendant(
    of: find.byType(TpSegmentedControl),
    matching: find.text(label),
  );
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _modeInRow(String agent, String label) => find.descendant(
  of: find.byKey(mobileNewTabAgentKey(agent)),
  matching: find.text(label),
);

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  testWidgets('plain shell option returns terminal', (tester) async {
    final rec = await _open(tester);

    expect(find.text(l.newTabTitle), findsOneWidget);
    expect(find.text(l.newTabPlainShell), findsOneWidget);

    await _tapRow(tester, mobileNewTabPlainShellKey);

    expect(rec.returned, isTrue);
    expect(rec.value, 'terminal');
    expect(rec.modeChanges, isEmpty);
  });

  testWidgets('dismissing the sheet returns null', (tester) async {
    final rec = await _open(tester);

    await tester.tap(find.byTooltip(l.close));
    await tester.pumpAndSettle();

    expect(rec.returned, isTrue);
    expect(rec.value, isNull);
  });

  testWidgets('missing defaults inherit chat and return legacy agent names', (
    tester,
  ) async {
    final rec = await _open(tester);

    // Inheritance stays distinct from a local Chat override even if all match.
    expect(find.text(l.newTabFollowHost), findsOneWidget);
    expect(find.byType(TpSegmentedControl), findsOneWidget);
    for (final agent in newTabAgents) {
      expect(find.byKey(mobileNewTabAgentKey(agent)), findsOneWidget);
    }
    expect(_modeInRow('claude', l.newPaneModeChat), findsOneWidget);
    expect(_modeInRow('codex', l.newPaneModeChat), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(mobileNewTabPlainShellKey),
        matching: find.text(l.newPaneModeTerminal),
      ),
      findsOneWidget,
    );

    await _tapRow(tester, mobileNewTabAgentKey('claude'));

    // Legacy launch payload: the bare agent id, no `cli:` prefix.
    expect(rec.value, 'claude');
    expect(rec.modeChanges, isEmpty);
  });

  testWidgets('mixed defaults inherit per agent and show follow host', (
    tester,
  ) async {
    final rec = await _open(
      tester,
      defaults: const {'claude': PaneMode.terminal, 'codex': PaneMode.chat},
    );

    expect(find.text(l.newTabFollowHost), findsOneWidget);
    expect(_modeInRow('claude', l.newPaneModeTerminal), findsOneWidget);
    expect(_modeInRow('codex', l.newPaneModeChat), findsOneWidget);
    expect(_modeInRow('pi', l.newPaneModeChat), findsOneWidget);

    await _tapRow(tester, mobileNewTabAgentKey('claude'));

    expect(rec.value, 'cli:claude');
    expect(rec.modeChanges, isEmpty);
  });

  testWidgets('missing default stays chat even when another agent defaults '
      'to terminal', (tester) async {
    final rec = await _open(
      tester,
      defaults: const {'claude': PaneMode.terminal},
    );

    await _tapRow(tester, mobileNewTabAgentKey('codex'));

    expect(rec.value, 'codex');
  });

  testWidgets('explicit mode applies to every agent and reports changes', (
    tester,
  ) async {
    final rec = await _open(
      tester,
      defaults: const {'claude': PaneMode.chat},
      initialMode: PaneMode.terminal,
    );

    expect(find.text(l.newTabFollowHost), findsOneWidget);
    expect(_modeInRow('claude', l.newPaneModeTerminal), findsOneWidget);
    expect(_modeInRow('codex', l.newPaneModeTerminal), findsOneWidget);
    expect(_modeInRow('omp', l.newPaneModeTerminal), findsOneWidget);

    await _tapSegment(tester, l.newPaneModeChat);

    expect(rec.modeChanges, [PaneMode.chat]);
    expect(_modeInRow('claude', l.newPaneModeChat), findsOneWidget);
    expect(_modeInRow('codex', l.newPaneModeChat), findsOneWidget);
    expect(_modeInRow('omp', l.newPaneModeChat), findsOneWidget);

    await _tapRow(tester, mobileNewTabAgentKey('codex'));

    expect(rec.value, 'codex');
  });

  testWidgets('terminal segment returns cli-prefixed agent launches', (
    tester,
  ) async {
    final rec = await _open(tester);

    await _tapSegment(tester, l.newPaneModeTerminal);

    expect(rec.modeChanges, [PaneMode.terminal]);
    expect(_modeInRow('claude', l.newPaneModeTerminal), findsOneWidget);
    expect(_modeInRow('omp', l.newPaneModeTerminal), findsOneWidget);

    await _tapRow(tester, mobileNewTabAgentKey('claude'));

    expect(rec.value, 'cli:claude');
  });

  testWidgets('follow host resets to inherited mixed defaults', (tester) async {
    final rec = await _open(
      tester,
      defaults: const {'claude': PaneMode.terminal, 'codex': PaneMode.chat},
      initialMode: PaneMode.terminal,
    );

    expect(find.text(l.newTabFollowHost), findsOneWidget);
    expect(_modeInRow('claude', l.newPaneModeTerminal), findsOneWidget);
    expect(_modeInRow('codex', l.newPaneModeTerminal), findsOneWidget);

    await _tapSegment(tester, l.newPaneModeChat);
    expect(rec.modeChanges, [PaneMode.chat]);
    expect(_modeInRow('claude', l.newPaneModeChat), findsOneWidget);

    await _tapSegment(tester, l.newTabFollowHost);
    expect(rec.modeChanges, [PaneMode.chat, null]);
    expect(_modeInRow('claude', l.newPaneModeTerminal), findsOneWidget);
    expect(_modeInRow('codex', l.newPaneModeChat), findsOneWidget);

    await _tapRow(tester, mobileNewTabAgentKey('claude'));

    // Back to inherited terminal for Claude.
    expect(rec.value, 'cli:claude');
  });

  testWidgets('supportsCli false hides the switch and only launches chat '
      'agents', (tester) async {
    final rec = await _open(
      tester,
      defaults: const {'claude': PaneMode.terminal},
      initialMode: PaneMode.terminal,
      supportsCli: false,
    );

    expect(find.byType(TpSegmentedControl), findsNothing);
    expect(find.text(l.newTabFollowHost), findsNothing);
    for (final agent in newTabAgents) {
      expect(_modeInRow(agent, l.newPaneModeChat), findsOneWidget);
    }

    await _tapRow(tester, mobileNewTabAgentKey('claude'));

    expect(rec.value, 'claude');
    expect(rec.modeChanges, isEmpty);
  });

  testWidgets('supportsCli false keeps the standalone plain shell', (
    tester,
  ) async {
    final rec = await _open(tester, supportsCli: false);

    await _tapRow(tester, mobileNewTabPlainShellKey);

    expect(rec.value, 'terminal');
  });

  testWidgets('search filters agents, keeps plain shell and reports no '
      'matches', (tester) async {
    final rec = await _open(tester);

    await tester.enterText(find.byKey(mobileNewTabSearchKey), 'codex');
    await tester.pumpAndSettle();
    expect(find.byKey(mobileNewTabAgentKey('codex')), findsOneWidget);
    expect(find.byKey(mobileNewTabAgentKey('claude')), findsNothing);
    expect(find.byKey(mobileNewTabPlainShellKey), findsOneWidget);

    await tester.enterText(find.byKey(mobileNewTabSearchKey), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text(l.newTabNoMatches), findsOneWidget);
    for (final agent in newTabAgents) {
      expect(find.byKey(mobileNewTabAgentKey(agent)), findsNothing);
    }
    expect(find.byKey(mobileNewTabPlainShellKey), findsOneWidget);

    await tester.enterText(find.byKey(mobileNewTabSearchKey), 'oh my');
    await tester.pumpAndSettle();
    expect(find.byKey(mobileNewTabAgentKey('omp')), findsOneWidget);
    expect(find.byKey(mobileNewTabAgentKey('claude')), findsNothing);

    await _tapRow(tester, mobileNewTabAgentKey('omp'));

    expect(rec.value, 'omp');
  });

  testWidgets('narrow phone with the keyboard up stays usable', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
    });

    final rec = await _open(
      tester,
      defaults: const {'claude': PaneMode.terminal, 'codex': PaneMode.chat},
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(mobileNewTabSearchKey), findsOneWidget);
    expect(find.byKey(mobileNewTabPlainShellKey), findsOneWidget);

    await _tapRow(tester, mobileNewTabAgentKey('claude'));

    expect(rec.value, 'cli:claude');
  });

  testWidgets('landscape layout stays usable', (tester) async {
    tester.view.physicalSize = const Size(740, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = await _open(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(l.newTabTitle), findsOneWidget);
    expect(find.byKey(mobileNewTabPlainShellKey), findsOneWidget);

    await _tapRow(tester, mobileNewTabPlainShellKey);

    expect(rec.value, 'terminal');
  });
}
