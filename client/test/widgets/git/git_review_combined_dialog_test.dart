import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/diff/diff_viewer.dart';
import 'package:teampilot/widgets/git/git_combined_review_dialog.dart';
import 'package:teampilot/widgets/git/git_review_diff_pane.dart';

import '../../support/post_frame_test_harness.dart';

/// Scripted [GitService]: records calls, never spawns a process.
class _FakeGitService extends GitService {
  _FakeGitService({required this.statusToReturn});

  GitRepoStatus statusToReturn;
  String? statusError;
  String? stageError;
  String? failDiffFor;

  final List<String> calls = [];
  final List<String> diffPaths = [];

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitRepoStatus> status(String dir) async {
    calls.add('status:$dir');
    final error = statusError;
    if (error != null) throw GitException(error);
    return statusToReturn;
  }

  @override
  Future<List<String>> branches(String dir) async => const ['main', 'dev'];

  @override
  Future<void> stage(String dir, List<String> paths) async {
    calls.add('stage:${paths.join(',')}');
    final error = stageError;
    if (error != null) throw GitException(error);
  }

  @override
  Future<void> unstage(String dir, List<String> paths) async {
    calls.add('unstage:${paths.join(',')}');
  }

  @override
  Future<String> diff(
    String dir,
    GitFileChange change, {
    bool ignoreWhitespace = false,
    bool fullContext = false,
  }) async {
    diffPaths.add(change.path);
    if (failDiffFor == change.path) throw GitException('diff exploded');
    return 'diff --git a/${change.path} b/${change.path}\n'
        '--- a/${change.path}\n'
        '+++ b/${change.path}\n'
        '@@ -1,1 +1,1 @@\n'
        '-old line\n'
        '+new line\n';
  }
}

GitRepoStatus _status({
  List<GitFileChange> staged = const [],
  List<GitFileChange> unstaged = const [],
}) {
  return GitRepoStatus(
    isRepository: true,
    branch: 'main',
    staged: staged,
    unstaged: unstaged,
  );
}

const _stagedA = GitFileChange(
  path: 'a.txt',
  kind: GitChangeKind.modified,
  staged: true,
);
const _unstagedB = GitFileChange(
  path: 'b.txt',
  kind: GitChangeKind.modified,
  staged: false,
);
const _unstagedC = GitFileChange(
  path: 'c.txt',
  kind: GitChangeKind.added,
  staged: false,
);

