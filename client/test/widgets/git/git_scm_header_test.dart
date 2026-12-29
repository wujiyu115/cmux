import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/widgets/git/git_scm_header.dart';
import 'package:teampilot/widgets/git/git_scm_tab_bar.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 320,
}) async {
  final theme = ThemeData(useMaterial3: true);
  await tester.pumpWidget(
    TpTheme(
      data: TpThemeData.fromColorScheme(theme.colorScheme, scale: 1.0),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: theme,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  );
  // The busy header has an indeterminate progress indicator.
  await tester.pump();
}

ScmHeader _header({
  String? branch = 'feature/very-long-branch-name-for-narrow-rail-safety',
  String? upstream =
      'origin/feature/very-long-branch-name-for-narrow-rail-safety',
  int ahead = 0,
  int behind = 0,
  bool busy = false,
  bool hasConflicts = false,
  bool local = false,
  VoidCallback? onBranchTap,
  ValueChanged<ScmHeaderCommand>? onCommand,
  bool canPullFastForward = false,
  bool canPush = false,
  bool canPublish = false,
  bool canStageAll = false,
  bool canUnstageAll = false,
}) => ScmHeader(
  branch: branch,
  upstream: upstream,
  ahead: ahead,
  behind: behind,
  busy: busy,
  hasConflicts: hasConflicts,
  local: local,
  canInspect: !hasConflicts,
  onBranchTap: onBranchTap ?? () {},
  onCommand: onCommand ?? (_) {},
  canPullFastForward: canPullFastForward,
  canPush: canPush,
  canPublish: canPublish,
  canStageAll: canStageAll,
  canUnstageAll: canUnstageAll,
);

void main() {
  group('ScmHeader', () {
    testWidgets('shows branch, tracking branch and ahead/behind at 320dp', (
      tester,
    ) async {
      await _pump(tester, _header(ahead: 2, behind: 1));

      expect(
        find.text('feature/very-long-branch-name-for-narrow-rail-safety'),
        findsOneWidget,
      );
      expect(find.textContaining('Upstream: origin/feature/'), findsOneWidget);
      expect(find.textContaining('↑2 ↓1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('clean branch without upstream says so', (tester) async {
      await _pump(tester, _header(upstream: null));
      expect(find.text('No upstream'), findsOneWidget);
    });

    testWidgets('detached HEAD is labelled and still tappable', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        _header(branch: null, upstream: null, onBranchTap: () => taps++),
      );

      expect(find.text('Detached HEAD'), findsOneWidget);
      await tester.tap(find.text('Detached HEAD'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('local repository actions dispatch at narrow width', (
      tester,
    ) async {
      final commands = <ScmHeaderCommand>[];
      await _pump(
        tester,
        _header(local: true, onCommand: commands.add),
        width: 248,
      );
      for (final entry in const {
        'Manage stashes': ScmHeaderCommand.stash,
        'Cherry-pick or revert': ScmHeaderCommand.revision,
        'Review changes with Pi': ScmHeaderCommand.inspect,
        'GitHub pull requests': ScmHeaderCommand.pullRequests,
      }.entries) {
        await tester.tap(find.byKey(const Key('scm-header-menu')));
        await tester.pumpAndSettle();
        final item = find.text(entry.key).last;
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(commands.last, entry.value);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('remote roots omit local-only actions', (tester) async {
      await _pump(tester, _header());
      await tester.tap(find.byKey(const Key('scm-header-menu')));
      await tester.pumpAndSettle();
      expect(find.text('GitHub pull requests'), findsNothing);
      expect(find.text('Review changes with Pi'), findsNothing);
      expect(find.text('Manage stashes'), findsWidgets);
    });

    testWidgets('conflicts mark the branch row', (tester) async {
      await _pump(tester, _header(hasConflicts: true));
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    });

    testWidgets('busy shows a progress indicator', (tester) async {
      await _pump(tester, _header(busy: true));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('refresh button reports the refresh command', (tester) async {
      final commands = <ScmHeaderCommand>[];
      await _pump(tester, _header(onCommand: commands.add));

      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pump();
      expect(commands, [ScmHeaderCommand.refresh]);
    });

    testWidgets('overflow menu exposes publish and stage-all', (tester) async {
      final commands = <ScmHeaderCommand>[];
      await _pump(
        tester,
        _header(
          upstream: null,
          canPublish: true,
          canStageAll: true,
          onCommand: commands.add,
        ),
      );

      await tester.tap(find.byKey(const Key('scm-header-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Publish branch'), findsWidgets);
      expect(find.text('Stage all changes'), findsWidgets);

      await tester.tap(find.text('Publish branch').last);
      await tester.pumpAndSettle();
      expect(commands, [ScmHeaderCommand.publish]);

      await tester.tap(find.byKey(const Key('scm-header-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stage all changes').last);
      await tester.pumpAndSettle();
      expect(commands, [ScmHeaderCommand.publish, ScmHeaderCommand.stageAll]);
    });

    testWidgets('disabled menu entries are not actionable', (tester) async {
      final commands = <ScmHeaderCommand>[];
      await _pump(
        tester,
        _header(upstream: 'origin/main', onCommand: commands.add),
      );

      await tester.tap(find.byKey(const Key('scm-header-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Push').last);
      await tester.pumpAndSettle();
      expect(commands, isEmpty);
    });
  });

  group('ScmTabBar', () {
    testWidgets('renders three pages and reports taps', (tester) async {
      final picked = <ScmPanelTab>[];
      await _pump(
        tester,
        ScmTabBar(tab: ScmPanelTab.local, onChanged: picked.add),
      );

      expect(find.text('Changes'), findsOneWidget);
      expect(find.text('Compare'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('scm-tab-compare')));
      await tester.pump();
      expect(picked, [ScmPanelTab.compare]);

      await tester.tap(find.byKey(const Key('scm-tab-history')));
      await tester.pump();
      expect(picked, [ScmPanelTab.compare, ScmPanelTab.history]);

      await tester.tap(find.byKey(const Key('scm-tab-local')));
      await tester.pump();
      expect(picked, [
        ScmPanelTab.compare,
        ScmPanelTab.history,
        ScmPanelTab.local,
      ]);
    });

    testWidgets('stays usable in a 320dp rail without overflow', (
      tester,
    ) async {
      await _pump(
        tester,
        ScmTabBar(tab: ScmPanelTab.history, onChanged: (_) {}),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
