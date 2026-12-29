import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/theme/app_theme.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_pr_service.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/git/git_pr_dialog.dart';

import '../../support/post_frame_test_harness.dart';

const String _oidA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _oidB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const String _oidC = 'cccccccccccccccccccccccccccccccccccccccc';

class _FakeGitRunner implements GitCommandRunner {
  String? head = 'feature/x';
  String headOid = _oidC;
  String? pushedOid = _oidB;
  final List<List<String>> calls = [];

  GitCommandResult _ok(String out) =>
      GitCommandResult(exitCode: 0, stdout: out, stderr: '');

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(args);
    switch (args.first) {
      case 'rev-parse':
        if (args.contains('--is-inside-work-tree')) return _ok('true\n');
        return _ok('$headOid\n');
      case 'symbolic-ref':
        return head == null
            ? const GitCommandResult(exitCode: 1, stdout: '', stderr: '')
            : _ok('$head\n');
      case 'for-each-ref':
        return _ok(
          [
            if (pushedOid != null)
              [
                'refs/heads/feature/x',
                pushedOid!,
                'refs/remotes/origin/feature/x',
              ].join('\x00'),
            ['refs/heads/main', _oidA, 'refs/remotes/origin/main'].join('\x00'),
            '',
          ].join('\n'),
        );
      case 'status':
        return _ok(
          '# branch.oid $headOid\n'
          '# branch.head ${head ?? '(detached)'}\n'
          '# branch.ab +0 -0\n',
        );
      default:
        return _ok('');
    }
  }
}

class _FakeGhRunner implements GhCommandRunner {
  bool available = true;
  final List<List<String>> calls = [];

  List<List<String>> get writes => [
    for (final call in calls)
      if (call.length >= 2 &&
          const {'create', 'review', 'merge'}.contains(call[1]))
        call,
  ];

  GhCommandResult _ok(String out) =>
      GhCommandResult(exitCode: 0, stdout: out, stderr: '');

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<GhCommandResult> run(String dir, List<String> args) async {
    calls.add(args);
    final joined = args.join(' ');
    if (args.first == 'api')
      return _ok(
        jsonEncode({
          'object': {'sha': _oidB},
        }),
      );
    if (joined.startsWith('repo view')) {
      return _ok(jsonEncode({'nameWithOwner': 'me/repo'}));
    }
    if (joined.startsWith('pr list')) {
      return _ok(
        jsonEncode([
          {
            'number': 7,
            'title': 'Add pull request dialog',
            'headRefName': 'feature/x',
            'baseRefName': 'main',
            'state': 'OPEN',
            'isDraft': false,
            'headRefOid': _oidB,
            'author': {'login': 'octo'},
            'url': 'https://example.invalid/me/repo/pull/7',
            'updatedAt': '2024-01-01T00:00:00Z',
          },
        ]),
      );
    }
    if (joined.startsWith('pr view 7 --json headRefOid,state,headRefName')) {
      return _ok(
        jsonEncode({
          'headRefOid': _oidB,
          'state': 'OPEN',
          'headRefName': 'feature/x',
        }),
      );
    }
    if (joined.startsWith('pr view 7')) {
      return _ok(
        jsonEncode({
          'number': 7,
          'title': 'Add pull request dialog',
          'body': 'Body text',
          'state': 'OPEN',
          'isDraft': false,
          'headRefName': 'feature/x',
          'baseRefName': 'main',
          'headRefOid': _oidB,
          'author': {'login': 'octo'},
          'url': 'https://example.invalid/me/repo/pull/7',
          'reviewDecision': '',
          'mergeable': 'MERGEABLE',
          'additions': 10,
          'deletions': 2,
          'changedFiles': 3,
        }),
      );
    }
    if (joined.startsWith('pr diff')) return _ok('diff --git a/x b/x\n');
    return _ok('');
  }
}

