/// Immutable identity of a local Git worktree allocated for one graph task.
class AgentWorkspace {
  const AgentWorkspace({
    required this.source,
    required this.directory,
    required this.branch,
    required this.base,
    required this.targetBranch,
  });

  final String source;
  final String directory;
  final String branch;
  final String base;
  final String targetBranch;
}

enum AgentMergeState { unchanged, fastForward, clean, conflict, unavailable }

class AgentWorkspaceReport {
  const AgentWorkspaceReport({
    required this.sourceHead,
    required this.head,
    required this.committed,
    required this.pending,
    required this.truncated,
    required this.sourceDirty,
    required this.merge,
    this.conflicts = const [],
  });

  final String sourceHead;
  final String head;
  final List<String> committed;
  final List<String> pending;
  final bool truncated;
  final bool sourceDirty;
  final AgentMergeState merge;
  final List<String> conflicts;
}
