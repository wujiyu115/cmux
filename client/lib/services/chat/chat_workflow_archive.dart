import 'chat_transcript_row.dart';

/// Bound the extra data carried by a full phone snapshot. This is an in-memory
/// tail of the current session, independent of the provider's on-disk history.
const maxArchivedWorkflows = 8;

/// Freeze the previous turn before its live controls are replaced. Attach to
/// the last row, keeping row IDs, indexes and search results unchanged. The
/// caller owns [rows] and must exclude any new prompt already appended.
void archiveChatWorkflow(
  List<ChatTranscriptRow> rows,
  ChatWorkflowState? workflow,
) {
  if (rows.isEmpty || workflow == null || workflow.isEmpty) return;
  final agents = workflow.agents.where((a) => !a.phase.working).toList();
  if (agents.isEmpty) return;
  final frozen = ChatWorkflowState(agents: List.unmodifiable(agents));
  if (rows.last.workflowAfter == frozen) return;
  rows.last = rows.last.copyWith(workflowAfter: frozen);
  var count = 0;
  for (var i = rows.length - 1; i >= 0; i--) {
    if (rows[i].workflowAfter != null && ++count > maxArchivedWorkflows) {
      rows[i] = rows[i].copyWith(clearWorkflowAfter: true);
    }
  }
}
