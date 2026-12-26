@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:teampilot/services/chat/agent_worktree_creator.dart';
import 'package:teampilot/services/git/git_service.dart' show GitException;

Future<ProcessResult> _runGit(String dir, List<String> args) {
  return Process.run('git', [
    '--no-optional-locks',
    '-c',
    'core.quotePath=false',
    '-C',
    dir,
    ...args,
  ]);
}

Future<String> _git(String dir, List<String> args) async {
  final result = await _runGit(dir, args);
  expect(result.exitCode, 0, reason: 'git ${args.join(' ')}: ${result.stderr}');
  return (result.stdout as String).trim();
}

bool _samePath(String a, String b) {
  final left = p.normalize(a).replaceAll('\\', '/');
  final right = p.normalize(b).replaceAll('\\', '/');
  return Platform.isWindows
      ? left.toLowerCase() == right.toLowerCase()
      : left == right;
}

class _Fixture {
  _Fixture(this.root, this.repo, this.parent);

  final Directory root;
  final Directory repo;
  final Directory parent;

  static Future<_Fixture> create() async {
    final root = await Directory.systemTemp.createTemp('tp agent wt ');
    final repo = Directory(p.join(root.path, 'source repo'));
    final parent = Directory(p.join(root.path, 'work trees'));
    await repo.create(recursive: true);
    await parent.create(recursive: true);
    await _git(repo.path, ['init', '-q']);
    await _git(repo.path, ['config', 'core.autocrlf', 'false']);
    await _git(repo.path, [
      'config',
      'core.hooksPath',
      p.join(root.path, 'no-hooks'),
    ]);
    await _git(repo.path, ['symbolic-ref', 'HEAD', 'refs/heads/main']);
    await File(p.join(repo.path, 'hello.txt')).writeAsString('committed\n');
    await _git(repo.path, ['add', '--', 'hello.txt']);
    await _git(repo.path, [
      '-c',
      'user.name=TeamPilot',
      '-c',
      'user.email=test@example.invalid',
      '-c',
      'commit.gpgsign=false',
      'commit',
      '-qm',
      'initial',
    ]);
    return _Fixture(root, repo, parent);
  }

  Future<int> worktreeCount() async {
    final out = await _git(repo.path, ['worktree', 'list', '--porcelain']);
    return RegExp(r'^worktree ', multiLine: true).allMatches(out).length;
  }

  Future<List<String>> entriesUnderParent() async {
    if (!await parent.exists()) return const [];
    return parent.listSync().map((entity) => p.basename(entity.path)).toList()
      ..sort();
  }
}

