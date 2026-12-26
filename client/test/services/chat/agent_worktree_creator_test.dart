import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:teampilot/services/chat/agent_worktree_creator.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_service.dart' show GitException;

const String _head = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _otherHead = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

class _CreatedWorktree {
  _CreatedWorktree({
    required this.path,
    required this.branch,
    required this.head,
  });

  final String path;
  final String branch;
  final String head;
}

/// In-memory git runner that emulates the handful of commands the creator
/// issues. Paths live only in memory: the creator performs no filesystem IO.
class _FakeGit implements GitCommandRunner {
  _FakeGit({String? root, this.branch = 'main', this.head = _head})
    : root = root ?? p.absolute(p.join('tp fake repo', 'root with space'));

  final String root;
  String? branch;
  String head;

  bool available = true;
  bool throwOnRun = false;
  bool notGit = false;
  bool noCommit = false;
  int listExitCode = 0;
  int? addExitCode;
  String addError = '';
  bool registerAfterAdd = true;
  bool omitFromList = false;
  int showRefExistsTimes = 0;
  int failAddAlreadyExistsTimes = 0;
  String? postTopLevelOverride;
  String? postHeadOverride;
  String? postBranchOverride;
  bool postDetached = false;
  String? commonDirOverrideForTarget;

  final calls = <(String, List<String>)>[];
  final created = <String, _CreatedWorktree>{};

  List<_CreatedWorktree> get _rows {
    final rows = <_CreatedWorktree>[];
    rows.add(
      _CreatedWorktree(
        path: root,
        branch: branch == null ? '' : 'refs/heads/$branch',
        head: head,
      ),
    );
    if (!omitFromList) {
      rows.addAll(
        created.values.map(
          (v) => _CreatedWorktree(
            path: v.path,
            branch: 'refs/heads/${v.branch}',
            head: v.head,
          ),
        ),
      );
    }
    return rows;
  }

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add((dir, List<String>.of(args)));
    if (throwOnRun) throw StateError('spawn failed');

