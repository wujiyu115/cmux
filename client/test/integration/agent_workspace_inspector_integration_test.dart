@Tags(['integration', 'cross-platform'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/agent_workspace_ops.dart';
import 'package:teampilot/services/chat/agent_worktree_creator.dart';
import 'package:teampilot/services/chat/agent_workspace_inspector.dart';
import 'package:teampilot/services/git/git_command_runner.dart';

class _Fixture {
  _Fixture({
    required this.root,
    required this.source,
    required this.worktree,
    required this.base,
  });

  final Directory root;
  final Directory source;
  final Directory worktree;
  final String base;

  AgentWorkspace get tree => AgentWorkspace(
    source: source.path,
    directory: worktree.path,
    branch: 'task',
    base: base,
    targetBranch: 'main',
  );

  static Future<_Fixture> create() async {
    final raw = await Directory.systemTemp.createTemp('tp-agent-workspace-');
    final resolved = await raw.resolveSymbolicLinks();
    final root = Directory(resolved);
    final source = Directory('${root.path}/source');
    final worktree = Directory('${root.path}/worktree');
    await source.create(recursive: true);
    await _git(source.path, ['init', '-q', '-b', 'main']);
    await _git(source.path, [
      'config',
      'core.hooksPath',
      '${root.path}/no-hooks',
    ]);
    await _git(source.path, ['config', 'user.name', 'TeamPilot']);
    await _git(source.path, ['config', 'user.email', 'test@example.invalid']);
    await _git(source.path, ['config', 'commit.gpgsign', 'false']);
    await _git(source.path, ['config', 'core.autocrlf', 'false']);
    await _write(source.path, 'shared notes.txt', 'line 1\nline 2\nline 3\n');
    await _git(source.path, ['add', '--', 'shared notes.txt']);
    await _git(source.path, ['commit', '-qm', 'initial']);
    final base = await _gitOut(source.path, ['rev-parse', 'HEAD']);
    await _git(source.path, [
      'worktree',
      'add',
      '-q',
      '--no-track',
      '-b',
      'task',
      worktree.path,
      'HEAD',
    ]);
    return _Fixture(root: root, source: source, worktree: worktree, base: base);
  }
}

Future<void> _git(String dir, List<String> args) async {
  final result = await Process.run('git', args, workingDirectory: dir);
  expect(
    result.exitCode,
    0,
    reason: 'git ${args.join(' ')} failed: ${result.stderr}',
  );
}

Future<String> _gitOut(String dir, List<String> args) async {
  final result = await Process.run('git', args, workingDirectory: dir);
  expect(
    result.exitCode,
    0,
    reason: 'git ${args.join(' ')} failed: ${result.stderr}',
  );
  return result.stdout.toString().trim();
}

Future<void> _write(String dir, String name, String content) async {
  final file = File('$dir/$name');
  await file.parent.create(recursive: true);
  await file.writeAsString(content);
}

Future<void> _commitAll(String dir, String message) async {
  await _git(dir, ['add', '-A']);
  await _git(dir, ['commit', '-qm', message]);
}

void main() {
  test(
    'only a fresh clean review advances the exact source commit, keeping both trees',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(() => fixture.root.delete(recursive: true));
      final tree = await AgentWorktreeCreator().create(
        fixture.source.path,
        '${fixture.root.path}/work areas',
      );
      final inspector = AgentWorkspaceInspector();
      final action = AgentFastForward(inspector.inspect);
      await _write(tree.directory, 'one.txt', 'from task');
      await _commitAll(tree.directory, 'first');
      final first = await inspector.inspect(tree);
      expect(first.merge, AgentMergeState.fastForward);
      expect(first.committed, ['one.txt']);
      await _write(tree.directory, 'two.txt', 'more');
      await _commitAll(tree.directory, 'second');
      await expectLater(action.run(tree, first, () => true), throwsStateError);
      expect(await _gitOut(tree.source, ['rev-parse', 'HEAD']), fixture.base);
      final latest = await inspector.inspect(tree);
      final marker = File('${tree.source}/local draft.txt');
      await marker.writeAsString('untracked');
      await expectLater(action.run(tree, latest, () => true), throwsStateError);
      expect(await marker.readAsString(), 'untracked');
      await marker.delete();
      await action.run(tree, latest, () => true);
      expect(await _gitOut(tree.source, ['rev-parse', 'HEAD']), latest.head);
      expect(await _gitOut(tree.directory, ['rev-parse', 'HEAD']), latest.head);
      expect(await File('${tree.source}/one.txt').readAsString(), 'from task');
      expect(await _gitOut(tree.source, ['branch', '--show-current']), 'main');
      expect(
        await _gitOut(tree.directory, ['branch', '--show-current']),
        tree.branch,
      );
      expect((await inspector.inspect(tree)).merge, AgentMergeState.unchanged);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'real git reports unchanged, fast-forward, clean divergence, pending and '
    'names with spaces',
    () async {
      final fx = await _Fixture.create();
      addTearDown(() => fx.root.delete(recursive: true));
      final inspector = AgentWorkspaceInspector(
        runner: LocalGitCommandRunner(),
      );

      var report = await inspector.inspect(fx.tree);
      expect(report.merge, AgentMergeState.unchanged);
      expect(report.committed, isEmpty);
      expect(report.pending, isEmpty);
      expect(report.conflicts, isEmpty);
      expect(report.truncated, isFalse);
      expect(report.sourceDirty, isFalse);
      expect(report.sourceHead, fx.base);
      expect(report.head, fx.base);

      await _write(fx.worktree.path, 'task notes.txt', 'task\n');
      await _commitAll(fx.worktree.path, 'task commit');
      final taskHead = await _gitOut(fx.worktree.path, ['rev-parse', 'HEAD']);
      report = await inspector.inspect(fx.tree);
      expect(report.merge, AgentMergeState.fastForward);
      expect(report.committed, ['task notes.txt']);
      expect(report.pending, isEmpty);
      expect(report.head, taskHead);
      expect(report.sourceHead, fx.base);

      await _write(fx.source.path, 'main notes.txt', 'main\n');
      await _commitAll(fx.source.path, 'main commit');
      final sourceHead = await _gitOut(fx.source.path, ['rev-parse', 'HEAD']);
      report = await inspector.inspect(fx.tree);
      expect(report.merge, AgentMergeState.clean);
      expect(report.sourceHead, sourceHead);
      expect(report.committed, ['task notes.txt']);
      expect(report.conflicts, isEmpty);
      expect(report.sourceDirty, isFalse);

      await _write(fx.worktree.path, 'draft notes.txt', 'draft\n');
      await _write(
        fx.worktree.path,
        'shared notes.txt',
        'line 1\nchanged\nline 3\n',
      );
      report = await inspector.inspect(fx.tree);
      expect(report.merge, AgentMergeState.clean);
      expect(report.pending, hasLength(2));
      expect(
        report.pending,
        containsAll(['draft notes.txt', 'shared notes.txt']),
      );
      expect(report.sourceDirty, isFalse);

      await _write(fx.source.path, 'scratch file.txt', 'scratch\n');
      report = await inspector.inspect(fx.tree);
      expect(report.sourceDirty, isTrue);
      expect(report.merge, AgentMergeState.clean);

      expect(
        await _gitOut(fx.source.path, ['symbolic-ref', '--short', 'HEAD']),
        'main',
      );
      expect(
        await _gitOut(fx.worktree.path, ['symbolic-ref', '--short', 'HEAD']),
        'task',
      );
      expect(await _gitOut(fx.worktree.path, ['rev-parse', 'HEAD']), taskHead);
      expect(
        await _gitOut(fx.worktree.path, ['diff', '--cached', '--name-only']),
        isEmpty,
      );
      expect(File('${fx.source.path}/.git/MERGE_HEAD').existsSync(), isFalse);
    },
  );

  test('real git reports conflicts without touching either worktree', () async {
    final fx = await _Fixture.create();
    addTearDown(() => fx.root.delete(recursive: true));
    final inspector = AgentWorkspaceInspector(runner: LocalGitCommandRunner());

    await _write(
      fx.worktree.path,
      'shared notes.txt',
      'task line\nline 2\nline 3\n',
    );
    await _commitAll(fx.worktree.path, 'task change');
    await _write(
      fx.source.path,
      'shared notes.txt',
      'main line\nline 2\nline 3\n',
    );
    await _commitAll(fx.source.path, 'main change');
    final taskHead = await _gitOut(fx.worktree.path, ['rev-parse', 'HEAD']);
    final sourceHead = await _gitOut(fx.source.path, ['rev-parse', 'HEAD']);

    final report = await inspector.inspect(fx.tree);
    expect(report.merge, AgentMergeState.conflict);
    expect(report.conflicts, ['shared notes.txt']);
    expect(report.committed, ['shared notes.txt']);
    expect(report.pending, isEmpty);
    expect(report.sourceDirty, isFalse);
    expect(report.sourceHead, sourceHead);
    expect(report.head, taskHead);

    expect(await _gitOut(fx.worktree.path, ['rev-parse', 'HEAD']), taskHead);
    expect(await _gitOut(fx.source.path, ['rev-parse', 'HEAD']), sourceHead);
    expect(
      await _gitOut(fx.source.path, ['symbolic-ref', '--short', 'HEAD']),
      'main',
    );
    expect(
      await _gitOut(fx.worktree.path, ['symbolic-ref', '--short', 'HEAD']),
      'task',
    );
    expect(
      await File('${fx.source.path}/shared notes.txt').readAsString(),
      startsWith('main line'),
    );
    expect(
      await File('${fx.worktree.path}/shared notes.txt').readAsString(),
      startsWith('task line'),
    );
    expect(await _gitOut(fx.source.path, ['status', '--porcelain']), isEmpty);
    expect(await _gitOut(fx.worktree.path, ['status', '--porcelain']), isEmpty);
    expect(File('${fx.source.path}/.git/MERGE_HEAD').existsSync(), isFalse);
  });
}
