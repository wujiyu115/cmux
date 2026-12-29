import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/git/git_remote_dialog.dart';

import '../../support/post_frame_test_harness.dart';

const String _oidA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _oidB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const String _oidC = 'cccccccccccccccccccccccccccccccccccccccc';

/// Scripted git runner: answers the read commands from mutable fields, records
/// every call and answers mutations with an empty success.
class _FakeGitRunner implements GitCommandRunner {
  _FakeGitRunner();

  bool insideWorkTree = true;
  String? head = 'main';
  String refsOut = _refs();
  String remotesOut = _remoteList();
  GitCommandResult Function(List<String> args)? onMutate;
  final List<List<String>> calls = [];

  static const Set<String> _mutations = {'fetch', 'checkout', 'branch', 'push'};

  List<List<String>> get mutations => [
    for (final call in calls)
      if (_mutations.contains(call.first)) call,
  ];

  int countOf(String command) => calls.where((c) => c.first == command).length;

  GitCommandResult _ok(String out) =>
      GitCommandResult(exitCode: 0, stdout: out, stderr: '');

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(args);
    switch (args.first) {
      case 'rev-parse':
        if (args.contains('--is-inside-work-tree')) {
          return insideWorkTree
              ? _ok('true\n')
              : const GitCommandResult(
                  exitCode: 128,
                  stdout: '',
                  stderr: 'fatal: not a git repository',
                );
        }
        return _ok('$_oidC\n');
      case 'remote':
        return _ok(remotesOut);
      case 'for-each-ref':
        return _ok(refsOut);
      case 'symbolic-ref':
        return head == null
            ? const GitCommandResult(exitCode: 1, stdout: '', stderr: '')
            : _ok('$head\n');
      case 'status':
        return _ok(
          '# branch.oid $_oidC\n'
          '# branch.head ${head ?? '(detached)'}\n'
          '# branch.ab +0 -0\n',
        );
      default:
        final handler = onMutate;
        if (handler != null) return handler(args);
        return _ok('');
    }
  }
}

String _ref({
  required String refName,
  required String oid,
  String upstream = '',
  String upstreamRemote = '',
  String upstreamMerge = '',
  String symref = '',
}) => [
  refName,
  oid,
  upstream,
  upstreamRemote,
  upstreamMerge,
  symref,
].join('\x00');

String _refs({String devOid = _oidA}) => [
  _ref(refName: 'refs/heads/dev', oid: devOid),
  _ref(
    refName: 'refs/heads/main',
    oid: _oidA,
    upstream: 'refs/remotes/origin/main',
    upstreamRemote: 'origin',
    upstreamMerge: 'refs/heads/main',
  ),
  _ref(
    refName: 'refs/remotes/origin/HEAD',
    oid: _oidA,
    symref: 'refs/remotes/origin/main',
  ),
  _ref(refName: 'refs/remotes/origin/feature/x', oid: _oidB),
  _ref(refName: 'refs/remotes/origin/main', oid: _oidA),
  _ref(refName: 'refs/remotes/upstream/trunk', oid: _oidA),
  '',
].join('\n');

String _remoteList() =>
    'upstream\tgit@example.invalid:up/repo.git (fetch)\n'
    'upstream\tgit@example.invalid:up/repo.git (push)\n'
    'origin\tgit@example.invalid:me/repo.git (fetch)\n'
    'origin\tgit@example.invalid:me/repo.git (push)\n';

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
              onPressed: () => showGitRemoteDialog(context, cubit),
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

Future<GitCubit> _pumpDialog(WidgetTester tester, _FakeGitRunner runner) async {
  final cubit = GitCubit(service: GitService(runner: runner));
  addTearDown(cubit.close);
  await cubit.setRepoRoot('/repo');
  await _openDialog(tester, cubit);
  return cubit;
}