    final target = created[dir];
    if (target != null && _looksLikeTargetDir(dir)) {
      return _runInCreated(dir, target, args);
    }
    if (notGit || (dir != root && !p.isWithin(root, dir))) {
      return const GitCommandResult(
        exitCode: 128,
        stdout: '',
        stderr: 'fatal: not a git repository',
      );
    }
    return _runInSource(dir, args);
  }

  bool _looksLikeTargetDir(String dir) => created.containsKey(dir);

  GitCommandResult _runInSource(String dir, List<String> args) {
    if (args.length >= 2 && args[0] == 'rev-parse') {
      if (args[1] == '--show-toplevel') {
        return GitCommandResult(exitCode: 0, stdout: '$root\n', stderr: '');
      }
      if (args[1] == '--verify' &&
          args.length > 2 &&
          args[2] == 'HEAD^{commit}') {
        if (noCommit) {
          return const GitCommandResult(
            exitCode: 128,
            stdout: '',
            stderr: 'fatal: Needed a single revision',
          );
        }
        return GitCommandResult(exitCode: 0, stdout: '$head\n', stderr: '');
      }
      if (args[1] == '--git-common-dir') {
        return GitCommandResult(
          exitCode: 0,
          stdout: '${p.join(root, '.git')}\n',
          stderr: '',
        );
      }
    }
    if (args.length >= 4 &&
        args[0] == 'symbolic-ref' &&
        args[1] == '--quiet' &&
        args[2] == '--short' &&
        args[3] == 'HEAD') {
      final current = branch;
      if (current == null) {
        return const GitCommandResult(exitCode: 1, stdout: '', stderr: '');
      }
      return GitCommandResult(exitCode: 0, stdout: '$current\n', stderr: '');
    }
    if (args.length >= 4 && args[0] == 'show-ref' && args[1] == '--verify') {
      if (showRefExistsTimes > 0) {
        showRefExistsTimes--;
        return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
      }
      return const GitCommandResult(exitCode: 1, stdout: '', stderr: '');
    }
    if (args.length == 3 &&
        args[0] == 'worktree' &&
        args[1] == 'list' &&
        args[2] == '--porcelain') {
      if (listExitCode != 0) {
        return GitCommandResult(
          exitCode: listExitCode,
          stdout: '',
          stderr: 'fatal: list failed',
        );
      }
      final buffer = StringBuffer();
      for (final row in _rows) {
        buffer.writeln('worktree ${row.path}');
        buffer.writeln('HEAD ${row.head}');
        if (row.branch.isNotEmpty) buffer.writeln('branch ${row.branch}');
        buffer.writeln();
      }
      return GitCommandResult(
        exitCode: 0,
        stdout: buffer.toString(),
        stderr: '',
      );
    }
    if (args.length >= 3 && args[0] == 'worktree' && args[1] == 'add') {
      if (failAddAlreadyExistsTimes > 0) {
        failAddAlreadyExistsTimes--;
        return const GitCommandResult(
          exitCode: 128,
          stdout: '',
          stderr: "fatal: worktree path already exists",
        );
      }
      final code = addExitCode;
      if (code != null) {
        return GitCommandResult(exitCode: code, stdout: '', stderr: addError);
      }
      final branchIndex = args.indexOf('-b');
      final newBranch = args[branchIndex + 1];
      final newPath = args[branchIndex + 2];
      final base = args[branchIndex + 3];
      final row = _CreatedWorktree(
        path: newPath,
        branch: newBranch,
        head: base,
      );
      if (registerAfterAdd) created[newPath] = row;
      return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
    }
    return GitCommandResult(
      exitCode: 128,
      stdout: '',
      stderr: 'fatal: unexpected fake command ${args.join(' ')}',
    );
  }

  GitCommandResult _runInCreated(
    String dir,
    _CreatedWorktree row,
    List<String> args,
  ) {
    if (args.length >= 2 && args[0] == 'rev-parse') {
      if (args[1] == '--show-toplevel') {
        return GitCommandResult(
          exitCode: 0,
          stdout: '${postTopLevelOverride ?? dir}\n',
          stderr: '',
        );
      }
      if (args[1] == '--verify' &&
          args.length > 2 &&
          args[2] == 'HEAD^{commit}') {
        return GitCommandResult(
          exitCode: 0,
          stdout: '${postHeadOverride ?? row.head}\n',
          stderr: '',
        );
      }
      if (args[1] == '--git-common-dir') {
        return GitCommandResult(
          exitCode: 0,
          stdout: '${commonDirOverrideForTarget ?? p.join(root, '.git')}\n',
          stderr: '',
        );
      }
    }
    if (args.length >= 4 && args[0] == 'symbolic-ref') {
      if (postDetached) {
        return const GitCommandResult(exitCode: 1, stdout: '', stderr: '');
      }
      return GitCommandResult(
        exitCode: 0,
        stdout: '${postBranchOverride ?? row.branch}\n',
        stderr: '',
      );
    }
    return GitCommandResult(
      exitCode: 128,
      stdout: '',
      stderr: 'fatal: unexpected fake target command ${args.join(' ')}',
    );
  }
}

class _Harness {
  _Harness({String? root, String? branch = 'main', String head = _head})
    : git = _FakeGit(root: root, branch: branch, head: head) {
    creator = AgentWorktreeCreator(runner: git);
  }

  final _FakeGit git;
  late final AgentWorktreeCreator creator;
  final parent = p.normalize(
    p.absolute(p.join('tp fake worktrees', 'my trees')),
  );
  final cwd = p.normalize(
    p.absolute(p.join('tp fake repo', 'root with space')),
  );

  Future<void> noDestructiveCommands() async {
    for (final (_, args) in git.calls) {
      expect(args, isNot(contains('remove')), reason: args.join(' '));
      expect(args, isNot(contains('prune')), reason: args.join(' '));
      expect(args, isNot(contains('reset')), reason: args.join(' '));
      expect(args, isNot(contains('--force')), reason: args.join(' '));
      expect(args, isNot(contains('-D')), reason: args.join(' '));
      expect(args, isNot(contains('clean')), reason: args.join(' '));
    }
  }
}

