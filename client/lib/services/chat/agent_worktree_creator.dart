import 'dart:async';
import 'dart:io' show pid;
import 'dart:math';

import 'package:path/path.dart' as p;

import '../../models/git_worktree.dart';
import '../git/git_command_runner.dart';
import '../git/git_service.dart' show GitException;
import '../git/git_worktree_service.dart';
import 'agent_workspace.dart';

/// Creates one isolated local Git worktree for an agent graph task.
///
/// The worktree is branched from the source repository's current committed
/// `HEAD` on a freshly generated branch. Callers cannot pass a branch, base
/// ref, or upstream: only generated names are used, so parallel tasks never
/// collide and task text never leaks into branch or directory names.
///
/// Failures always throw [GitException]. Nothing is deleted, force-overwritten,
/// or cleaned up automatically, whether creation succeeds or fails.
class AgentWorktreeCreator {
  AgentWorktreeCreator({GitCommandRunner? runner})
    : _runner = runner ?? LocalGitCommandRunner();

  final GitCommandRunner _runner;
  final Random _random = Random.secure();

  static const int _maxAttempts = 6;
  static const Duration _timeout = Duration(seconds: 60);

  /// Generated branch prefix; never derived from task text.
  static const String branchPrefix = 'teampilot/agent-';

  /// Generated directory prefix under the supplied parent directory.
  static const String directoryPrefix = 'agent-';

  static final RegExp _tokenPattern = RegExp(r'^[a-z0-9-]+$');
  static final RegExp _shaPattern = RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$');

