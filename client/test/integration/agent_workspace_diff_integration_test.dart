@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/agent_workspace_diff.dart';
import 'package:teampilot/services/chat/agent_workspace_inspector.dart';

const String _specialPath = 'spaced folder/(draft) #1 + @2.txt';
const String _largeMarker = 'LARGE_LINE_';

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
    final raw = await Directory.systemTemp.createTemp('tp-agent-diff-');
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
    await _git(source.path, ['config', 'core.fsmonitor', 'false']);
    await _write(root.path, 'empty-ignore', '');
    await _git(source.path, [
      'config',
      'core.excludesFile',
      '${root.path}/empty-ignore',
    ]);

    await _write(source.path, 'notes.txt', 'line 1\nline 2\nline 3\n');
    await _write(source.path, 'conflict.txt', 'base conflict\n');
    await _write(source.path, 'staged.txt', 'base staged\n');
    await _write(source.path, 'commit only.txt', 'base commit\n');
    await _write(source.path, _specialPath, 'base special\n');
    await File(
      '${source.path}/binary.bin',
    ).writeAsBytes([0, 1, 2, 3, 0, 10, 13]);
    await File('${source.path}/.env').writeAsString('SECRET=1\n');
    await File('${source.path}/private.key').writeAsString('key 1\n');
    await _git(source.path, ['add', '-A']);
    await _git(source.path, ['commit', '-qm', 'base']);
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

    await _write(worktree.path, 'conflict.txt', 'task conflict\n');
    await _write(worktree.path, _specialPath, 'task special\n');
    await _write(worktree.path, 'commit only.txt', 'task commit\n');
    await File('${worktree.path}/binary.bin').writeAsBytes([0, 9, 8, 7, 0, 1]);
    await File('${worktree.path}/.env').writeAsString('SECRET=2\n');
    await File('${worktree.path}/private.key').writeAsString('key 2\n');
    final large = StringBuffer();
    for (var i = 0; i < 2600; i++) {
      large.writeln('$_largeMarker${i.toString().padLeft(4, '0')} ${'x' * 64}');
    }
    await _write(worktree.path, 'large.txt', large.toString());
    await _commitAll(worktree.path, 'task changes');

    await _write(source.path, 'conflict.txt', 'main conflict\n');
    await _commitAll(source.path, 'main changes');

    await _write(worktree.path, 'notes.txt', 'line 1\npending line\n');
    await _write(worktree.path, 'staged.txt', 'staged change\n');
    await _git(worktree.path, ['add', '--', 'staged.txt']);
    await _write(worktree.path, 'untracked.txt', 'untracked content\n');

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

Future<String> _state(_Fixture fixture) async {
  final parts = <String>[];
  for (final dir in [fixture.source.path, fixture.worktree.path]) {
    parts.add(await _gitOut(dir, ['rev-parse', 'HEAD']));
    parts.add(await _gitOut(dir, ['symbolic-ref', '--short', 'HEAD']));
    parts.add(await _gitOut(dir, ['status', '--porcelain=v1']));
  }
  return parts.join('\n---\n');
}

