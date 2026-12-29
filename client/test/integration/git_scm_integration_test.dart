@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_patch.dart';
import 'package:teampilot/services/git/git_review_service.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/services/pairing/pairing_git_actions.dart';
import 'package:teampilot/services/pairing/pairing_git_actions_backend.dart';
import 'package:teampilot/services/pairing/pairing_git_actions_tickets.dart';

void main() {
  late Directory sandbox;
  late String root;
  late GitService git;
  late GitReviewService review;
  late PairingGitActions scm;

  Future<String> run(List<String> args, {String? dir}) async {
    final result = await Process.run('git', ['-C', dir ?? root, ...args]);
    expect(result.exitCode, 0, reason: '${args.first}: ${result.stderr}');
    return (result.stdout as String).trim();
  }

  File file(String name) => File('$root/$name');
  Future<void> identity(String path) async {
    await run(['config', 'user.name', 'SCM Test'], dir: path);
    await run(['config', 'user.email', 'scm@example.invalid'], dir: path);
    await run(['config', 'commit.gpgSign', 'false'], dir: path);
    await run([
      'config',
      'core.hooksPath',
      '${sandbox.path}/no-hooks',
    ], dir: path);
  }

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('kite-scm-');
    root = (await Directory('${sandbox.path}/review repo').create()).path;
    await run(['init', '-q', '-b', 'main']);
    await identity(root);
    git = GitService();
    review = GitReviewService(git.runner);
    scm = PairingGitActions(
      backend: GitServicePairingGitBackend(git),
      tickets: PairingScmTicketStore(),
      paneId: 'test',
      valid: () => true,
    );
  });
  tearDown(() async => sandbox.delete(recursive: true));

  test(
    'partial staging, literal paths, history and one-use mobile commit',
    () async {
      const name = '文档 [a] #1.txt';
      const other = '文档 a #1.txt';
      await file(name).writeAsString('initial\n');
      await file(other).writeAsString('neighbor\n');
      expect(await review.history(root), isEmpty);
      final cubit = GitCubit(service: git);
      addTearDown(cubit.close);
      await cubit.setRepoRoot(root);
      await cubit.stage(
        cubit.state.status.unstaged.singleWhere((c) => c.path == name),
      );
      expect(cubit.state.status.staged.single.path, name);
      await cubit.unstage(cubit.state.status.staged.single);
      expect(cubit.state.status.staged, isEmpty);
      await cubit.stageFiles(cubit.state.status.unstaged);
      cubit.setCommitMessage('initial');
      expect(await cubit.commit(), isTrue);
      final initial = (await review.history(root)).single;
      expect(
        (await review.changes(root, revision: initial.sha)).map((c) => c.path),
        contains(name),
      );
      expect(
        await review.commitDiff(root, revision: initial.sha, path: name),
        contains('+initial'),
      );
      await file(name).writeAsString('index\n');
      await run(['add', '--', ':(literal)$name']);
      await file(name).writeAsString('worktree\n');
      await file(other).writeAsString('unrelated\n');
      final snapshot = await scm.snapshot(root);
      final ticket = snapshot['ticket'];
      Future<String> diff(bool staged) async =>
          (await scm.read('scmDiff', {
                'ticket': ticket,
                'path': name,
                'staged': staged,
              }, root))['diff']
              as String;
      expect(
        await diff(true),
        allOf(contains('+index'), isNot(contains('+worktree'))),
      );
      expect(
        await diff(false),
        allOf(contains('+worktree'), isNot(contains('unrelated'))),
      );
      final request = {
        'ticket': ticket,
        'op': 'commit',
        'message': 'only staged',
      };
      expect((await scm.write(request, root))['ok'], isTrue);
      expect((await scm.write(request, root))['error'], 'stale');
      expect(await run(['show', 'HEAD:$name']), 'index');
      expect((await git.status(root)).unstaged.length, 2);
      expect(
        (await review.history(root, skip: 1, limit: 1)).single.sha,
        initial.sha,
      );
      final stale = await scm.snapshot(root);
      await run(['add', '-A']);
      expect(
        (await scm.write({
          ...request,
          'ticket': stale['ticket'],
        }, root))['error'],
        'stale',
      );
      await cubit.refresh();
      await file(name).writeAsString('changed again\n');
      await run(['add', '-A']);
      cubit.setCommitMessage('draft');
      expect(await cubit.commit(), isFalse);
      expect(cubit.state.commitMessage, 'draft');
      expect(cubit.state.errorMessage, GitCubit.staleStatus);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('phone uses one preview of one advertised area and never supplies patch text', () async {
    const name = 'part [1].txt';
    await run(['config', 'core.autocrlf', 'false']);
    await file(name).writeAsString('base\n');
    await git.stageAll(root);
    await git.commit(root, 'base');
    await file(name).writeAsString('base\none\ntwo\n');
    final view = await scm.snapshot(root);
    expect(view['canPatch'], true);
    final open = {'ticket': view['ticket'], 'path': name, 'staged': false};
    expect(
      (await scm.read('scmPatch', {...open, 'staged': true}, root))['error'],
      'stale',
    );
    expect(
      (await scm.read('scmPatch', {
        ...open,
        'path': 'other.txt',
      }, root))['error'],
      'stale',
    );
    final old = await scm.read('scmPatch', open, root);
    final patch = await scm.read('scmPatch', open, root);
    final model = GitPatch.parse(patch['diff'] as String);
    final line = model.hunks.single.lines.singleWhere(
      (row) => row.text == '+one',
    );
    final request = <String, Object?>{
      'action': 'scmApplyPatch',
      'sub': 1,
      'ticket': view['ticket'],
      'patchId': patch['patchId'],
      'lines': [line.id],
    };
    for (final invalid in [
      [],
      [0],
      [9999],
      [line.id, line.id],
      ['1'],
      List.filled(5001, line.id),
    ]) {
      expect(
        (await scm.applyPatch({...request, 'lines': invalid}, root))['error'],
        'rejected',
      );
    }
    expect(
      (await scm.applyPatch({...request, 'diff': 'anything'}, root))['error'],
      'rejected',
    );
    expect(
      (await scm.applyPatch({
        ...request,
        'patchId': old['patchId'],
      }, root))['error'],
      'stale',
    );
    expect((await scm.applyPatch(request, sandbox.path))['error'], 'stale');
    final results = await Future.wait([
      scm.applyPatch(request, root),
      scm.applyPatch(request, root),
    ]);
    expect(results.where((r) => r['ok'] == true), hasLength(1));
    expect(results.where((r) => r['error'] == 'stale'), hasLength(1));
    expect(await run(['show', ':$name']), 'base\none');
    expect(await file(name).readAsString(), 'base\none\ntwo\n');
    final next = await scm.snapshot(root);
    final staged = await scm.read('scmPatch', {
      ...open,
      'ticket': next['ticket'],
      'staged': true,
    }, root);
    final ids = GitPatch.parse(staged['diff'] as String).selectableIds;
    expect(
      (await scm.applyPatch({
        ...request,
        'ticket': next['ticket'],
        'patchId': staged['patchId'],
        'lines': ids.toList(),
      }, root))['ok'],
      true,
    );
    expect(await run(['show', ':$name']), 'base');
    final fresh = await scm.snapshot(root);
    final preview = await scm.read('scmPatch', {
      ...open,
      'ticket': fresh['ticket'],
    }, root);
    await file(name).writeAsString('base\nchanged\ntwo\n');
    expect(
      (await scm.applyPatch({
        ...request,
        'ticket': fresh['ticket'],
        'patchId': preview['patchId'],
      }, root))['error'],
      'stale',
    );
    expect(await run(['show', ':$name']), 'base');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('branch comparison excludes changes made only on main', () async {
    await file('a.txt').writeAsString('base\n');
    await git.stageAll(root);
    await git.commit(root, 'base');
    final base = await run(['rev-parse', 'HEAD']);
    await git.createBranch(root, 'topic');
    await run(['mv', 'a.txt', 'renamed file.txt']);
    await git.commit(root, 'rename');
    final topic = await run(['rev-parse', 'HEAD']);
    await git.checkout(root, 'main');
    await file('other.txt').writeAsString('only main\n');
    await git.stageAll(root);
    await git.commit(root, 'other');
    final main = await run(['rev-parse', 'HEAD']);
    await git.checkout(root, 'topic');
    final result = await review.compare(root, base: 'main');
    expect(result.mergeBase, base);
    expect(result.files.single.kind, GitChangeKind.renamed);
    expect(result.files.single.originalPath, 'a.txt');
    expect(result.files.single.path, 'renamed file.txt');
    expect(
      await review.compareDiff(root, base: 'main', path: 'renamed file.txt'),
      contains('renamed file.txt'),
    );
    await run(['merge', '--no-ff', '-m', 'merge main into topic', 'main']);
    final first = await review.historyGraph(root, limit: 2);
    final next = await review.historyGraph(root, skip: 2, limit: 2);
    expect(first.first.isHead, isTrue);
    expect(first.first.parents, [topic, main]);
    final view = await scm.snapshot(root);
    expect(view['hasGraph'], isTrue);
    final params = {'ticket': view['ticket'], 'skip': 0};
    final history = await scm.read('scmHistory', params, root);
    final head = (history['items'] as List).first as Map;
    expect(head['parents'], [topic, main]);
    expect((head['refs'] as List).any((r) => r['kind'] == 'head'), isTrue);
    await git.checkout(root, 'main');
    expect((await scm.read('scmHistory', params, root))['error'], 'stale');
    expect(first.first.refs.map((ref) => ref.name), contains('topic'));
    expect([first.last.sha, next.first.sha], unorderedEquals([topic, main]));
    expect(next.last.sha, base);
    expect(next.last.parents, isEmpty);
    expect(
      (await review.changes(root, revision: first.first.sha)).single.path,
      'other.txt',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'publish, scoped push and fast-forward pull use a disposable local remote',
    () async {
      final bare = '${sandbox.path}/origin.git';
      await run(['init', '-q', '--bare', '-b', 'main', bare]);
      await run(['remote', 'add', 'origin', bare]);
      await file('base').writeAsString('one');
      await git.stageAll(root);
      await git.commit(root, 'start');
      await git.publishBranch(root, 'main');
      await file('base').writeAsString('two');
      await git.stageAll(root);
      await git.commit(root, 'second');
      final snap = await scm.snapshot(root);
      expect(snap['ahead'], 1);
      expect(
        (await scm.write({'op': 'push', 'ticket': snap['ticket']}, root))['ok'],
        isTrue,
      );
      final second = '${sandbox.path}/second';
      await run(['clone', '-q', bare, second]);
      await identity(second);
      await run(['commit', '--allow-empty', '-m', 'another'], dir: second);
      await run(['push', 'origin', 'main'], dir: second);
      await run(['fetch', 'origin']);
      final updated = await scm.snapshot(root);
      expect(updated['behind'], 1);
      expect(
        (await scm.write({
          'op': 'pull',
          'ticket': updated['ticket'],
        }, root))['ok'],
        isTrue,
      );
      expect(
        await run(['rev-parse', 'HEAD']),
        await run(['rev-parse', 'HEAD'], dir: second),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
