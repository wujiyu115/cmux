import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/models/layout_preferences.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/git/git_change_group_model.dart';
import 'package:teampilot/widgets/git/git_change_groups.dart';

/// Never spawns a process; only serves the scripted status snapshot.
class _FakeGitService extends GitService {
  _FakeGitService(this.statusToReturn) : super();

  GitRepoStatus statusToReturn;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitRepoStatus> status(String dir) async => statusToReturn;

  @override
  Future<List<String>> branches(String dir) async => const ['main'];
}

/// Records batch + per-entry mutations instead of running git, so the
/// assertions cover the exact explicit path lists the widget supplies.
class _RecordingGitCubit extends GitCubit {
  _RecordingGitCubit() : super(service: _FakeGitService(_emptyRepo));

  final List<List<String>> stagedBatches = [];
  final List<String> stagedSingle = [];
  final List<List<String>> unstagedBatches = [];
  final List<String> unstagedSingle = [];
  final List<String> discarded = [];

  @override
  Future<void> stageFiles(List<GitFileChange> changes) async {
    stagedBatches.add([for (final c in changes) c.path]);
  }

  @override
  Future<void> unstageFiles(List<GitFileChange> changes) async {
    unstagedBatches.add([for (final c in changes) c.path]);
  }

  @override
  Future<void> stage(GitFileChange change) async {
    stagedSingle.add(change.path);
  }

  @override
  Future<void> unstage(GitFileChange change) async {
    unstagedSingle.add(change.path);
  }

  @override
  Future<void> discard(GitFileChange change) async {
    discarded.add(change.path);
  }
}

const GitFileChange _stagedA = GitFileChange(
  path: 'src/a.dart',
  kind: GitChangeKind.modified,
  staged: true,
);
const GitFileChange _stagedB = GitFileChange(
  path: 'src/b.dart',
  kind: GitChangeKind.modified,
  staged: true,
);
const GitFileChange _conflict = GitFileChange(
  path: 'src/cf.dart',
  kind: GitChangeKind.conflicted,
  staged: false,
);
const GitFileChange _unstagedB = GitFileChange(
  path: 'src/b.dart',
  kind: GitChangeKind.modified,
  staged: false,
);
const GitFileChange _unstagedC = GitFileChange(
  path: 'src/c.dart',
  kind: GitChangeKind.modified,
  staged: false,
);
const GitFileChange _untrackedNew = GitFileChange(
  path: 'src/new.txt',
  kind: GitChangeKind.untracked,
  staged: false,
);

const GitRepoStatus _emptyRepo = GitRepoStatus(
  isRepository: true,
  branch: 'main',
);

GitRepoStatus _status({
  List<GitFileChange> staged = const [],
  List<GitFileChange> unstaged = const [],
}) => GitRepoStatus(
  isRepository: true,
  branch: 'main',
  staged: staged,
  unstaged: unstaged,
);

/// Staged a + b, conflict, partially staged b (worktree), unstaged c, and an
/// untracked file.
GitRepoStatus _mixedStatus() => _status(
  staged: const [_stagedA, _stagedB],
  unstaged: const [_conflict, _unstagedB, _unstagedC, _untrackedNew],
);

GitState _stateFor(GitRepoStatus status, {String repoRoot = '/repo'}) =>
    GitState(
      repoRoot: repoRoot,
      status: status,
      expandedFolderPaths: const {'src'},
    );

