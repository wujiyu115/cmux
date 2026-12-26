import '../../models/runtime_target.dart';
import '../git/git_command_runner.dart';

/// Outcome of one built-in Git HEAD guard evaluation.
enum AgentGitGuardVerdict {
  /// No baseline yet: the current HEAD was recorded and this tick skips.
  baseline,

  /// HEAD is still the recorded commit.
  unchanged,

  /// HEAD moved since the recorded commit.
  changed,

  /// The repository could not be read (never dispatches).
  failed,
}

class AgentGitGuardResult {
  const AgentGitGuardResult(this.verdict, {this.head, this.error});

  final AgentGitGuardVerdict verdict;
  final String? head;
  final String? error;
}

/// Built-in scheduled run gate based on the local repository HEAD commit.
///
/// Only `git rev-parse --verify HEAD` runs through [GitCommandRunner] with a
/// fixed argument list — no shell, no user supplied script. Remote targets
/// (WSL/SSH) are rejected so the app never inspects a foreign working tree.
class AgentScheduleGit {
  AgentScheduleGit({GitCommandRunner? runner})
    : _runner = runner ?? LocalGitCommandRunner();

  /// Shared instance used by scheduled jobs. Tests may replace it and restore
  /// the previous value in `tearDown`.
  static AgentScheduleGit instance = AgentScheduleGit();

  final GitCommandRunner _runner;

  /// Local repositories only; a remote directory is never inspected locally.
  bool supports(RuntimeTarget target) => target.kind == RuntimeKind.local;

  Future<AgentGitGuardResult> check({
    required String directory,
    required String? baseline,
  }) async {
    if (directory.trim().isEmpty) {
      return const AgentGitGuardResult(
        AgentGitGuardVerdict.failed,
        error: 'missing working directory',
      );
    }
    final GitCommandResult result;
    try {
      result = await _runner
          .runInDirectory(directory, const ['rev-parse', '--verify', 'HEAD'])
          .timeout(const Duration(seconds: 15));
    } on Object catch (error) {
      return AgentGitGuardResult(AgentGitGuardVerdict.failed, error: '$error');
    }
    final head = result.stdout.trim().split('\n').first.trim();
    if (result.exitCode != 0 ||
        !RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$').hasMatch(head)) {
      final message = result.stderr.trim();
      return AgentGitGuardResult(
        AgentGitGuardVerdict.failed,
        error: message.isEmpty
            ? 'git rev-parse exited ${result.exitCode}'
            : message,
      );
    }
    if (baseline == null || baseline.isEmpty) {
      return AgentGitGuardResult(AgentGitGuardVerdict.baseline, head: head);
    }
    return AgentGitGuardResult(
      head == baseline
          ? AgentGitGuardVerdict.unchanged
          : AgentGitGuardVerdict.changed,
      head: head,
    );
  }
}