  /// Creates a new worktree under the absolute [parent] directory from the
  /// repository containing [cwd] (which may be a subdirectory).
  Future<AgentWorkspace> create(String cwd, String parent) async {
    final sourceInput = cwd.trim();
    if (sourceInput.isEmpty) {
      throw GitException('source directory is empty');
    }
    final parentInput = parent.trim();
    if (parentInput.isEmpty) {
      throw GitException('worktree parent directory is empty');
    }
    if (!_isAbsolutePath(parentInput)) {
      throw GitException('worktree parent directory must be absolute');
    }
    if (!await _gitAvailable()) {
      throw GitException('git executable not found on PATH');
    }

    final sourceRoot = await _resolveSourceRoot(sourceInput);
    final base = await _resolveCommittedHead(sourceRoot);
    final targetBranch = await _resolveSourceBranch(sourceRoot);
    final commonDir = await _resolveCommonDir(sourceRoot);
    final parentDir = p.normalize(parentInput);

    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      final token = _generateToken();
      if (!_tokenPattern.hasMatch(token)) {
        throw GitException('generated worktree token is not safe');
      }
      final branch = '$branchPrefix$token';
      final directory = p.join(parentDir, '$directoryPrefix$token');
      if (!_isAbsolutePath(directory)) {
        throw GitException('generated worktree directory is not absolute');
      }

      final branchTaken = await _branchExists(sourceRoot, branch);
      if (branchTaken) continue;
      if (await _worktreeRegistered(sourceRoot, directory)) continue;

      final add = await _run(sourceRoot, [
        'worktree',
        'add',
        '--no-track',
        '-b',
        branch,
        directory,
        base,
      ]);
      if (add.exitCode != 0) {
        // A parallel attempt may have claimed the generated path or branch
        // between the pre-checks and `worktree add`; retry a fresh name.
        if (_looksAlreadyExists(add)) continue;
        throw GitException(_failure('git worktree add', add));
      }

      await _verifyCreated(
        sourceRoot: sourceRoot,
        directory: directory,
        branch: branch,
        base: base,
        commonDir: commonDir,
      );
      return AgentWorkspace(
        source: sourceRoot,
        directory: directory,
        branch: branch,
        base: base,
        targetBranch: targetBranch,
      );
    }
    throw GitException('could not allocate a unique worktree name');
  }

  Future<bool> _gitAvailable() async {
    try {
      return await _runner.isAvailable.timeout(const Duration(seconds: 15));
    } on Object catch (error) {
      throw GitException('git availability check failed: $error');
    }
  }

  Future<String> _resolveSourceRoot(String cwd) async {
    final result = await _run(cwd, const ['rev-parse', '--show-toplevel']);
    if (result.exitCode != 0) {
      throw GitException(_failure('not a git repository', result));
    }
    final raw = _firstLine(result.stdout);
    if (raw.isEmpty || !_isAbsolutePath(raw)) {
      throw GitException('git returned an invalid repository path');
    }
    return p.normalize(raw);
  }

  Future<String> _resolveCommittedHead(String sourceRoot) async {
    final result = await _run(sourceRoot, const [
      'rev-parse',
      '--verify',
      'HEAD^{commit}',
    ]);
    final sha = _firstLine(result.stdout);
    if (result.exitCode != 0 || !_shaPattern.hasMatch(sha)) {
      throw GitException(
        _failure('source repository has no committed HEAD', result),
      );
    }
    return sha;
  }

  Future<String> _resolveSourceBranch(String sourceRoot) async {
    final result = await _run(sourceRoot, const [
      'symbolic-ref',
      '--quiet',
      '--short',
      'HEAD',
    ]);
    final name = _firstLine(result.stdout);
    if (result.exitCode != 0 || name.isEmpty || name.startsWith('-')) {
      throw GitException(
        _failure(
          'source repository is not on a branch (detached HEAD)',
          result,
        ),
      );
    }
    return name;
  }

  Future<String> _resolveCommonDir(String dir) async {
    final result = await _run(dir, const ['rev-parse', '--git-common-dir']);
    final raw = _firstLine(result.stdout);
    if (result.exitCode != 0 || raw.isEmpty) {
      throw GitException(_failure('git rev-parse --git-common-dir', result));
    }
    final resolved = _isAbsolutePath(raw) ? raw : p.join(dir, raw);
    return _pathKey(resolved);
  }

  Future<bool> _branchExists(String sourceRoot, String branch) async {
    final result = await _run(sourceRoot, [
      'show-ref',
      '--verify',
      '--quiet',
      'refs/heads/$branch',
    ]);
    if (result.exitCode == 0) return true;
    if (result.exitCode == 1) return false;
    throw GitException(_failure('git show-ref', result));
  }

  Future<bool> _worktreeRegistered(String sourceRoot, String directory) async {
    final worktrees = await _listWorktrees(sourceRoot);
    final key = _pathKey(directory);
    return worktrees.any((worktree) => _pathKey(worktree.path) == key);
  }

  Future<List<GitWorktree>> _listWorktrees(String sourceRoot) async {
    final result = await _run(sourceRoot, const [
      'worktree',
      'list',
      '--porcelain',
    ]);
    if (result.exitCode != 0) {
      throw GitException(_failure('git worktree list', result));
    }
    return GitWorktreeService.parseWorktreeList(
      result.stdout,
      nulDelimited: false,
    );
  }

  Future<void> _verifyCreated({
    required String sourceRoot,
    required String directory,
    required String branch,
    required String base,
    required String commonDir,
  }) async {
    final top = await _run(directory, const ['rev-parse', '--show-toplevel']);
    final topRaw = _firstLine(top.stdout);
    if (top.exitCode != 0 ||
        topRaw.isEmpty ||
        _pathKey(topRaw) != _pathKey(directory)) {
      throw GitException(
        'created worktree is not rooted at the requested directory: $directory',
      );
    }

    final head = await _run(directory, const [
      'rev-parse',
      '--verify',
      'HEAD^{commit}',
    ]);
    if (head.exitCode != 0 || _firstLine(head.stdout) != base) {
      throw GitException('created worktree is not at the source HEAD');
    }

    final branchResult = await _run(directory, const [
      'symbolic-ref',
      '--quiet',
      '--short',
      'HEAD',
    ]);
    if (branchResult.exitCode != 0 ||
        _firstLine(branchResult.stdout) != branch) {
      throw GitException('created worktree is not on the generated branch');
    }

    final targetCommon = await _resolveCommonDir(directory);
    if (targetCommon != commonDir) {
      throw GitException(
        'created worktree does not belong to the source repository',
      );
    }

    final worktrees = await _listWorktrees(sourceRoot);
    final sourceKey = _pathKey(sourceRoot);
    final targetKey = _pathKey(directory);
    final hasSource = worktrees.any(
      (worktree) => _pathKey(worktree.path) == sourceKey,
    );
    if (!hasSource) {
      throw GitException('source worktree is missing from the worktree list');
    }
    final created = worktrees.where(
      (worktree) => _pathKey(worktree.path) == targetKey,
    );
    if (created.isEmpty) {
      throw GitException(
        'created worktree is missing from the repository worktree list',
      );
    }
    final entry = created.first;
    if (entry.branch != 'refs/heads/$branch') {
      throw GitException('created worktree branch does not match the request');
    }
    if (entry.head != base) {
      throw GitException('created worktree HEAD does not match the source');
    }
  }

  Future<GitCommandResult> _run(String dir, List<String> args) async {
    try {
      return await _runner.runInDirectory(dir, args).timeout(_timeout);
    } on GitException {
      rethrow;
    } on Object catch (error) {
      throw GitException('git ${args.join(' ')} failed: $error');
    }
  }

  String _generateToken() {
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final random = _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
    return '$stamp-$pid-$random';
  }

  bool _looksAlreadyExists(GitCommandResult result) {
    final text = '${result.stderr}\n${result.stdout}'.toLowerCase();
    return text.contains('already exists') ||
        text.contains('already registered') ||
        text.contains('already checked out');
  }

  String _failure(String prefix, GitCommandResult result) {
    final stderr = result.stderr.trim();
    final stdout = result.stdout.trim();
    final detail = stderr.isNotEmpty ? stderr : stdout;
    if (detail.isEmpty) return '$prefix (exit ${result.exitCode})';
    return '$prefix (exit ${result.exitCode}): $detail';
  }

  String _firstLine(String text) {
    final lines = text.split(RegExp(r'\r?\n'));
    return lines.isEmpty ? '' : lines.first.trim();
  }

  bool _isAbsolutePath(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return false;
    if (value.startsWith('/') || value.startsWith(r'\\')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(value);
  }

  String _pathKey(String raw) {
    var value = raw.trim().replaceAll('\\', '/');
    while (value.length > 1 && value.endsWith('/')) {
      if (RegExp(r'^[A-Za-z]:/$').hasMatch(value)) break;
      value = value.substring(0, value.length - 1);
    }
    if (RegExp(r'^[A-Za-z]:').hasMatch(value)) {
      value = value[0].toLowerCase() + value.substring(1);
    }
    return value;
  }
}