void main() {
  test(
    'reads committed, pending and conflict diffs from a real worktree',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(() => fixture.root.delete(recursive: true));
      final inspector = AgentWorkspaceInspector();
      final tree = fixture.tree;
      final report = await inspector.inspect(tree);
      expect(report.merge, AgentMergeState.conflict);
      expect(report.conflicts, contains('conflict.txt'));
      expect(
        report.pending,
        containsAll(['notes.txt', 'staged.txt', 'untracked.txt']),
      );
      expect(
        report.committed,
        containsAll([
          'commit only.txt',
          _specialPath,
          'binary.bin',
          'large.txt',
        ]),
      );
      final reader = AgentWorkspaceDiffReader(inspect: inspector.inspect);

      final committed = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.committed,
        'commit only.txt',
        active: () => true,
      );
      expect(committed, isNotNull);
      expect(committed!.binary, isFalse);
      expect(committed.truncated, isFalse);
      expect(committed.patch, contains('-base commit'));
      expect(committed.patch, contains('+task commit'));

      final special = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.committed,
        _specialPath,
        active: () => true,
      );
      expect(special, isNotNull);
      expect(special!.patch, contains('-base special'));
      expect(special.patch, contains('+task special'));
      expect(special.patch, contains(_specialPath));

      final pending = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.pending,
        'notes.txt',
        active: () => true,
      );
      expect(pending, isNotNull);
      expect(pending!.patch, contains('-line 2'));
      expect(pending.patch, contains('+pending line'));

      final staged = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.pending,
        'staged.txt',
        active: () => true,
      );
      expect(staged, isNotNull);
      expect(staged!.patch, contains('-base staged'));
      expect(staged.patch, contains('+staged change'));

      final untracked = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.pending,
        'untracked.txt',
        active: () => true,
      );
      expect(untracked, isNull);

      final conflict = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.conflict,
        'conflict.txt',
        active: () => true,
      );
      expect(conflict, isNotNull);
      expect(conflict!.patch, contains('-main conflict'));
      expect(conflict.patch, contains('+task conflict'));

      final binary = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.committed,
        'binary.bin',
        active: () => true,
      );
      expect(binary, isNotNull);
      expect(binary!.binary, isTrue);
      expect(binary.patch, AgentWorkspaceDiffReader.binaryNotice);
      expect(binary.truncated, isFalse);

      final large = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.committed,
        'large.txt',
        active: () => true,
      );
      expect(large, isNotNull);
      expect(large!.truncated, isTrue);
      expect(large.binary, isFalse);
      expect(large.patch, contains(_largeMarker));
      expect(
        utf8.encode(large.patch).length,
        lessThanOrEqualTo(AgentWorkspaceDiffReader.defaultMaxBytes),
      );

      final inactive = await reader.read(
        tree,
        report,
        AgentWorkspaceDiffKind.committed,
        'commit only.txt',
        active: () => false,
      );
      expect(inactive, isNull);
    },
  );

  test(
    'rejects sensitive, absolute and malicious paths and keeps state intact',
    () async {
      final fixture = await _Fixture.create();
      addTearDown(() => fixture.root.delete(recursive: true));
      final inspector = AgentWorkspaceInspector();
      final tree = fixture.tree;
      final report = await inspector.inspect(tree);
      expect(report.committed, containsAll(['.env', 'private.key']));
      final reader = AgentWorkspaceDiffReader(inspect: inspector.inspect);
      final before = await _state(fixture);
      final badPaths = [
        '.env',
        'private.key',
        '.git/config',
        '../escape.txt',
        'spaced folder/../../notes.txt',
        '${fixture.worktree.path}/notes.txt',
        '/etc/passwd',
        '--output=out.txt',
        ':(glob)*',
        'notes.txt\u0000',
        'notes.txt\n',
        'notes.txt ',
      ];
      for (final path in badPaths) {
        expect(
          await reader.read(
            tree,
            report,
            AgentWorkspaceDiffKind.committed,
            path,
            active: () => true,
          ),
          isNull,
          reason: path,
        );
        expect(
          await reader.read(
            tree,
            report,
            AgentWorkspaceDiffKind.pending,
            path,
            active: () => true,
          ),
          isNull,
          reason: path,
        );
      }
      expect(await _state(fixture), before);
    },
  );

  test('rejects a stale report after the task branch advances', () async {
    final fixture = await _Fixture.create();
    addTearDown(() => fixture.root.delete(recursive: true));
    final inspector = AgentWorkspaceInspector();
    final tree = fixture.tree;
    final stale = await inspector.inspect(tree);
    final reader = AgentWorkspaceDiffReader(inspect: inspector.inspect);

    final fresh = await inspector.inspect(tree);
    expect(
      await reader.read(
        tree,
        fresh,
        AgentWorkspaceDiffKind.committed,
        'commit only.txt',
        active: () => true,
      ),
      isNotNull,
    );

    await _write(tree.directory, 'later.txt', 'later\n');
    await _commitAll(tree.directory, 'later');
    final advancedHead = await _gitOut(tree.directory, ['rev-parse', 'HEAD']);
    expect(advancedHead, isNot(stale.head));

    final before = await _state(fixture);
    expect(
      await reader.read(
        tree,
        fresh,
        AgentWorkspaceDiffKind.committed,
        'commit only.txt',
        active: () => true,
      ),
      isNull,
    );
    expect(
      await reader.read(
        tree,
        stale,
        AgentWorkspaceDiffKind.pending,
        'notes.txt',
        active: () => true,
      ),
      isNull,
    );
    expect(await _state(fixture), before);
    expect(await _gitOut(tree.source, ['rev-parse', 'HEAD']), stale.sourceHead);
    expect(await _gitOut(tree.directory, ['rev-parse', 'HEAD']), advancedHead);
    expect(
      await _gitOut(tree.source, ['symbolic-ref', '--short', 'HEAD']),
      'main',
    );
    expect(
      await _gitOut(tree.directory, ['symbolic-ref', '--short', 'HEAD']),
      'task',
    );
  });
}
