import 'package:path/path.dart' as p;

import '../../models/runtime_target.dart';
import '../../models/workspace.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../session/launch_command_builder.dart';

/// Directory on the pane's runtime target, with all workspaces that own it.
typedef ChatHistoryFolder = ({String directory, List<String> workspaces});
typedef ChatHistoryChoice = ({
  ChatHistoryFolder folder,
  AgentCliSessionRecord record,
});

/// Keep a search on the active runtime and profile. A local search must not
/// connect to a saved SSH host or start a WSL distribution in the background.
List<ChatHistoryFolder> chatHistoryFolders({
  required RuntimeTarget target,
  required String directory,
  required String workspaceId,
  required List<Workspace> workspaces,
  Iterable<({String workspaceId, String directory})> openPanes = const [],
}) {
  final names = {for (final w in workspaces) w.workspaceId: w.effectiveDisplay};
  final paths = <String, String>{};
  final owners = <String, Set<String>>{};
  void add(String id, String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final dir = target.kind == RuntimeKind.wsl
        ? LaunchCommandBuilder.windowsPathToWsl(trimmed) ?? trimmed
        : trimmed;
    final windows =
        target.kind == RuntimeKind.local &&
        p.windows.isAbsolute(dir) &&
        !dir.startsWith('/');
    final key = windows
        ? p.windows.normalize(dir).toLowerCase()
        : p.posix.normalize(dir);
    paths.putIfAbsent(key, () => dir);
    final labels = owners.putIfAbsent(key, () => <String>{});
    final label = names[id]?.trim();
    if (label != null && label.isNotEmpty) labels.add(label);
  }

  add(workspaceId, directory);
  for (final workspace in workspaces) {
    for (final folder in workspace.folders) {
      if (folder.targetId == target.id) add(workspace.workspaceId, folder.path);
    }
  }
  for (final pane in openPanes) {
    if (names.containsKey(pane.workspaceId)) {
      add(pane.workspaceId, pane.directory);
    }
  }
  return [
    for (final entry in paths.entries)
      (directory: entry.value, workspaces: owners[entry.key]!.toList()),
  ];
}

/// A single session can be returned by several overlapping project directories.
/// Prefer the first listing (the current pane's directory is always first).
List<ChatHistoryChoice> visibleChatHistory(
  Iterable<ChatHistoryChoice> entries,
  String query,
  Map<AgentCliSessionRecord, String> snippets,
) {
  final needle = query.trim().toLowerCase();
  final seen = <(AgentCliFamily, String, String)>{};
  final results = <ChatHistoryChoice>[];
  for (final entry in entries) {
    final record = entry.record;
    final path = record.filePath;
    if (!record.canResume || path == null || path.trim().isEmpty) continue;
    if (!record.matches(needle) &&
        !snippets.containsKey(record) &&
        !entry.folder.directory.toLowerCase().contains(needle) &&
        !entry.folder.workspaces.any(
          (name) => name.toLowerCase().contains(needle),
        )) {
      continue;
    }
    if (seen.add((record.family, record.sessionId, path))) results.add(entry);
  }
  results.sort((a, b) {
    int time(AgentCliSessionRecord record) =>
        (record.updatedAt ?? record.createdAt)?.millisecondsSinceEpoch ?? 0;
    final byTime = time(b.record).compareTo(time(a.record));
    return byTime != 0
        ? byTime
        : a.record.sessionId.compareTo(b.record.sessionId);
  });
  return results;
}
