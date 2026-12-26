import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/agent_workspace_inspector.dart';
import 'package:teampilot/services/git/git_command_runner.dart';

const _source = '/repo';
const _directory = '/wt/task';
const _base = 'base000';
const _sourceHead = 'source111';
const _head = 'head222';

const _tree = AgentWorkspace(
  source: _source,
  directory: _directory,
  branch: 'task',
  base: _base,
  targetBranch: 'main',
);

GitCommandResult _ok(String stdout) =>
    GitCommandResult(exitCode: 0, stdout: stdout, stderr: '');

GitCommandResult _fail([int code = 128, String stderr = 'error']) =>
    GitCommandResult(exitCode: code, stdout: '', stderr: stderr);

class _Call {
  const _Call(this.dir, this.args);

  final String dir;
  final List<String> args;
}

class _FakeGitRunner implements GitCommandRunner {
  _FakeGitRunner(this.responses, {this.available = true});

  final Map<String, GitCommandResult> responses;
  final bool available;
  final List<_Call> calls = [];

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(_Call(dir, List<String>.of(args)));
    final result = responses['$dir|${args.join(' ')}'];
    if (result != null) return result;
    return _fail(128, 'unexpected git call: $dir ${args.join(' ')}');
  }
}

Map<String, GitCommandResult> _baseline({
  String? sourceTop = _source,
  String? directoryTop = _directory,
  String? sourceBranch = 'main',
  String? directoryBranch = 'task',
  String? sourceCommon = '$_source/.git',
  String? directoryCommon = '$_source/.git',
  String? resolvedSourceHead = _sourceHead,
  String? resolvedHead = _head,
  String? resolvedBase = _base,
  int? baseToHeadExit = 0,
  int? baseToSourceExit = 0,
  int? headInSourceExit = 1,
  int? sourceInHeadExit = 1,
  String diff = '',
  String pendingStatus = '',
  String sourceStatus = '',
  int? mergeTreeExit = 0,
  String mergeTreeOut = 'tree000\x00',
}) {
  final map = <String, GitCommandResult>{};

  void put(String key, String? stdout) {
    map[key] = stdout == null ? _fail() : _ok(stdout);
  }

  void putExit(int? exit, String key) {
    map[key] = exit == null ? _fail() : (exit == 0 ? _ok('') : _fail(exit));
  }

  put(
    '$_source|rev-parse --show-toplevel',
    sourceTop == null ? null : '$sourceTop\n',
  );
  put(
    '$_directory|rev-parse --show-toplevel',
    directoryTop == null ? null : '$directoryTop\n',
  );
  put(
    '$_source|symbolic-ref --quiet --short HEAD',
    sourceBranch == null ? null : '$sourceBranch\n',
  );
  put(
    '$_directory|symbolic-ref --quiet --short HEAD',
    directoryBranch == null ? null : '$directoryBranch\n',
  );
  put(
    '$_source|rev-parse --path-format=absolute --git-common-dir',
    sourceCommon == null ? null : '$sourceCommon\n',
  );
  put(
    '$_directory|rev-parse --path-format=absolute --git-common-dir',
    directoryCommon == null ? null : '$directoryCommon\n',
  );
  if (resolvedSourceHead != null) {
    put(
      '$_source|rev-parse --verify --quiet HEAD^{commit}',
      '$resolvedSourceHead\n',
    );
  }
  if (resolvedHead != null) {
    put(
      '$_directory|rev-parse --verify --quiet HEAD^{commit}',
      '$resolvedHead\n',
    );
  }
  if (resolvedBase != null) {
    put(
      '$_directory|rev-parse --verify --quiet $_base^{commit}',
      '$resolvedBase\n',
    );
  }
  if (resolvedBase != null && resolvedHead != null && baseToHeadExit != null) {
    putExit(
      baseToHeadExit,
      '$_directory|merge-base --is-ancestor $resolvedBase $resolvedHead',
    );
  }
  if (resolvedBase != null &&
      resolvedSourceHead != null &&
      baseToSourceExit != null) {
    putExit(
      baseToSourceExit,
      '$_directory|merge-base --is-ancestor $resolvedBase $resolvedSourceHead',
    );
  }
  if (resolvedSourceHead != null &&
      resolvedHead != null &&
      resolvedBase != null &&
      baseToHeadExit == 0 &&
      baseToSourceExit == 0) {
    map['$_directory|diff --name-only -z $resolvedBase..$resolvedHead'] = _ok(
      diff,
    );
    map['$_directory|status --porcelain -z --untracked-files=all'] = _ok(
      pendingStatus,
    );
    map['$_source|status --porcelain -z --untracked-files=all'] = _ok(
      sourceStatus,
    );
    if (headInSourceExit != null) {
      putExit(
        headInSourceExit,
        '$_directory|merge-base --is-ancestor $resolvedHead $resolvedSourceHead',
      );
    }
    if (headInSourceExit != 0 && sourceInHeadExit != null) {
      putExit(
        sourceInHeadExit,
        '$_directory|merge-base --is-ancestor $resolvedSourceHead $resolvedHead',
      );
    }
    if (headInSourceExit != 0 &&
        sourceInHeadExit != 0 &&
        mergeTreeExit != null) {
      map['$_directory|merge-tree --write-tree --name-only -z '
          '$resolvedSourceHead $resolvedHead'] = GitCommandResult(
        exitCode: mergeTreeExit,
        stdout: mergeTreeOut,
        stderr: mergeTreeExit == 0 || mergeTreeExit == 1 ? '' : 'unsupported',
      );
    }
  }
  return map;
}