Future<void> _confirm(WidgetTester tester) async {
  expect(
    find.byKey(const ValueKey<String>('git-remote-confirm-dialog')),
    findsOneWidget,
  );
  await tester.tap(find.byKey(const ValueKey<String>('git-remote-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  late AppLocalizations en;

  setUpAll(() async {
    setUpTestAppStorage();
    en = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDownAll(tearDownTestAppStorage);

  testWidgets('groups remote branches and lists local upstreams', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    expect(find.byKey(const ValueKey('git-remote-dialog')), findsOneWidget);
    // Groups appear in remote declaration order, origin/HEAD is not a branch.
    expect(
      find.byKey(const ValueKey('git-remote-group-upstream')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('git-remote-group-origin')),
      findsOneWidget,
    );
    expect(find.text('origin/HEAD'), findsNothing);
    expect(
      find.byKey(const ValueKey('git-remote-branch-origin/feature/x')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('git-remote-branch-origin/main')),
      findsOneWidget,
    );
    // Local branches: main is current with its upstream, dev has none.
    expect(find.byKey(const ValueKey('git-remote-local-main')), findsOneWidget);
    expect(find.byKey(const ValueKey('git-remote-local-dev')), findsOneWidget);
    expect(find.text('origin/main'), findsWidgets);
    expect(find.text(en.scmRemoteNoUpstream), findsOneWidget);
    expect(find.text(en.scmRemoteCurrent), findsOneWidget);
    // No write happened just by opening the dialog.
    expect(runner.mutations, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search filters remote and local branches', (tester) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    await tester.enterText(
      find.byKey(const ValueKey('git-remote-search')),
      'feature',
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('git-remote-branch-origin/feature/x')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('git-remote-branch-origin/main')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('git-remote-local-main')), findsNothing);
    // Remotes without a match are dropped, matching remote keeps its group.
    expect(
      find.byKey(const ValueKey('git-remote-group-upstream')),
      findsNothing,
    );

    await tester.enterText(
      find.byKey(const ValueKey('git-remote-search')),
      'nomatch',
    );
    await tester.pumpAndSettle();
    expect(find.text(en.scmRemoteNoBranches), findsWidgets);
  });

  testWidgets('fetch asks for confirmation and only updates remote refs', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);
    final statusBefore = runner.countOf('status');

    await tester.tap(find.byKey(const ValueKey('git-remote-fetch-origin')));
    await tester.pumpAndSettle();
    // Cancel keeps git untouched.
    await tester.tap(find.byKey(const ValueKey('git-remote-cancel')));
    await tester.pumpAndSettle();
    expect(runner.mutations, isEmpty);

    await tester.tap(find.byKey(const ValueKey('git-remote-fetch-origin')));
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(runner.mutations, [
      ['fetch', '--no-tags', '--recurse-submodules=no', '--', 'origin'],
    ]);
    expect(runner.countOf('for-each-ref'), 3);
    expect(runner.countOf('status'), greaterThan(statusBefore));
    expect(find.byKey(const ValueKey('git-remote-error')), findsNothing);
  });

  testWidgets('creating a tracking branch keeps the edited local name', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    await tester.tap(
      find.byKey(const ValueKey('git-remote-checkout-origin/feature/x')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('git-remote-confirm-dialog')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('git-remote-confirm-name')),
      'local-x',
    );
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(runner.mutations, [
      ['checkout', '--track', '-b', 'local-x', 'refs/remotes/origin/feature/x'],
    ]);
  });

  testWidgets('an existing local branch blocks the confirm button', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    // origin/main would clash with the existing local "main".
    await tester.tap(
      find.byKey(const ValueKey('git-remote-checkout-origin/main')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('git-remote-confirm-error')),
      findsOneWidget,
    );
    expect(find.text(en.scmRemoteErrLocalBranchExists), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('git-remote-confirm')));
    await tester.pumpAndSettle();
    expect(runner.mutations, isEmpty);
    // The prompt stays open so the name can be fixed.
    expect(
      find.byKey(const ValueKey('git-remote-confirm-dialog')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('git-remote-confirm-name')),
      'main-copy',
    );
    await tester.pumpAndSettle();
    await _confirm(tester);
    expect(runner.mutations, [
      ['checkout', '--track', '-b', 'main-copy', 'refs/remotes/origin/main'],
    ]);
  });

  testWidgets('invalid branch names never reach git', (tester) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    await tester.tap(
      find.byKey(const ValueKey('git-remote-checkout-origin/feature/x')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('git-remote-confirm-name')),
      '-force',
    );
    await tester.pumpAndSettle();
    expect(find.text(en.scmRemoteErrInvalidName), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('git-remote-confirm')));
    await tester.pumpAndSettle();
    expect(runner.mutations, isEmpty);
  });

  testWidgets('set upstream picks a remote branch, unset removes it', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    await tester.tap(find.byKey(const ValueKey('git-remote-set-upstream-dev')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('git-remote-picker')), findsOneWidget);
    // Nothing selected yet -> confirm disabled, nothing applied.
    expect(runner.mutations, isEmpty);

    await tester.tap(
      find.byKey(const ValueKey('git-remote-picker-upstream/trunk')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-remote-picker-confirm')));
    await tester.pumpAndSettle();

    expect(runner.mutations, [
      ['branch', '--set-upstream-to=upstream/trunk', '--', 'dev'],
    ]);

    await tester.tap(
      find.byKey(const ValueKey('git-remote-unset-upstream-main')),
    );
    await tester.pumpAndSettle();
    await _confirm(tester);
    expect(runner.mutations.last, ['branch', '--unset-upstream', '--', 'main']);
  });

  testWidgets('the upstream picker can cancel without writing', (tester) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    await tester.tap(find.byKey(const ValueKey('git-remote-set-upstream-dev')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('git-remote-picker-origin/main')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('git-remote-picker-cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('git-remote-picker')), findsNothing);
    expect(runner.mutations, isEmpty);
  });

  testWidgets('publish pushes the current branch to the chosen remote', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    await tester.tap(find.byKey(const ValueKey('git-remote-publish')));
    await tester.pumpAndSettle();
    await _confirm(tester);

    final push = runner.mutations.single;
    expect(push.sublist(0, 2), ['push', '--set-upstream']);
    expect(push.contains('origin'), isTrue);
    expect(push.last, 'refs/heads/main:refs/heads/main');
    expect(push.any((a) => a.contains('force')), isFalse);
  });

  testWidgets('a stale snapshot reloads and reports instead of writing', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    // Another window moved a branch after the dialog was populated.
    runner.refsOut = _refs(devOid: _oidB);
    await tester.tap(find.byKey(const ValueKey('git-remote-fetch-origin')));
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(runner.mutations, isEmpty);
    expect(find.byKey(const ValueKey('git-remote-error')), findsOneWidget);
    expect(find.text(en.scmRemoteStale), findsOneWidget);
    // The dialog re-read the repository so the next attempt has fresh state.
    expect(runner.countOf('for-each-ref'), 3);
  });

  testWidgets('remote errors never expose transport credentials', (
    tester,
  ) async {
    final runner = _FakeGitRunner()
      ..onMutate = (_) => const GitCommandResult(
        exitCode: 128,
        stdout: '',
        stderr:
            'fatal: could not read from https://user:private@example.invalid',
      );
    await _pumpDialog(tester, runner);

    await tester.tap(find.byKey(const ValueKey('git-remote-fetch-origin')));
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(find.byKey(const ValueKey('git-remote-error')), findsOneWidget);
    expect(find.text(en.scmRemoteActionFailed), findsOneWidget);
    expect(find.textContaining('user:private'), findsNothing);
  });

  testWidgets('a detached HEAD cannot be published', (tester) async {
    final runner = _FakeGitRunner()..head = null;
    await _pumpDialog(tester, runner);

    expect(find.text(en.scmRemoteDetached), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('git-remote-publish')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('git-remote-confirm-dialog')),
      findsNothing,
    );
    expect(runner.mutations, isEmpty);
  });

  testWidgets('narrow 248dp column lays out without overflow', (tester) async {
    tester.view.physicalSize = const Size(280, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final runner = _FakeGitRunner();
    await _pumpDialog(tester, runner);

    expect(find.byKey(const ValueKey('git-remote-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('git-remote-publish')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirming after a repo switch never fetches the other repo', (
    tester,
  ) async {
    final runner = _FakeGitRunner();
    final cubit = await _pumpDialog(tester, runner);
    await tester.tap(find.byKey(const ValueKey('git-remote-fetch-origin')));
    await tester.pumpAndSettle();
    await cubit.setRepoRoot('/second-repo');
    await tester.pumpAndSettle();
    await _confirm(tester);
    expect(runner.mutations, isEmpty);
  });

  testWidgets('switching repository root reloads the branches', (tester) async {
    final runner = _FakeGitRunner();
    final cubit = await _pumpDialog(tester, runner);
    expect(runner.countOf('for-each-ref'), 1);

    await cubit.setRepoRoot('/second-repo');
    await tester.pumpAndSettle();

    expect(runner.countOf('for-each-ref'), 2);
    expect(find.byKey(const ValueKey('git-remote-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('git-remote-error')), findsNothing);
  });

  testWidgets('a missing repository shows the load failure with retry', (
    tester,
  ) async {
    final runner = _FakeGitRunner()..insideWorkTree = false;
    await _pumpDialog(tester, runner);

    expect(find.text(en.scmRemoteLoadFailed), findsOneWidget);
    expect(find.byKey(const ValueKey('git-remote-retry')), findsOneWidget);

    runner.insideWorkTree = true;
    await tester.tap(find.byKey(const ValueKey('git-remote-retry')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('git-remote-fetch-origin')),
      findsOneWidget,
    );
  });
}
