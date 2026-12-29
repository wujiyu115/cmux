import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/widgets/git/git_scm_primary_action.dart';

GitFileChange _change(String path, {bool staged = false}) =>
    GitFileChange(path: path, kind: GitChangeKind.modified, staged: staged);

GitRepoStatus _status({
  String? branch = 'main',
  String? upstream = 'origin/main',
  int ahead = 0,
  int behind = 0,
  List<GitFileChange> staged = const [],
  List<GitFileChange> unstaged = const [],
  bool isRepository = true,
}) => GitRepoStatus(
  isRepository: isRepository,
  branch: branch,
  upstream: upstream,
  ahead: ahead,
  behind: behind,
  staged: staged,
  unstaged: unstaged,
);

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
  await tester.pumpAndSettle();
}

void main() {
  group('resolveScmPrimaryAction', () {
    test('conflicts win over staged and unstaged changes', () {
      final action = resolveScmPrimaryAction(
        _status(
          staged: [_change('a.dart', staged: true)],
          unstaged: [
            _change('b.dart'),
            const GitFileChange(
              path: 'c.dart',
              kind: GitChangeKind.conflicted,
              staged: false,
            ),
          ],
        ),
      );
      expect(action.kind, ScmPrimaryActionKind.resolveConflicts);
      expect(action.enabled, isTrue);
    });

    test('staged changes commit only what is staged', () {
      final action = resolveScmPrimaryAction(
        _status(
          staged: [_change('a.dart', staged: true)],
          unstaged: [_change('b.dart')],
        ),
      );
      expect(action.kind, ScmPrimaryActionKind.commitStaged);
      expect(action.enabled, isTrue);
      expect(action.stagedCount, 1);
    });

    test('unstaged-only tree offers staging everything', () {
      final action = resolveScmPrimaryAction(
        _status(unstaged: [_change('b.dart')]),
      );
      expect(action.kind, ScmPrimaryActionKind.stageAll);
      expect(action.enabled, isTrue);
    });

    test('clean tree without upstream publishes', () {
      final action = resolveScmPrimaryAction(_status(upstream: null));
      expect(action.kind, ScmPrimaryActionKind.publish);
      expect(action.enabled, isTrue);
    });

    test('detached HEAD cannot publish', () {
      final action = resolveScmPrimaryAction(
        _status(branch: null, upstream: null),
      );
      expect(action.kind, ScmPrimaryActionKind.publish);
      expect(action.enabled, isFalse);
    });

    test('diverged branch is a manual state, never an action', () {
      final action = resolveScmPrimaryAction(_status(ahead: 2, behind: 1));
      expect(action.kind, ScmPrimaryActionKind.diverged);
      expect(action.enabled, isFalse);
      expect(action.ahead, 2);
      expect(action.behind, 1);
    });

    test('behind only fast-forward pulls', () {
      final action = resolveScmPrimaryAction(_status(behind: 3));
      expect(action.kind, ScmPrimaryActionKind.pullFastForward);
      expect(action.enabled, isTrue);
    });

    test('ahead only pushes', () {
      final action = resolveScmPrimaryAction(_status(ahead: 4));
      expect(action.kind, ScmPrimaryActionKind.push);
      expect(action.enabled, isTrue);
    });

    test('in-sync branch reports synced and disables the button', () {
      final action = resolveScmPrimaryAction(_status());
      expect(action.kind, ScmPrimaryActionKind.synced);
      expect(action.enabled, isFalse);
    });
  });

  group('ScmPrimaryActionBar', () {
    Future<void> pumpBar(
      WidgetTester tester,
      ScmPrimaryAction action, {
      bool busy = false,
      VoidCallback? onResolveConflicts,
      VoidCallback? onCommit,
      VoidCallback? onStageAll,
      VoidCallback? onPublish,
      VoidCallback? onPush,
      VoidCallback? onPullFastForward,
    }) => _pump(
      tester,
      ScmPrimaryActionBar(
        action: action,
        busy: busy,
        onResolveConflicts: onResolveConflicts ?? () {},
        onCommit: onCommit ?? () {},
        onStageAll: onStageAll ?? () {},
        onPublish: onPublish ?? () {},
        onPush: onPush ?? () {},
        onPullFastForward: onPullFastForward ?? () {},
      ),
    );

    FilledButton buttonOf(WidgetTester tester) => tester.widget<FilledButton>(
      find.byKey(const Key('scm-primary-action')),
    );

    testWidgets('conflict prompt takes precedence and opens combined diff', (
      tester,
    ) async {
      var resolved = 0;
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.resolveConflicts,
          enabled: true,
          stagedCount: 2,
        ),
        onResolveConflicts: () => resolved++,
      );

      expect(find.text('Resolve conflicts'), findsOneWidget);
      expect(find.text('Resolve conflicts before committing.'), findsOneWidget);
      expect(find.text('Commit staged (2)'), findsNothing);

      await tester.tap(find.byKey(const Key('scm-primary-action')));
      await tester.pump();
      expect(resolved, 1);
    });

    testWidgets('staged changes show commit with staged count', (tester) async {
      var committed = 0;
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.commitStaged,
          enabled: true,
          stagedCount: 3,
        ),
        onCommit: () => committed++,
      );

      expect(find.text('Commit staged (3)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('scm-primary-action')));
      await tester.pump();
      expect(committed, 1);
    });

    testWidgets('unstaged-only offers stage all', (tester) async {
      var staged = 0;
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.stageAll,
          enabled: true,
        ),
        onStageAll: () => staged++,
      );

      expect(find.text('Stage all changes'), findsOneWidget);
      await tester.tap(find.byKey(const Key('scm-primary-action')));
      await tester.pump();
      expect(staged, 1);
    });

    testWidgets('clean tree states map to publish / ff pull / push', (
      tester,
    ) async {
      var published = 0;
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.publish,
          enabled: true,
        ),
        onPublish: () => published++,
      );
      expect(find.text('Publish branch'), findsOneWidget);
      await tester.tap(find.byKey(const Key('scm-primary-action')));
      await tester.pump();
      expect(published, 1);

      var pulled = 0;
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.pullFastForward,
          enabled: true,
        ),
        onPullFastForward: () => pulled++,
      );
      expect(find.text('Pull (fast-forward)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('scm-primary-action')));
      await tester.pump();
      expect(pulled, 1);

      var pushed = 0;
      await pumpBar(
        tester,
        const ScmPrimaryAction(kind: ScmPrimaryActionKind.push, enabled: true),
        onPush: () => pushed++,
      );
      expect(find.text('Push'), findsOneWidget);
      await tester.tap(find.byKey(const Key('scm-primary-action')));
      await tester.pump();
      expect(pushed, 1);
    });

    testWidgets('diverged shows hint with a disabled button', (tester) async {
      var calls = 0;
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.diverged,
          enabled: false,
          ahead: 1,
          behind: 1,
        ),
        onPush: () => calls++,
        onPullFastForward: () => calls++,
      );

      expect(find.text('Diverged — needs attention'), findsOneWidget);
      expect(
        find.textContaining('no automatic merge or force push'),
        findsOneWidget,
      );
      expect(buttonOf(tester).onPressed, isNull);
      await tester.tap(find.byKey(const Key('scm-primary-action')));
      await tester.pump();
      expect(calls, 0);
    });

    testWidgets('synced shows a disabled up-to-date button', (tester) async {
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.synced,
          enabled: false,
        ),
      );

      expect(find.text('Up to date'), findsOneWidget);
      expect(buttonOf(tester).onPressed, isNull);
    });

    testWidgets('busy disables actionable states', (tester) async {
      await pumpBar(
        tester,
        const ScmPrimaryAction(
          kind: ScmPrimaryActionKind.commitStaged,
          enabled: true,
          stagedCount: 1,
        ),
        busy: true,
      );

      expect(buttonOf(tester).onPressed, isNull);
    });
  });
}