Future<GitCubit> _pumpDialog(
  WidgetTester tester,
  _FakeGitRunner git,
  _FakeGhRunner gh,
) async {
  final cubit = GitCubit(service: GitService(runner: git));
  addTearDown(cubit.close);
  await cubit.setRepoRoot('/repo');
  await tester.pumpWidget(
    MaterialApp(
      theme: buildDarkTheme(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showGitPrDialog(context, cubit, ghRunner: gh),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return cubit;
}

Future<void> _confirm(WidgetTester tester) async {
  expect(
    find.byKey(const ValueKey<String>('git-pr-confirm-dialog')),
    findsOneWidget,
  );
  await tester.tap(find.byKey(const ValueKey<String>('git-pr-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  late AppLocalizations en;

  setUpAll(() async {
    setUpTestAppStorage();
    en = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDownAll(tearDownTestAppStorage);

  testWidgets('lists pull requests and shows detail with diff', (tester) async {
    await _pumpDialog(tester, _FakeGitRunner(), _FakeGhRunner());

    expect(find.byKey(const ValueKey('git-pr-dialog')), findsOneWidget);
    expect(find.text('me/repo'), findsOneWidget);
    expect(find.byKey(const ValueKey('git-pr-row-7')), findsOneWidget);
    expect(find.text('#7 Add pull request dialog'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('git-pr-row-7')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('git-pr-detail')), findsOneWidget);
    expect(find.byKey(const ValueKey('git-pr-diff')), findsOneWidget);
    expect(find.textContaining('diff --git'), findsOneWidget);
    expect(find.byKey(const ValueKey('git-pr-merge')), findsOneWidget);
  });

  testWidgets('creating a PR requires confirmation showing repo and target', (
    tester,
  ) async {
    final gh = _FakeGhRunner();
    await _pumpDialog(tester, _FakeGitRunner(), gh);

    await tester.tap(find.byKey(const ValueKey('git-pr-create-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('git-pr-title-field')),
      'New feature',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-pr-create-submit')));
    await tester.pumpAndSettle();

    // Nothing is written before the user confirms.
    expect(gh.writes, isEmpty);
    expect(
      find.byKey(const ValueKey('git-pr-confirm-details')),
      findsOneWidget,
    );
    expect(find.textContaining('me/repo'), findsWidgets);
    expect(find.textContaining('main'), findsWidgets);

    await _confirm(tester);

    expect(gh.writes, hasLength(1));
    final argv = gh.writes.single;
    expect(argv, contains('--repo=me/repo'));
    expect(argv, contains('--base=main'));
    expect(argv, contains('--head=feature/x'));
    expect(argv, contains('--title=New feature'));
  });

  testWidgets('cancelling the create confirmation does not write', (
    tester,
  ) async {
    final gh = _FakeGhRunner();
    await _pumpDialog(tester, _FakeGitRunner(), gh);

    await tester.tap(find.byKey(const ValueKey('git-pr-create-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-pr-create-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('git-pr-form-error')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('git-pr-title-field')),
      'New feature',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-pr-create-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-pr-cancel')));
    await tester.pumpAndSettle();

    expect(gh.writes, isEmpty);
  });

  testWidgets('approving a review confirms and sends --approve', (
    tester,
  ) async {
    final gh = _FakeGhRunner();
    await _pumpDialog(tester, _FakeGitRunner(), gh);

    await tester.tap(find.byKey(const ValueKey('git-pr-row-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-pr-review-approve')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('git-pr-confirm-details')),
      findsOneWidget,
    );

    await _confirm(tester);

    expect(gh.writes, hasLength(1));
    expect(gh.writes.single, contains('--approve'));
    expect(gh.writes.single, contains('7'));
  });

  testWidgets('requesting changes requires a comment body', (tester) async {
    final gh = _FakeGhRunner();
    await _pumpDialog(tester, _FakeGitRunner(), gh);

    await tester.tap(find.byKey(const ValueKey('git-pr-row-7')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('git-pr-review-requestChanges')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('git-pr-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('git-pr-confirm-error')), findsOneWidget);
    expect(gh.writes, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('git-pr-confirm-field')),
      'Please add tests',
    );
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(gh.writes.single, contains('--request-changes'));
    expect(gh.writes.single, contains('--body=Please add tests'));
  });

  testWidgets('merge pins the head commit and never uses admin flags', (
    tester,
  ) async {
    final gh = _FakeGhRunner();
    await _pumpDialog(tester, _FakeGitRunner(), gh);

    await tester.tap(find.byKey(const ValueKey('git-pr-row-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-pr-merge-method-squash')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-pr-merge')));
    await tester.pumpAndSettle();
    expect(find.textContaining(_oidB.substring(0, 12)), findsWidgets);

    await _confirm(tester);

    final argv = gh.writes.single;
    expect(argv, contains('--squash'));
    expect(argv, contains('--match-head-commit=$_oidB'));
    expect(argv, isNot(contains('--admin')));
    expect(argv, isNot(contains('--delete-branch')));
  });

  testWidgets('a changed branch shows the stale notice and writes nothing', (
    tester,
  ) async {
    final git = _FakeGitRunner();
    final gh = _FakeGhRunner();
    await _pumpDialog(tester, git, gh);

    await tester.tap(find.byKey(const ValueKey('git-pr-create-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('git-pr-title-field')),
      'New feature',
    );
    await tester.pumpAndSettle();
    // The branch moves after the dialog read it but before confirmation.
    git.pushedOid = _oidC;
    await tester.tap(find.byKey(const ValueKey('git-pr-create-submit')));
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(gh.writes, isEmpty);
    expect(find.text(en.scmPrStale), findsOneWidget);
  });

  testWidgets('missing gh CLI shows a localized failure with retry', (
    tester,
  ) async {
    final gh = _FakeGhRunner()..available = false;
    await _pumpDialog(tester, _FakeGitRunner(), gh);

    expect(find.text(en.scmPrErrGhUnavailable), findsOneWidget);
    expect(find.byKey(const ValueKey('git-pr-retry')), findsOneWidget);
  });
}
