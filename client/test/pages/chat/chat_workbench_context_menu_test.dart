import 'package:flutter/material.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/chat/chat_workbench_context_menu.dart';

class _RecordingController extends TerminalController {
  int selectAllCalls = 0;

  @override
  Future<void> selectAll() async {
    selectAllCalls++;
  }
}

void main() {
  testWidgets('Select all delegates to the scrollback-aware controller', (
    tester,
  ) async {
    final engine = TerminalEngine(config: TerminalConfig.defaults());
    addTearDown(engine.dispose);
    final controller = _RecordingController()..attach(engine);
    addTearDown(controller.dispose);
    final theme = ThemeData();
    await tester.pumpWidget(
      TpTheme(
        data: TpThemeData.fromColorScheme(theme.colorScheme, scale: 1),
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    final menu = showChatWorkbenchTerminalContextMenu(
      context: context,
      menuContext: context,
      terminalController: controller,
      globalPosition: const Offset(50, 50),
      engine: engine,
      cellOffset: null,
      sessionRunning: true,
      onFindRequested: () {},
      onOpenLink: (_) async {},
      onExportScrollback: () async {},
      onDisconnect: () {},
      onRestart: () async {},
      workspaceId: 'test',
    );
    await tester.pumpAndSettle();
    final item = find.text(
      MaterialLocalizations.of(context).selectAllButtonLabel,
    );
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
    await menu;
    expect(controller.selectAllCalls, 1);
  });
}