void main() {
  test(
    'creates a generated worktree from committed HEAD with spaces',
    () async {
      final h = _Harness(branch: 'main', head: _head);
      // Run from a subdirectory to prove the repository root is resolved.
      final subdir = p.join(h.cwd, 'sub dir');
      final workspace = await h.creator.create(subdir, h.parent);

      expect(workspace.source, p.normalize(h.git.root));
      expect(p.dirname(workspace.directory), p.normalize(h.parent));
      expect(
        workspace.branch,
        matches(RegExp(r'^teampilot/agent-[a-z0-9-]+$')),
      );
      final name = p.basename(workspace.directory);
      expect(name, matches(RegExp(r'^agent-[a-z0-9-]+$')));
      expect(workspace.branch, 'teampilot/$name');
      expect(workspace.base, _head);
      expect(workspace.targetBranch, 'main');
      expect(workspace.directory, contains('my trees'));

      final addCalls = h.git.calls.where(
        (c) => c.$2.first == 'worktree' && c.$2[1] == 'add',
      );
      expect(addCalls, hasLength(1));
      final addArgs = addCalls.single.$2;
      expect(addArgs, [
        'worktree',
        'add',
        '--no-track',
        '-b',
        workspace.branch,
        workspace.directory,
        _head,
      ]);
      await h.noDestructiveCommands();
    },
  );

  test('two creations allocate distinct branches and directories', () async {
    final h = _Harness();
    final first = await h.creator.create(h.cwd, h.parent);
    final second = await h.creator.create(h.cwd, h.parent);
    expect(first.branch, isNot(second.branch));
    expect(first.directory, isNot(second.directory));
    expect(first.branch, isNot(matches('main')));
    expect(h.git.created, hasLength(2));
  });

  test('retries when the generated branch already exists', () async {
    final h = _Harness();
    h.git.showRefExistsTimes = 1;
    final workspace = await h.creator.create(h.cwd, h.parent);

    final showRefs = h.git.calls
        .where((c) => c.$2.first == 'show-ref')
        .toList();
    expect(showRefs, hasLength(2));
    expect(showRefs[0].$2.last, isNot(showRefs[1].$2.last));
    expect(showRefs[1].$2.last, 'refs/heads/${workspace.branch}');
    final addCalls = h.git.calls.where(
      (c) => c.$2.first == 'worktree' && c.$2[1] == 'add',
    );
    expect(addCalls, hasLength(1));
  });

  test(
    'retries a new unique name when worktree add reports path collision',
    () async {
      final h = _Harness();
      h.git.failAddAlreadyExistsTimes = 1;
      final workspace = await h.creator.create(h.cwd, h.parent);

      final addCalls = h.git.calls
          .where((c) => c.$2.first == 'worktree' && c.$2[1] == 'add')
          .toList();
      expect(addCalls, hasLength(2));
      final firstDir = addCalls[0].$2[5];
      expect(workspace.directory, isNot(firstDir));
      expect(workspace.directory, addCalls[1].$2[5]);
      await h.noDestructiveCommands();
    },
  );

  test('rejects detached HEAD without creating anything', () async {
    final h = _Harness(branch: null);
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(
        isA<GitException>().having(
          (e) => e.message,
          'message',
          contains('detached HEAD'),
        ),
      ),
    );
    expect(
      h.git.calls.where((c) => c.$2.first == 'worktree' && c.$2[1] == 'add'),
      isEmpty,
    );
    await h.noDestructiveCommands();
  });

  test('rejects non-git directories', () async {
    final h = _Harness();
    h.git.notGit = true;
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(
        isA<GitException>().having(
          (e) => e.message,
          'message',
          contains('not a git repository'),
        ),
      ),
    );
    expect(
      h.git.calls.where((c) => c.$2.first == 'worktree' && c.$2[1] == 'add'),
      isEmpty,
    );
  });

  test('rejects a repository with no committed HEAD', () async {
    final h = _Harness();
    h.git.noCommit = true;
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(isA<GitException>()),
    );
    expect(
      h.git.calls.where((c) => c.$2.first == 'worktree' && c.$2[1] == 'add'),
      isEmpty,
    );
  });

  test('rejects when git is unavailable', () async {
    final h = _Harness();
    h.git.available = false;
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(isA<GitException>()),
    );
    expect(h.git.calls, isEmpty);
  });

  test('wraps runner exceptions as failures', () async {
    final h = _Harness();
    h.git.throwOnRun = true;
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(isA<GitException>()),
    );
  });

  test(
    'surfaces git worktree add failures without returning success',
    () async {
      final h = _Harness();
      h.git.addExitCode = 128;
      h.git.addError = 'fatal: could not create work tree dir';
      await expectLater(
        h.creator.create(h.cwd, h.parent),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('could not create work tree dir'),
          ),
        ),
      );
      expect(h.git.created, isEmpty);
      await h.noDestructiveCommands();
    },
  );

  test('rejects worktree list failures during pre-check', () async {
    final h = _Harness();
    h.git.listExitCode = 128;
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(isA<GitException>()),
    );
    expect(
      h.git.calls.where((c) => c.$2.first == 'worktree' && c.$2[1] == 'add'),
      isEmpty,
    );
  });

  test('fails verification when created worktree root is wrong', () async {
    final h = _Harness();
    h.git.postTopLevelOverride = p.absolute('somewhere else');
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(
        isA<GitException>().having(
          (e) => e.message,
          'message',
          contains('not rooted at the requested directory'),
        ),
      ),
    );
    await h.noDestructiveCommands();
  });

  test('fails verification when created worktree HEAD differs', () async {
    final h = _Harness();
    h.git.postHeadOverride = _otherHead;
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(
        isA<GitException>().having(
          (e) => e.message,
          'message',
          contains('not at the source HEAD'),
        ),
      ),
    );
  });

  test(
    'fails verification when created worktree is on another branch',
    () async {
      final h = _Harness();
      h.git.postBranchOverride = 'main';
      await expectLater(
        h.creator.create(h.cwd, h.parent),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('not on the generated branch'),
          ),
        ),
      );
    },
  );

  test('fails verification when created worktree is detached', () async {
    final h = _Harness();
    h.git.postDetached = true;
    await expectLater(
      h.creator.create(h.cwd, h.parent),
      throwsA(isA<GitException>()),
    );
  });

  test(
    'fails verification when created worktree belongs to another repo',
    () async {
      final h = _Harness();
      h.git.commonDirOverrideForTarget = p.join(
        p.absolute('another repo'),
        '.git',
      );
      await expectLater(
        h.creator.create(h.cwd, h.parent),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('does not belong to the source repository'),
          ),
        ),
      );
      await h.noDestructiveCommands();
    },
  );

  test(
    'fails verification when worktree list omits the new worktree',
    () async {
      final h = _Harness();
      h.git.omitFromList = true;
      await expectLater(
        h.creator.create(h.cwd, h.parent),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('missing from the repository worktree list'),
          ),
        ),
      );
      await h.noDestructiveCommands();
    },
  );

  test('rejects relative or empty inputs before invoking git', () async {
    final h = _Harness();
    await expectLater(
      h.creator.create(h.cwd, 'relative/worktrees'),
      throwsA(
        isA<GitException>().having(
          (e) => e.message,
          'message',
          contains('must be absolute'),
        ),
      ),
    );
    await expectLater(
      h.creator.create('', h.parent),
      throwsA(isA<GitException>()),
    );
    await expectLater(
      h.creator.create(h.cwd, '  '),
      throwsA(isA<GitException>()),
    );
    await expectLater(
      h.creator.create(h.cwd, 'C:relative'),
      throwsA(isA<GitException>()),
    );
    expect(h.git.calls, isEmpty);
  });
}