Future<void> _openDialog(WidgetTester tester, GitCubit cubit) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showGitCombinedDiff(context, cubit),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(setUpTestAppStorage);
  tearDownAll(tearDownTestAppStorage);

  testWidgets('groups staged and unstaged files and opens the diff pane', (
    tester,
  ) async {
    final service = _FakeGitService(
      statusToReturn: _status(
        staged: const [_stagedA],
        unstaged: const [_unstagedB, _unstagedC],
      ),
    );
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/repo');
    addTearDown(cubit.close);

    await _openDialog(tester, cubit);

    expect(find.byType(GitCombinedReviewDialog), findsOneWidget);
    expect(find.byType(GitReviewErrorBanner), findsNothing);
    // Both sections are listed with their counts.
    expect(find.text('Staged Changes 1'), findsOneWidget);
    expect(find.text('Changes 2'), findsOneWidget);
    expect(find.text('a.txt'), findsOneWidget);
    expect(find.text('b.txt'), findsOneWidget);
    // First staged file is selected and rendered through the shared viewer.
    final pane = tester.widget<GitReviewDiffPane>(
      find.byType(GitReviewDiffPane),
    );
    expect(pane.path, 'a.txt');
    expect(find.byType(DiffViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'continuous review mounts distinct panes for both areas of a partial change',
    (tester) async {
      const workA = GitFileChange(
        path: 'a.txt',
        kind: GitChangeKind.modified,
        staged: false,
      );
      final service = _FakeGitService(
        statusToReturn: _status(
          staged: const [_stagedA],
          unstaged: const [workA],
        ),
      );
      final cubit = GitCubit(service: service);
      addTearDown(cubit.close);
      await cubit.setRepoRoot('/repo');
      await _openDialog(tester, cubit);
      final toggle = find.byKey(const ValueKey('scm-review-continuous'));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<GitReviewDiffPane>(find.byType(GitReviewDiffPane))
            .map((p) => p.entryKey),
        containsAll(['s:a.txt', 'w:a.txt']),
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.byType(GitReviewDiffPane), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tapping a file row navigates to that file diff', (tester) async {
    final service = _FakeGitService(
      statusToReturn: _status(
        staged: const [_stagedA],
        unstaged: const [_unstagedB],
      ),
    );
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/repo');
    addTearDown(cubit.close);

    await _openDialog(tester, cubit);
    await tester.tap(find.text('b.txt'));
    await tester.pumpAndSettle();

    final pane = tester.widget<GitReviewDiffPane>(
      find.byType(GitReviewDiffPane),
    );
    expect(pane.path, 'b.txt');
    expect(service.diffPaths, contains('b.txt'));
    expect(find.byType(DiffViewer), findsOneWidget);
  });

  testWidgets('stages and unstages a single file from its row', (tester) async {
    final service = _FakeGitService(
      statusToReturn: _status(
        staged: const [_stagedA],
        unstaged: const [_unstagedB],
      ),
    );
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/repo');
    addTearDown(cubit.close);

    await _openDialog(tester, cubit);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('review-row-w:b.txt')),
        matching: find.byIcon(Icons.add_circle_outline_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.calls, contains('stage:b.txt'));

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('review-row-s:a.txt')),
        matching: find.byIcon(Icons.remove_circle_outline_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.calls, contains('unstage:a.txt'));
  });

  testWidgets('refresh re-reads status', (tester) async {
    final service = _FakeGitService(statusToReturn: _status());
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/repo');
    addTearDown(cubit.close);

    await _openDialog(tester, cubit);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final before = service.calls.where((c) => c == 'status:/repo').length;
    await tester.tap(find.byTooltip(l10n.gitRefresh));
    await tester.pumpAndSettle();
    final after = service.calls.where((c) => c == 'status:/repo').length;
    expect(after, greaterThan(before));
  });

  testWidgets('surfaces a git error banner and lets it be dismissed', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _status());
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/repo');
    addTearDown(cubit.close);

    service.statusError = 'boom';
    await _openDialog(tester, cubit);

    expect(find.byType(GitReviewErrorBanner), findsOneWidget);
    expect(find.textContaining('boom'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(GitReviewErrorBanner),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GitReviewErrorBanner), findsNothing);
  });

  testWidgets('shows a failed diff with a retry action', (tester) async {
    final service = _FakeGitService(
      statusToReturn: _status(staged: const [_stagedA]),
    )..failDiffFor = 'a.txt';
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/repo');
    addTearDown(cubit.close);

    await _openDialog(tester, cubit);
    expect(find.byType(DiffViewer), findsNothing);
    expect(find.byIcon(Icons.error_outline_rounded), findsWidgets);

    service.failDiffFor = null;
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.tap(find.text(l10n.scmReviewRetry).first);
    await tester.pumpAndSettle();
    expect(find.byType(DiffViewer), findsOneWidget);
  });

  testWidgets('resizes the dialog from the corner handle', (tester) async {
    final service = _FakeGitService(statusToReturn: _status());
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/repo');
    addTearDown(cubit.close);

    await _openDialog(tester, cubit);
    final shell = find.byKey(const ValueKey<String>('review-dialog-shell'));
    final before = tester.getSize(shell);

    await tester.drag(
      find.byKey(const ValueKey<String>('review-resize-corner')),
      const Offset(-140, -100),
    );
    await tester.pumpAndSettle();
    final after = tester.getSize(shell);
    expect(after.width, lessThan(before.width));
    expect(after.height, lessThan(before.height));

    await tester.drag(
      find.byKey(const ValueKey<String>('review-resize-right')),
      const Offset(60, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(shell).width, greaterThan(after.width));
  });

  testWidgets('reports a non-repository folder', (tester) async {
    final service = _FakeGitService(
      statusToReturn: GitRepoStatus.notARepository,
    );
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot('/not-a-repo');
    addTearDown(cubit.close);

    await _openDialog(tester, cubit);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l10n.gitNotARepository), findsOneWidget);
  });
}