void main() {
  test('clean divergence reports committed, pending and merge data', () async {
    final runner = _FakeGitRunner(
      _baseline(
        diff: 'task file.txt\x00second.dart\x00',
        pendingStatus:
            '?? draft notes.txt\x00 M src/a.dart\x00'
            'R  new name.txt\x00old name.txt\x00',
        mergeTreeExit: 0,
        mergeTreeOut: 'mergedtree\x00',
      ),
    );
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.sourceHead, _sourceHead);
    expect(report.head, _head);
    expect(report.committed, ['task file.txt', 'second.dart']);
    expect(report.pending, ['draft notes.txt', 'src/a.dart', 'new name.txt']);
    expect(report.truncated, isFalse);
    expect(report.sourceDirty, isFalse);
    expect(report.merge, AgentMergeState.clean);
    expect(report.conflicts, isEmpty);

    final keys = runner.calls
        .map((c) => '${c.dir}|${c.args.join(' ')}')
        .toList();
    expect(keys, contains('$_directory|diff --name-only -z $_base..$_head'));
    expect(
      keys,
      contains('$_directory|status --porcelain -z --untracked-files=all'),
    );
    expect(
      keys,
      contains(
        '$_directory|merge-tree --write-tree --name-only -z '
        '$_sourceHead $_head',
      ),
    );
    const readOnly = {
      'rev-parse',
      'symbolic-ref',
      'merge-base',
      'diff',
      'status',
      'merge-tree',
    };
    for (final call in runner.calls) {
      expect(readOnly, contains(call.args.first));
    }
  });

  test('conflict parses conflicted file names including spaces', () async {
    final runner = _FakeGitRunner(
      _baseline(
        diff: 'a b.txt\x00clean.txt\x00second  file.txt\x00',
        mergeTreeExit: 1,
        mergeTreeOut:
            'treeoid\x00a b.txt\x00second  file.txt\x00\x00'
            '1\x00a b.txt\x00Auto-merging\x00Auto-merging a b.txt\n\x00',
      ),
    );
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.conflict);
    expect(report.conflicts, ['a b.txt', 'second  file.txt']);
    expect(report.committed, ['a b.txt', 'clean.txt', 'second  file.txt']);
  });

  test('already merged task branch is unchanged', () async {
    final runner = _FakeGitRunner(
      _baseline(headInSourceExit: 0, diff: '', pendingStatus: ''),
    );
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unchanged);
    expect(report.conflicts, isEmpty);
    expect(runner.calls.where((c) => c.args.first == 'merge-tree'), isEmpty);
  });

  test('target ancestor of task head is fast forward', () async {
    final runner = _FakeGitRunner(
      _baseline(sourceInHeadExit: 0, diff: 'one.txt\x00'),
    );
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.fastForward);
    expect(report.committed, ['one.txt']);
    expect(runner.calls.where((c) => c.args.first == 'merge-tree'), isEmpty);
  });

  test(
    'dirty target worktree is reported without blocking merge state',
    () async {
      final runner = _FakeGitRunner(
        _baseline(sourceStatus: '?? scratch.txt\x00M user.dart\x00'),
      );
      final report = await AgentWorkspaceInspector(
        runner: runner,
      ).inspect(_tree);

      expect(report.sourceDirty, isTrue);
      expect(report.merge, AgentMergeState.clean);
    },
  );

  test('lists are capped at 100 entries and mark truncation', () async {
    final committed = List.generate(
      101,
      (i) => 'committed $i.txt',
    ).map((name) => '$name\x00').join();
    final pending = List.generate(101, (i) => '?? pending $i.txt\x00').join();
    final conflicts = List.generate(101, (i) => 'conflict $i.txt').join('\x00');
    final runner = _FakeGitRunner(
      _baseline(
        diff: committed,
        pendingStatus: pending,
        mergeTreeExit: 1,
        mergeTreeOut: 'treeoid\x00$conflicts\x00\x00',
      ),
    );
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.committed, hasLength(100));
    expect(report.pending, hasLength(100));
    expect(report.conflicts, hasLength(100));
    expect(report.truncated, isTrue);
    expect(report.committed.last, 'committed 99.txt');
    expect(report.pending.last, 'pending 99.txt');
    expect(report.conflicts.last, 'conflict 99.txt');
  });

  test(
    'merge-tree unsupported reports unavailable but keeps summary',
    () async {
      final runner = _FakeGitRunner(
        _baseline(
          diff: 'work.txt\x00',
          pendingStatus: '?? draft.txt\x00',
          sourceStatus: '?? dirty.txt\x00',
          mergeTreeExit: 129,
          mergeTreeOut: '',
        ),
      );
      final report = await AgentWorkspaceInspector(
        runner: runner,
      ).inspect(_tree);

      expect(report.merge, AgentMergeState.unavailable);
      expect(report.sourceHead, _sourceHead);
      expect(report.head, _head);
      expect(report.committed, ['work.txt']);
      expect(report.pending, ['draft.txt']);
      expect(report.sourceDirty, isTrue);
      expect(report.conflicts, isEmpty);
    },
  );

  test('unexpected merge-tree failure is unavailable', () async {
    final runner = _FakeGitRunner(
      _baseline(mergeTreeExit: 128, mergeTreeOut: ''),
    );
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
  });

  test(
    'git unavailable returns unavailable without running commands',
    () async {
      final runner = _FakeGitRunner(_baseline(), available: false);
      final report = await AgentWorkspaceInspector(
        runner: runner,
      ).inspect(_tree);

      expect(report.merge, AgentMergeState.unavailable);
      expect(report.sourceHead, isEmpty);
      expect(report.committed, isEmpty);
      expect(runner.calls, isEmpty);
    },
  );

  test('worktree branch mismatch returns unavailable', () async {
    final runner = _FakeGitRunner(_baseline(directoryBranch: 'other'));
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
    expect(report.sourceHead, isEmpty);
  });

  test('target branch mismatch returns unavailable', () async {
    final runner = _FakeGitRunner(_baseline(sourceBranch: 'develop'));
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
  });

  test('worktree path mismatch returns unavailable', () async {
    final runner = _FakeGitRunner(_baseline(directoryTop: '/elsewhere'));
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
  });

  test('different common repository returns unavailable', () async {
    final runner = _FakeGitRunner(_baseline(directoryCommon: '/other/.git'));
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
  });

  test('base commit not ancestor returns unavailable', () async {
    final runner = _FakeGitRunner(_baseline(baseToHeadExit: 1));
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
  });

  test('missing base commit returns unavailable', () async {
    final runner = _FakeGitRunner(_baseline(resolvedBase: null));
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
  });

  test('runner exceptions return unavailable', () async {
    final runner = _ThrowingGitRunner();
    final report = await AgentWorkspaceInspector(runner: runner).inspect(_tree);

    expect(report.merge, AgentMergeState.unavailable);
  });
}

class _ThrowingGitRunner implements GitCommandRunner {
  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) {
    throw StateError('boom');
  }
}
