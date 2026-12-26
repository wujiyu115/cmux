import '../services/chat/agent_activity.dart';

enum SessionSignal {
  pending,
  waiting,
  running,
  completed,
  failed,
  cancelled,
  unconfirmed,
  interrupted;

  static SessionSignal fromActivity(AgentActivityKind kind) => switch (kind) {
    AgentActivityKind.running => running,
    AgentActivityKind.waiting => waiting,
    AgentActivityKind.completed => completed,
    AgentActivityKind.failed => failed,
    AgentActivityKind.cancelled => cancelled,
    AgentActivityKind.unconfirmed => unconfirmed,
    AgentActivityKind.interrupted => interrupted,
  };
}

typedef InboxPane = ({
  String id,
  String workspaceId,
  String workspace,
  String title,
  bool chat,
});

/// One live destination, keyed by pane on desktop or catalog ID on a mirror.
/// Titles are resolved locally from the current workspace tree.
class SessionInboxItem {
  const SessionInboxItem({
    required this.id,
    required this.workspaceId,
    required this.workspace,
    required this.title,
    required this.chat,
    required this.signal,
    required this.atMs,
  });
  final String id;
  final String workspaceId;
  final String workspace;
  final String title;
  final bool chat;
  final SessionSignal signal;
  final int atMs;

  bool get needsInput =>
      signal == SessionSignal.pending || signal == SessionSignal.waiting;
  bool get running => signal == SessionSignal.running;
  String get eventKey => '$workspaceId\u0000$id\u0000${signal.name}:$atMs';

  /// An approval has priority over the turn that produced it. Do not reuse
  /// the turn timestamp as an approval time, as it may predate the dialog.
  static List<SessionInboxItem> collect({
    required Iterable<InboxPane> panes,
    required Set<String> pending,
    required Iterable<AgentActivityEntry> activities,
  }) {
    final byId = <String, AgentActivityEntry>{};
    for (final entry in activities) {
      if ((byId[entry.id]?.atMs ?? -1) < entry.atMs) byId[entry.id] = entry;
    }
    final items = <SessionInboxItem>[];
    for (final p in panes) {
      final entry = byId[p.id];
      final approval = pending.contains(p.id);
      if (!approval && entry == null) continue;
      items.add(
        SessionInboxItem(
          id: p.id,
          workspaceId: p.workspaceId,
          workspace: p.workspace,
          title: p.title,
          chat: p.chat,
          signal: approval
              ? SessionSignal.pending
              : SessionSignal.fromActivity(entry!.kind),
          atMs: approval ? 0 : entry!.atMs,
        ),
      );
    }
    items.sort((a, b) {
      if (a.needsInput != b.needsInput) return a.needsInput ? -1 : 1;
      final order = b.atMs.compareTo(a.atMs);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    return items;
  }
}
