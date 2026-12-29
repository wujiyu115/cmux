import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_review_service.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/diff/diff_viewer.dart';
import 'package:teampilot/widgets/git/git_graph_painter.dart';
import 'package:teampilot/widgets/git/git_review_diff_pane.dart';
import 'package:teampilot/widgets/git/git_review_panel.dart';

import '../../support/post_frame_test_harness.dart';

class _FakeGitService extends GitService {
  _FakeGitService({required this.statusToReturn});

  GitRepoStatus statusToReturn;

  List<String> get branchesToReturn => const ['main', 'dev'];

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitRepoStatus> status(String dir) async => statusToReturn;

  @override
  Future<List<String>> branches(String dir) async => branchesToReturn;
}

class _FakeReviewSource implements GitReviewDataSource {
  _FakeReviewSource({
    this.commits = const [],
    this.files = const {},
    this.diffs = const {},
    this.comparison,
    this.compareDiffs = const {},
  });

  final List<GitReviewCommit> commits;
  final Map<String, List<GitFileChange>> files;
  final Map<String, String> diffs;
  final GitBranchComparison? comparison;
  final Map<String, String> compareDiffs;

  bool failHistory = false;
  bool failCompare = false;
  final List<String> calls = [];

  @override
  Future<List<GitReviewCommit>> history(
    String root, {
    int skip = 0,
    int limit = 40,
  }) async {
    calls.add('history:$root:$skip:$limit');
    if (failHistory) throw Exception('history boom');
    if (skip >= commits.length) return const [];
    return commits.skip(skip).take(limit).toList();
  }

  @override
  Future<List<GitFileChange>> changes(
    String root, {
    required String revision,
  }) async {
    calls.add('changes:$revision');
    return files[revision] ?? const [];
  }

  @override
  Future<String> commitDiff(
    String root, {
    required String revision,
    required String path,
  }) async {
    calls.add('commitDiff:$revision:$path');
    return diffs['$revision:$path'] ?? '';
  }

  @override
  Future<GitBranchComparison> compare(
    String root, {
    required String base,
  }) async {
    calls.add('compare:$root:$base');
    if (failCompare) throw Exception('compare boom');
    return comparison ??
        GitBranchComparison(
          mergeBase: '0000000000',
          files: [],
          additions: 0,
          deletions: 0,
        );
  }

  @override
  Future<String> compareDiff(
    String root, {
    required String base,
    required String path,
  }) async {
    calls.add('compareDiff:$base:$path');
    return compareDiffs['$base:$path'] ?? '';
  }
}

/// Graph-capable source: reuses [_FakeReviewSource] and adds `historyGraph`.
class _FakeGraphSource extends _FakeReviewSource
    implements GitReviewGraphDataSource {
  _FakeGraphSource({required this.graphCommits, super.files, super.diffs})
    : super(commits: [for (final c in graphCommits) c.commit]);

  final List<GitReviewGraphCommit> graphCommits;

  @override
  Future<List<GitReviewGraphCommit>> historyGraph(
    String root, {
    int skip = 0,
    int limit = 40,
  }) async {
    calls.add('historyGraph:$root:$skip:$limit');
    if (skip >= graphCommits.length) return const [];
    return graphCommits.skip(skip).take(limit).toList();
  }
}

/// Linear history [count] commits long, newest first: commit 0 is HEAD.
List<GitReviewGraphCommit> _graphChain(int count) {
  String sha(int index) => 'sha${index.toString().padLeft(4, '0')}abcdef';
  return [
    for (var i = 0; i < count; i++)
      GitReviewGraphCommit(
        commit: GitReviewCommit(
          sha: sha(i),
          subject: 'commit $i',
          author: 'dev',
          date: DateTime(2024, 1, 1, 10, i % 60),
        ),
        parents: [if (i + 1 < count) sha(i + 1)],
        refs: i == 0
            ? const [
                GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head),
                GitReviewRef(name: 'main', kind: GitReviewRefKind.branch),
              ]
            : const [],
      ),
  ];
}

String _diffFor(String path) =>
    'diff --git a/$path b/$path\n'
    '--- a/$path\n'
    '+++ b/$path\n'
    '@@ -1,1 +1,1 @@\n'
    '-old line\n'
    '+new line\n';