void main() {
  test(
    'creates an isolated worktree from committed HEAD in paths with spaces',
    () async {
      final fx = await _Fixture.create();
      addTearDown(() => fx.root.delete(recursive: true));

      final marker = File(p.join(fx.parent.path, 'keep me.txt'));
      await marker.writeAsString('untouched');
      // Uncommitted changes in the source must never leak into the new tree.
      await File(p.join(fx.repo.path, 'hello.txt')).writeAsString('dirty\n');
      await File(p.join(fx.repo.path, 'untracked.txt')).writeAsString('local');
      final sub = Directory(p.join(fx.repo.path, 'sub dir'));
      await sub.create();
      final head = await _git(fx.repo.path, ['rev-parse', 'HEAD']);

      final creator = AgentWorktreeCreator();
      final workspace = await creator.create(sub.path, fx.parent.path);

      expect(_samePath(workspace.source, fx.repo.path), isTrue);
      expect(_samePath(p.dirname(workspace.directory), fx.parent.path), isTrue);
      expect(
        workspace.branch,
        matches(RegExp(r'^teampilot/agent-[a-z0-9-]+$')),
      );
      expect(
        p.basename(workspace.directory),
        matches(RegExp(r'^agent-[a-z0-9-]+$')),
      );
      expect(workspace.base, head);
      expect(workspace.targetBranch, 'main');

      final tree = Directory(workspace.directory);
      expect(await tree.exists(), isTrue);
      expect(
        await File(p.join(tree.path, 'hello.txt')).readAsString(),
        'committed\n',
      );
      expect(await File(p.join(tree.path, 'untracked.txt')).exists(), isFalse);
      expect(await _git(tree.path, ['rev-parse', 'HEAD']), head);
      expect(
        await _git(tree.path, ['symbolic-ref', '--short', 'HEAD']),
        workspace.branch,
      );
      expect(
        _samePath(
          await _git(tree.path, ['rev-parse', '--show-toplevel']),
          tree.path,
        ),
        isTrue,
      );

      // The source keeps its dirty state and untracked file; nothing was cleaned.
      expect(
        await File(p.join(fx.repo.path, 'hello.txt')).readAsString(),
        'dirty\n',
      );
      expect(
        await File(p.join(fx.repo.path, 'untracked.txt')).exists(),
        isTrue,
      );
      expect(
        await _git(fx.repo.path, ['symbolic-ref', '--short', 'HEAD']),
        'main',
      );
      expect(await _git(fx.repo.path, ['rev-parse', 'HEAD']), head);
      expect(await marker.readAsString(), 'untouched');
      expect(await fx.worktreeCount(), 2);

      // The new tree is independent from the source working tree.
      await File(p.join(tree.path, 'only in tree.txt')).writeAsString('x');
      expect(
        await File(p.join(fx.repo.path, 'only in tree.txt')).exists(),
        isFalse,
      );

      final entries = await fx.entriesUnderParent();
      expect(entries, contains('keep me.txt'));
      expect(entries, contains(p.basename(workspace.directory)));
    },
  );

  test(
    'parallel creations allocate distinct branches and directories',
    () async {
      final fx = await _Fixture.create();
      addTearDown(() => fx.root.delete(recursive: true));

      final creator = AgentWorktreeCreator();
      final workspaces = await Future.wait([
        for (var i = 0; i < 4; i++)
          creator.create(fx.repo.path, fx.parent.path),
      ]);

      expect(workspaces.map((w) => w.branch).toSet(), hasLength(4));
      expect(workspaces.map((w) => w.directory).toSet(), hasLength(4));
      for (final workspace in workspaces) {
        expect(await Directory(workspace.directory).exists(), isTrue);
        expect(
          await _git(workspace.directory, ['symbolic-ref', '--short', 'HEAD']),
          workspace.branch,
        );
        expect(
          await _git(workspace.directory, ['rev-parse', 'HEAD']),
          workspace.base,
        );
      }
      expect(await fx.worktreeCount(), 5);
    },
  );

  test('rejects detached HEAD without creating or cleaning anything', () async {
    final fx = await _Fixture.create();
    addTearDown(() => fx.root.delete(recursive: true));

    await _git(fx.repo.path, ['checkout', '-q', '--detach', 'HEAD']);
    final dirty = File(p.join(fx.repo.path, 'uncommitted.txt'));
    await dirty.writeAsString('keep');
    final before = await fx.worktreeCount();

    await expectLater(
      AgentWorktreeCreator().create(fx.repo.path, fx.parent.path),
      throwsA(isA<GitException>()),
    );

    expect(await fx.worktreeCount(), before);
    expect(await fx.entriesUnderParent(), isEmpty);
    expect(await dirty.readAsString(), 'keep');
  });

  test('rejects non-git directories', () async {
    final root = await Directory.systemTemp.createTemp('tp agent wt plain ');
    addTearDown(() => root.delete(recursive: true));
    final plain = Directory(p.join(root.path, 'not a repo'));
    final parent = Directory(p.join(root.path, 'work trees'));
    await plain.create();
    await parent.create();

    await expectLater(
      AgentWorktreeCreator().create(plain.path, parent.path),
      throwsA(isA<GitException>()),
    );
    expect(await parent.list().isEmpty, isTrue);
  });
}
