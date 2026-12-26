import 'package:path/path.dart' as p;
import 'package:synchronized/synchronized.dart';

import '../git/git_command_runner.dart';
import 'agent_workspace.dart';

/// One per application. All filesystem and process decisions stay on the host.
abstract interface class AgentWorkspaceOps {
  bool canCreate(String group, String pane);
  bool matches(String group, String pane, AgentWorkspace tree);
  bool idle(String group, AgentWorkspace tree);
  Future<AgentWorkspace> create(String group, String pane);
  Future<String?> open(String group, String pane, AgentWorkspace tree);
  Future<AgentWorkspaceReport> inspect(AgentWorkspace tree);
  Future<void> merge(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    bool Function() current,
  );
}

/// Serializes local fast-forwards, including those on different task boards.
/// Recheck both worktrees inside the lock, then ask Git for the reviewed
/// commit by object ID. No branch creation, automatic commits or pushes.
class AgentFastForward {
  AgentFastForward(this._inspect, {GitCommandRunner? runner})
    : _runner = runner ?? LocalGitCommandRunner();
  final Future<AgentWorkspaceReport> Function(AgentWorkspace tree) _inspect;
  final GitCommandRunner _runner;
  static final _lock = Lock();
  static final _oid = RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$');

  static bool eligible(AgentWorkspaceReport report) =>
      report.merge == AgentMergeState.fastForward &&
      !report.sourceDirty &&
      report.pending.isEmpty &&
      report.conflicts.isEmpty &&
      report.head != report.sourceHead &&
      _oid.hasMatch(report.head) &&
      _oid.hasMatch(report.sourceHead);

  Future<void> run(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    bool Function() current,
  ) => _lock.synchronized(() async {
    if (!current() ||
        !eligible(expected) ||
        !p.isAbsolute(tree.source) ||
        !p.isAbsolute(tree.directory) ||
        p.equals(tree.directory, tree.source)) {
      throw StateError('Invalid fast-forward');
    }
    final fresh = await _inspect(tree);
    if (!eligible(fresh) ||
        expected.sourceHead != fresh.sourceHead ||
        expected.head != fresh.head ||
        !current()) {
      throw StateError('Review is stale');
    }
    // Check branch, object ID and cleanliness together immediately before the
    // mutation. The inspection above can take seconds on a large checkout.
    final clean = await Future.wait([
      _stillClean(tree.directory, tree.branch, fresh.head),
      _stillClean(tree.source, tree.targetBranch, fresh.sourceHead),
    ]);
    if (clean.contains(false) || !current()) {
      throw StateError('Checkout changed');
    }
    final result = await _runner.runInDirectory(tree.source, [
      'merge',
      '--ff-only',
      '--no-autostash',
      '--no-overwrite-ignore',
      '--no-edit',
      fresh.head,
    ]);
    if (result.exitCode != 0) throw StateError('Fast-forward refused');
    final verify = await _runner.runInDirectory(tree.source, const [
      'rev-parse',
      '--verify',
      'HEAD',
    ]);
    if (verify.exitCode != 0 || verify.stdout.trim() != fresh.head) {
      throw StateError('Unexpected merge result');
    }
  });

  Future<bool> _stillClean(String cwd, String branch, String oid) async {
    final status = await _runner
        .runInDirectory(cwd, const [
          'status',
          '--porcelain=v2',
          '--branch',
          '--no-ahead-behind',
          '--untracked-files=all',
          '--ignore-submodules=none',
          '-z',
        ])
        .timeout(const Duration(seconds: 45));
    // Only a few porcelain headers can be present on a clean checkout.
    if (status.exitCode != 0 || status.stdout.length > 16384) return false;
    var head = false, ref = false;
    for (final record in status.stdout.split('\x00')) {
      if (record.isEmpty) continue;
      if (record == '# branch.oid $oid') {
        head = true;
        continue;
      }
      if (record == '# branch.head $branch') {
        ref = true;
        continue;
      }
      if (!record.startsWith('# branch.')) return false;
    }
    return head && ref;
  }
}