List<GitReviewCommit> _commits(int count) => [
  for (var i = 0; i < count; i++)
    GitReviewCommit(
      sha: 'sha${i.toString().padLeft(4, '0')}abcdef',
      subject: 'commit $i',
      author: 'dev',
      date: DateTime(2024, 1, 1, 10, i % 60),
    ),
];

GitRepoStatus _repoStatus() => const GitRepoStatus(
  isRepository: true,
  branch: 'feature',
  staged: [],
  unstaged: [],
);

Future<void> _pumpPanel(
  WidgetTester tester,
  Widget panel, {
  Size size = const Size(420, 640),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: size.width, height: size.height, child: panel),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(setUpTestAppStorage);
  tearDownAll(tearDownTestAppStorage);

  Future<GitCubit> cubitFor(_FakeGitService service, String root) async {
    final cubit = GitCubit(service: service);
    await cubit.setRepoRoot(root);
    addTearDown(cubit.close);
    return cubit;
  }

  testWidgets('history lists the first page and paginates on demand', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeReviewSource(commits: _commits(45));

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
    );

    expect(find.text('commit 0'), findsOneWidget);
    expect(source.calls.where((c) => c.startsWith('history')), [
      'history:/repo:0:40',
    ]);

    for (var i = 0; i < 12 && find.text('commit 44').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
    }

    expect(find.text('commit 44'), findsOneWidget);
    expect(
      source.calls.where((c) => c.startsWith('history')).length,
      2,
      reason: 'second page requested once',
    );
  });

  testWidgets('selecting a commit loads its files and file diff', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeReviewSource(
      commits: _commits(3),
      files: {
        'sha0000abcdef': const [
          GitFileChange(
            path: 'a.txt',
            kind: GitChangeKind.modified,
            staged: false,
          ),
          GitFileChange(
            path: 'b.txt',
            kind: GitChangeKind.added,
            staged: false,
          ),
        ],
      },
      diffs: {'sha0000abcdef:a.txt': _diffFor('a.txt')},
    );

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
    );
    await tester.tap(find.text('commit 0'));
    await tester.pumpAndSettle();

    expect(source.calls, contains('changes:sha0000abcdef'));
    expect(find.text('a.txt'), findsOneWidget);
    final pane = tester.widget<GitReviewDiffPane>(
      find.byType(GitReviewDiffPane),
    );
    expect(pane.entryKey, 'commit:sha0000abcdef:a.txt');
    expect(find.byType(DiffViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('history failure shows an error and retries', (tester) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeReviewSource(commits: _commits(2))..failHistory = true;

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
    );
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l10n.scmReviewHistoryFailed), findsOneWidget);

    source.failHistory = false;
    await tester.tap(find.text(l10n.scmReviewRetry));
    await tester.pumpAndSettle();
    expect(find.text('commit 0'), findsOneWidget);
  });

  testWidgets('compare picks main by default and shows stats and diffs', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeReviewSource(
      comparison: GitBranchComparison(
        mergeBase: 'abcdef1234567890',
        files: [
          GitFileChange(
            path: 'a.txt',
            kind: GitChangeKind.modified,
            staged: false,
          ),
        ],
        additions: 3,
        deletions: 1,
      ),
      compareDiffs: {'main:a.txt': _diffFor('a.txt')},
    );

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: false, dataSource: source),
    );

    expect(source.calls, contains('compare:/repo:main'));
    expect(find.textContaining('+3'), findsOneWidget);
    expect(find.textContaining('-1'), findsOneWidget);

    await tester.tap(find.text('a.txt'));
    await tester.pumpAndSettle();

    final pane = tester.widget<GitReviewDiffPane>(
      find.byType(GitReviewDiffPane),
    );
    expect(pane.entryKey, 'compare:main:a.txt');
    expect(find.byType(DiffViewer), findsOneWidget);
    expect(source.calls, contains('compareDiff:main:a.txt'));
  });

  testWidgets(
    'switches directly between comparison and history in a narrow tool panel',
    (tester) async {
      final service = _FakeGitService(statusToReturn: _repoStatus());
      final cubit = await cubitFor(service, '/repo');
      final source = _FakeReviewSource(commits: _commits(3));
      Future<void> show(bool history) => _pumpPanel(
        tester,
        GitReviewPanel(cubit: cubit, history: history, dataSource: source),
        size: const Size(234, 350),
      );
      await show(true);
      expect(find.text('commit 0'), findsOneWidget);
      await show(false);
      expect(source.calls, contains('compare:/repo:main'));
      expect(find.text('commit 0'), findsNothing);
      await show(true);
      expect(
        source.calls.where((call) => call == 'history:/repo:0:40'),
        hasLength(2),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('switching repo root reloads from the new root', (tester) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeReviewSource(commits: _commits(2));

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
    );
    expect(source.calls, contains('history:/repo:0:40'));

    cubit.debugSetState(
      GitState(repoRoot: '/other', gitAvailable: true, status: _repoStatus()),
    );
    await tester.pumpAndSettle();

    expect(source.calls, contains('history:/other:0:40'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compare failure can be retried', (tester) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeReviewSource(
      comparison: GitBranchComparison(
        mergeBase: 'abcdef1234567890',
        files: [],
        additions: 0,
        deletions: 0,
      ),
    )..failCompare = true;

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: false, dataSource: source),
    );
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l10n.scmReviewCompareFailed), findsOneWidget);

    source.failCompare = false;
    await tester.tap(find.text(l10n.scmReviewRetry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.scmReviewCompareEmpty), findsOneWidget);
  });

  testWidgets('graph source draws lanes and ref labels next to each commit', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeGraphSource(graphCommits: _graphChain(3));

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
    );

    expect(source.calls, ['historyGraph:/repo:0:40']);
    expect(find.byType(GitGraphRowView), findsNWidgets(3));
    expect(find.text('commit 0'), findsOneWidget);
    expect(find.text('main'), findsOneWidget);
    expect(find.text('HEAD'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph panes keep commit detail, file list and diff working', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeGraphSource(
      graphCommits: _graphChain(3),
      files: {
        'sha0001abcdef': const [
          GitFileChange(
            path: 'b.txt',
            kind: GitChangeKind.modified,
            staged: false,
          ),
        ],
      },
      diffs: {'sha0001abcdef:b.txt': _diffFor('b.txt')},
    );

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
    );
    await tester.tap(find.text('commit 1'));
    await tester.pumpAndSettle();

    expect(source.calls, contains('changes:sha0001abcdef'));
    final pane = tester.widget<GitReviewDiffPane>(
      find.byType(GitReviewDiffPane),
    );
    expect(pane.entryKey, 'commit:sha0001abcdef:b.txt');
    expect(find.byType(DiffViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('next page continues the open lane across the page boundary', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeGraphSource(graphCommits: _graphChain(45));

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
    );
    expect(
      source.calls.where((call) => call.startsWith('history:')),
      isEmpty,
      reason: 'graph sources replace the plain commit page',
    );

    for (var i = 0; i < 14 && find.text('commit 44').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
    }

    expect(find.text('commit 44'), findsOneWidget);
    expect(source.calls.where((c) => c.startsWith('historyGraph')).length, 2);
    final firstOfPageTwo = tester.widget<GitGraphRowView>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('review-commit-sha0040abcdef')),
        matching: find.byType(GitGraphRowView),
      ),
    );
    expect(
      firstOfPageTwo.row.isTip,
      isFalse,
      reason: 'lane 0 was already waiting for this commit on page one',
    );
    expect(firstOfPageTwo.row.incomingLanes, [0]);
    expect(firstOfPageTwo.row.nodeLane, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph rows fit a 248dp tool panel without overflow', (
    tester,
  ) async {
    final service = _FakeGitService(statusToReturn: _repoStatus());
    final cubit = await cubitFor(service, '/repo');
    final source = _FakeGraphSource(
      graphCommits: [
        GitReviewGraphCommit(
          commit: _graphChain(3).first.commit,
          parents: ['sha0001abcdef', 'sha0002abcdef'],
          refs: const [
            GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head),
            GitReviewRef(
              name: 'feature/a-rather-long-branch-name',
              kind: GitReviewRefKind.branch,
            ),
            GitReviewRef(name: 'origin/main', kind: GitReviewRefKind.remote),
            GitReviewRef(name: 'v1.2.0', kind: GitReviewRefKind.tag),
          ],
        ),
        ..._graphChain(3).skip(1),
      ],
    );

    await _pumpPanel(
      tester,
      GitReviewPanel(cubit: cubit, history: true, dataSource: source),
      size: const Size(248, 420),
    );

    expect(find.byType(GitGraphRowView), findsNWidgets(3));
    expect(find.text('+2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