Widget _host(
  GitCubit cubit, {
  GitChangesViewMode viewMode = GitChangesViewMode.tree,
  ValueChanged<GitFileChange>? onOpenDiff,
  ValueChanged<GitFileChange>? onDiscard,
}) {
  final theme = ThemeData.light();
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
      child: BlocProvider<GitCubit>.value(
        value: cubit,
        child: Scaffold(
          body: SizedBox(
            width: 420,
            height: 620,
            child: Column(
              children: [
                Expanded(
                  child: GitChangeGroups(
                    cubit: cubit,
                    viewMode: viewMode,
                    onOpenDiff: onOpenDiff ?? (_) {},
                    onDiscard: onDiscard ?? (_) {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Finder _row(String key) => find.byKey(ValueKey(key));

Future<void> _ctrlTap(WidgetTester tester, Finder finder) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.tap(finder);
  await tester.pump();
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

Future<void> _shiftTap(WidgetTester tester, Finder finder) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.tap(finder);
  await tester.pump();
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pump();
}

void main() {
  group('git change groups model', () {
    test('orders conflicts, staged, unstaged, untracked', () {
      final groups = buildGitChangeGroups(status: _mixedStatus());
      expect(groups.map((g) => g.id).toList(), [
        GitChangeGroupId.conflicts,
        GitChangeGroupId.staged,
        GitChangeGroupId.unstaged,
        GitChangeGroupId.untracked,
      ]);
      expect(groups[0].all.map((c) => c.path), ['src/cf.dart']);
      expect(groups[1].all.map((c) => c.path), ['src/a.dart', 'src/b.dart']);
      // Untracked and conflicted entries never leak into the unstaged group.
      expect(groups[2].all.map((c) => c.path), ['src/b.dart', 'src/c.dart']);
      expect(groups[3].all.map((c) => c.path), ['src/new.txt']);
    });

    test('partially staged file stays in both staged and unstaged groups', () {
      final groups = buildGitChangeGroups(status: _mixedStatus());
      final staged = groups[1].all.singleWhere((c) => c.path == 'src/b.dart');
      final unstaged = groups[2].all.singleWhere((c) => c.path == 'src/b.dart');
      expect(staged.staged, isTrue);
      expect(unstaged.staged, isFalse);
      expect(
        gitChangeSelectionKey(GitChangeGroupId.staged, staged),
        isNot(gitChangeSelectionKey(GitChangeGroupId.unstaged, unstaged)),
      );
    });

    test('filters by file name or path, keeping unfiltered totals', () {
      final byName = buildGitChangeGroups(status: _mixedStatus(), query: 'new');
      final untracked = byName.firstWhere(
        (g) => g.id == GitChangeGroupId.untracked,
      );
      expect(untracked.visible.map((c) => c.path), ['src/new.txt']);
      expect(untracked.all.length, 1);
      expect(
        byName.firstWhere((g) => g.id == GitChangeGroupId.staged).visible,
        isEmpty,
      );

      final byPath = buildGitChangeGroups(
        status: _mixedStatus(),
        query: 'SRC/A',
      );
      final staged = byPath.firstWhere((g) => g.id == GitChangeGroupId.staged);
      expect(staged.visible.map((c) => c.path), ['src/a.dart']);
      expect(staged.all.length, 2);
      expect(staged.isFiltered, isTrue);
    });

    test('flattens rows and exposes folder descendants per group', () {
      final groups = buildGitChangeGroups(status: _mixedStatus());
      final view = buildGitChangeGroupRows(
        groups: groups,
        tree: true,
        expandedFolderPaths: const {'src'},
        collapsedGroups: const {},
      );
      final fileRows = view.rows.whereType<GitChangeFileRow>().toList();
      expect(fileRows.map((r) => r.key), [
        'conflicts:u:src/cf.dart',
        'staged:s:src/a.dart',
        'staged:s:src/b.dart',
        'unstaged:u:src/b.dart',
        'unstaged:u:src/c.dart',
        'untracked:u:src/new.txt',
      ]);
      final folder = view.rows.whereType<GitChangeFolderRow>().firstWhere(
        (r) => r.groupId == GitChangeGroupId.unstaged,
      );
      expect(folder.changes.map((c) => c.path), ['src/b.dart', 'src/c.dart']);
      expect(folder.selectionKeys, {
        'unstaged:u:src/b.dart',
        'unstaged:u:src/c.dart',
      });
    });

    test('flat mode emits depth-0 file rows only', () {
      final groups = buildGitChangeGroups(status: _mixedStatus());
      final view = buildGitChangeGroupRows(
        groups: groups,
        tree: false,
        expandedFolderPaths: const {},
        collapsedGroups: const {},
      );
      expect(view.rows.whereType<GitChangeFolderRow>(), isEmpty);
      expect(
        view.rows.whereType<GitChangeFileRow>().every((r) => r.depth == 0),
        isTrue,
      );
    });

    test('range selection spans displayed file rows across groups', () {
      final groups = buildGitChangeGroups(status: _mixedStatus());
      final view = buildGitChangeGroupRows(
        groups: groups,
        tree: true,
        expandedFolderPaths: const {'src'},
        collapsedGroups: const {},
      );
      final range = gitChangeRangeSelectionKeys(
        view.rows,
        anchorKey: 'staged:s:src/a.dart',
        targetKey: 'unstaged:u:src/b.dart',
      );
      expect(range, [
        'staged:s:src/a.dart',
        'staged:s:src/b.dart',
        'unstaged:u:src/b.dart',
      ]);
    });
  });

  group('GitChangeGroups widget', () {
    testWidgets('renders groups in order and hides collapsed children', (
      tester,
    ) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      await tester.pumpWidget(_host(cubit));
      await tester.pump();

      expect(_row('group:conflicts'), findsOneWidget);
      expect(_row('group:staged'), findsOneWidget);
      expect(_row('group:unstaged'), findsOneWidget);
      expect(_row('group:untracked'), findsOneWidget);
      expect(
        tester.getTopLeft(_row('group:conflicts')).dy,
        lessThan(tester.getTopLeft(_row('group:staged')).dy),
      );
      expect(
        tester.getTopLeft(_row('group:unstaged')).dy,
        lessThan(tester.getTopLeft(_row('group:untracked')).dy),
      );

      await tester.tap(_row('group:staged'));
      await tester.pump();
      expect(_row('staged:s:src/a.dart'), findsNothing);
      expect(_row('staged:s:src/b.dart'), findsNothing);
      expect(_row('unstaged:u:src/b.dart'), findsOneWidget);

      await tester.tap(_row('group:staged'));
      await tester.pump();
      expect(_row('staged:s:src/a.dart'), findsOneWidget);
    });

    testWidgets('ctrl click selects rows and batch stages explicit paths', (
      tester,
    ) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      await tester.pumpWidget(_host(cubit));
      await tester.pump();

      await _ctrlTap(tester, _row('unstaged:u:src/c.dart'));
      await _ctrlTap(tester, _row('untracked:u:src/new.txt'));
      expect(
        find.byKey(const ValueKey('git-change-selection-bar')),
        findsOneWidget,
      );
      expect(find.text('Selected 2'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('git-change-stage-selected')));
      await tester.pump();
      expect(cubit.stagedBatches, [
        ['src/c.dart', 'src/new.txt'],
      ]);

      // Selecting a staged row enables batch unstage instead.
      await tester.tap(
        find.byKey(const ValueKey('git-change-clear-selection')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('git-change-selection-bar')),
        findsNothing,
      );
      await _ctrlTap(tester, _row('staged:s:src/a.dart'));
      await _ctrlTap(tester, _row('staged:s:src/b.dart'));
      await tester.tap(
        find.byKey(const ValueKey('git-change-unstage-selected')),
      );
      await tester.pump();
      expect(cubit.unstagedBatches, [
        ['src/a.dart', 'src/b.dart'],
      ]);
    });

    testWidgets('shift click extends selection from the anchor', (
      tester,
    ) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      await tester.pumpWidget(_host(cubit));
      await tester.pump();

      await _ctrlTap(tester, _row('staged:s:src/a.dart'));
      await _shiftTap(tester, _row('unstaged:u:src/b.dart'));
      expect(find.text('Selected 3'), findsOneWidget);
    });

    testWidgets('conflict rows cannot be staged or discarded', (tester) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      final opened = <String>[];
      await tester.pumpWidget(
        _host(cubit, onOpenDiff: (change) => opened.add(change.path)),
      );
      await tester.pump();

      await _ctrlTap(tester, _row('conflicts:u:src/cf.dart'));
      expect(find.text('Selected 1'), findsOneWidget);
      // The cubit refuses index writes for unmerged entries, so both batch
      // actions are disabled and nothing is discarded either.
      expect(
        tester
            .widget<TpIconButton>(
              find.byKey(const ValueKey('git-change-stage-selected')),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TpIconButton>(
              find.byKey(const ValueKey('git-change-discard-selected')),
            )
            .enabled,
        isFalse,
      );
      expect(cubit.stagedBatches, isEmpty);
      expect(cubit.stagedSingle, isEmpty);
      expect(cubit.discarded, isEmpty);

      // Plain tap still opens the diff so the user can resolve it.
      await tester.tap(_row('conflicts:u:src/cf.dart'));
      await tester.pump();
      expect(opened, ['src/cf.dart']);
    });

    testWidgets('batch discard asks for confirmation first', (tester) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      await tester.pumpWidget(_host(cubit));
      await tester.pump();

      await _ctrlTap(tester, _row('unstaged:u:src/c.dart'));
      await tester.tap(
        find.byKey(const ValueKey('git-change-discard-selected')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Discard selected changes?'), findsOneWidget);

      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(cubit.discarded, ['src/c.dart']);
    });

    testWidgets(
      'search filters rows, auto-expands folders and clears selection',
      (tester) async {
        final cubit = _RecordingGitCubit()
          ..debugSetState(_stateFor(_mixedStatus()));
        await tester.pumpWidget(_host(cubit));
        await tester.pump();

        await _ctrlTap(tester, _row('unstaged:u:src/c.dart'));
        expect(find.text('Selected 1'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('git-change-search')),
          'new',
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('git-change-selection-bar')),
          findsNothing,
        );
        expect(_row('group:untracked'), findsOneWidget);
        expect(_row('group:staged'), findsNothing);
        expect(_row('untracked:u:src/new.txt'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('git-change-search')),
          'zzz-no-such-file',
        );
        await tester.pump();
        expect(find.text('No matching changes'), findsOneWidget);
      },
    );

    testWidgets('folder stage passes explicit descendant paths', (
      tester,
    ) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      await tester.pumpWidget(_host(cubit));
      await tester.pump();

      final folder = _row('unstaged:folder:src');
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(folder));
      await tester.pumpAndSettle();

      final stageFolder = find.descendant(
        of: folder,
        matching: find.byTooltip('Stage changes in folder'),
      );
      expect(stageFolder, findsOneWidget);
      await tester.tap(stageFolder);
      await tester.pump();
      // Explicit file paths, never the folder path itself.
      expect(cubit.stagedBatches, [
        ['src/b.dart', 'src/c.dart'],
      ]);
    });

    testWidgets('selection resets on repo switch and drops stale changes', (
      tester,
    ) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      await tester.pumpWidget(_host(cubit));
      await tester.pump();

      await _ctrlTap(tester, _row('unstaged:u:src/c.dart'));
      expect(find.text('Selected 1'), findsOneWidget);

      // Status refresh removing the selected path drops its selection.
      cubit.debugSetState(
        _stateFor(
          _status(
            staged: const [_stagedA],
            unstaged: const [_unstagedB, _untrackedNew],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('git-change-selection-bar')),
        findsNothing,
      );

      await _ctrlTap(tester, _row('staged:s:src/a.dart'));
      expect(find.text('Selected 1'), findsOneWidget);

      // Switching repositories drops the selection entirely.
      cubit.debugSetState(_stateFor(_mixedStatus(), repoRoot: '/other-repo'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('git-change-selection-bar')),
        findsNothing,
      );
      expect(find.text('Selected 1'), findsNothing);
    });

    testWidgets('flat view lists full paths without folder rows', (
      tester,
    ) async {
      final cubit = _RecordingGitCubit()
        ..debugSetState(_stateFor(_mixedStatus()));
      await tester.pumpWidget(_host(cubit, viewMode: GitChangesViewMode.flat));
      await tester.pump();

      expect(_row('unstaged:folder:src'), findsNothing);
      expect(_row('unstaged:u:src/c.dart'), findsOneWidget);
      expect(find.textContaining('c.dart'), findsWidgets);
    });
  });
}
