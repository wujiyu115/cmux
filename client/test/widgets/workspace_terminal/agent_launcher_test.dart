import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/session_preferences_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/repositories/session_preferences_repository.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_launcher.dart';

void main() {
  Future<SessionPreferencesCubit> makeCubit() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    return SessionPreferencesCubit(
      repository: SessionPreferencesRepository(prefs),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  AgentLaunch? result;

  Future<void> openPicker(
    WidgetTester tester, {
    required SessionPreferencesCubit cubit,
    Widget? board,
    bool local = false,
    bool newTab = true,
  }) async {
    result = null;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await chooseAgent(
                    context,
                    cubit,
                    board,
                    local,
                    newTab: newTab,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(TpDialog).first));

  Future<void> tapButtonIn(WidgetTester tester, Key key) async {
    final button = find.descendant(
      of: find.byKey(key),
      matching: find.byType(TpButton),
    );
    await tester.tap(button.first);
    await settle(tester);
  }

  testWidgets('new tab lists plain terminal first, five localized agents', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    await openPicker(tester, cubit: cubit);
    final l = l10nOf(tester);

    expect(find.text(l.newTabTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('new-tab-search')), findsOneWidget);

    final plain = find.byKey(const ValueKey('new-tab-plain-shell'));
    expect(plain, findsOneWidget);
    expect(find.text(l.newTabPlainShell), findsOneWidget);

    for (final agent in NativeChatCommand.values) {
      expect(
        find.byKey(ValueKey('new-tab-agent-${agent.executable}')),
        findsOneWidget,
        reason: 'missing row for ${agent.executable}',
      );
    }
    expect(find.text(l.agentCliFamilyPi), findsOneWidget);
    expect(find.text(l.agentCliFamilyOpencode), findsOneWidget);
    expect(find.text(l.agentCliFamilyOhMyPi), findsOneWidget);
    expect(find.text(l.agentCliFamilyCodex), findsOneWidget);
    expect(find.text(l.agentCliFamilyClaude), findsOneWidget);

    final firstAgent = find.byKey(
      ValueKey('new-tab-agent-${NativeChatCommand.values.first.executable}'),
    );
    expect(
      tester.getTopLeft(plain).dy,
      lessThan(tester.getTopLeft(firstAgent).dy),
    );

    // Default mode marker per agent row.
    expect(find.text(l.mobileAgentDefault), findsNWidgets(5));
  });

  testWidgets('new tab search filters rows and reports no matches', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    await openPicker(tester, cubit: cubit);
    final l = l10nOf(tester);

    await tester.enterText(
      find.byKey(const ValueKey('new-tab-search')),
      'codex',
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('new-tab-agent-codex')), findsOneWidget);
    expect(find.byKey(const ValueKey('new-tab-agent-claude')), findsNothing);
    expect(find.byKey(const ValueKey('new-tab-plain-shell')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('new-tab-search')),
      'terminal',
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('new-tab-plain-shell')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('new-tab-search')),
      'zzz-no-such-agent',
    );
    await settle(tester);
    expect(find.text(l.newTabNoMatches), findsOneWidget);
    for (final agent in NativeChatCommand.values) {
      expect(
        find.byKey(ValueKey('new-tab-agent-${agent.executable}')),
        findsNothing,
      );
    }
  });

  testWidgets('submit search launches matching agent with its default', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    await cubit.setAgentView('codex', PaneMode.chat);
    await openPicker(tester, cubit: cubit);
    await tester.enterText(
      find.byKey(const ValueKey('new-tab-search')),
      'CODEX',
    );
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(result?.command, NativeChatCommand.codex.setting);
    expect(result?.mode, PaneMode.chat);
  });

  testWidgets('plain terminal launches an empty command in terminal mode', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    await openPicker(tester, cubit: cubit);

    await tester.tap(find.byKey(const ValueKey('new-tab-plain-shell')));
    await settle(tester);
    expect(result, isNotNull);
    expect(result!.command, '');
    expect(result!.mode, PaneMode.terminal);
    expect(result!.profile, isNull);
  });

  testWidgets('row tap and Enter launch the preferred per-agent mode', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    await cubit.setAgentView('codex', PaneMode.chat);

    await openPicker(tester, cubit: cubit);
    await tester.tap(find.byKey(const ValueKey('new-tab-agent-codex')));
    await settle(tester);
    expect(result, isNotNull);
    expect(result!.command, NativeChatCommand.codex.setting);
    expect(result!.mode, PaneMode.chat);
    expect(result!.profile, isNull);

    // Enter on a focused row uses the same preference-driven launch.
    await openPicker(tester, cubit: cubit);
    final row = find.byKey(const ValueKey('new-tab-agent-claude'));
    final focus = tester.widget<Focus>(
      find.descendant(of: row, matching: find.byType(Focus)).first,
    );
    focus.focusNode!.requestFocus();
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(result, isNotNull);
    expect(result!.command, NativeChatCommand.claude.executable);
    expect(result!.mode, PaneMode.terminal);
    expect(result!.profile, isNull);
    expect(cubit.state.preferences.agentView('claude'), PaneMode.terminal);
  });

  testWidgets('direct Chat and Terminal buttons launch one-off, no pref write', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    // Default preference for claude is terminal; one-off Chat must not change it.
    final prefs = await SharedPreferences.getInstance();
    final beforeState = cubit.state.preferences.agentViews;
    final beforeStored = prefs.getString(
      SessionPreferencesRepository.storageKey,
    );

    await openPicker(tester, cubit: cubit);
    await tapButtonIn(tester, const ValueKey('new-tab-agent-chat-claude'));
    expect(result, isNotNull);
    expect(result!.command, NativeChatCommand.claude.setting);
    expect(result!.mode, PaneMode.chat);
    expect(result!.profile, isNull);

    await openPicker(tester, cubit: cubit);
    await tapButtonIn(tester, const ValueKey('new-tab-agent-terminal-codex'));
    expect(result, isNotNull);
    expect(result!.command, NativeChatCommand.codex.executable);
    expect(result!.mode, PaneMode.terminal);
    expect(result!.profile, isNull);

    expect(cubit.state.preferences.agentViews, beforeState);
    expect(cubit.state.preferences.agentView('claude'), PaneMode.terminal);
    expect(cubit.state.preferences.agentView('codex'), PaneMode.terminal);
    expect(
      prefs.getString(SessionPreferencesRepository.storageKey),
      beforeStored,
    );
  });

  testWidgets('new tab keeps board and profiles below the agent rows', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    final board = const SizedBox(
      key: ValueKey('test-board'),
      height: 40,
      child: Text('board content'),
    );
    await openPicker(tester, cubit: cubit, board: board);
    final l = l10nOf(tester);

    expect(find.text(l.agentBoard), findsOneWidget);
    final lastAgent = find.byKey(
      ValueKey('new-tab-agent-${NativeChatCommand.values.last.executable}'),
    );
    expect(
      tester.getTopLeft(find.text(l.agentBoard)).dy,
      greaterThan(tester.getTopLeft(lastAgent).dy),
    );
    await tester.ensureVisible(find.text(l.agentBoard));
    await tester.tap(find.text(l.agentBoard));
    await settle(tester);
    expect(find.byKey(const ValueKey('test-board')), findsOneWidget);
  });

  testWidgets('non-new-tab launcher still persists per-agent mode', (
    tester,
  ) async {
    final cubit = await makeCubit();
    addTearDown(cubit.close);
    await openPicker(tester, cubit: cubit, newTab: false);
    final l = l10nOf(tester);

    expect(find.text(l.chatLaunchAgent), findsOneWidget);
    expect(find.text(l.agentBoard), findsNothing);

    final firstRow = find.byType(TpSegmentedControl).first;
    final chatSegment = find.descendant(
      of: firstRow,
      matching: find.text(l.chatNative),
    );
    await tester.tap(chatSegment);
    await settle(tester);

    final firstExecutable = NativeChatCommand.values.first.executable;
    expect(cubit.state.preferences.agentView(firstExecutable), PaneMode.chat);
    final prefs = await SharedPreferences.getInstance();
    final stored =
        prefs.getString(SessionPreferencesRepository.storageKey) ?? '{}';
    final decoded = jsonDecode(stored) as Map<String, Object?>;
    expect(
      (decoded['agentViews'] as Map<String, Object?>)[firstExecutable],
      PaneMode.chat.wire,
    );
  });
}
