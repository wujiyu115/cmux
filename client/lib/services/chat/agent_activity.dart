/// Cross-pane agent activity facts shared by the desktop inbox and the paired
/// phone. No Flutter imports and no transcript types: only a kind, an id and a
/// timestamp travel — never message bodies, tool output or prompt text.
library;

/// Longest a finished entry stays in the inbox.
const agentActivityTtl = Duration(minutes: 20);

enum AgentActivityKind {
  running,
  waiting,
  completed,
  failed,
  cancelled,
  unconfirmed,
  interrupted;

  static AgentActivityKind? parse(Object? raw) {
    if (raw is! String) return null;
    for (final kind in values) {
      if (kind.name == raw) return kind;
    }
    return null;
  }

  /// Maps `ChatControls.turnOutcome` onto a kind, ignoring unknown strings so a
  /// newer host cannot inject a state this build does not render.
  static AgentActivityKind? fromOutcome(String? outcome) =>
      outcome == null || outcome == 'running' ? null : parse(outcome);

  /// Running and waiting entries are live and never expire; every other kind
  /// is a completed edge kept only for [agentActivityTtl].
  bool get isFinished => this != running && this != waiting;
}

class AgentActivityEntry {
  const AgentActivityEntry({
    required this.kind,
    required this.id,
    required this.atMs,
    this.key,
  });

  final AgentActivityKind kind;

  /// Workspace pane id on the host, pairing catalog id once it crossed the wire.
  final String id;

  /// Epoch millis (UTC) of the edge that created the entry.
  final int atMs;

  /// Host-local identity of the edge that produced this entry. Only used to
  /// merge repeated terminal snapshots without reviving or resetting an entry;
  /// never sent over the wire (it can carry no more than seat/edge ids).
  final String? key;

  AgentActivityEntry withId(String other) =>
      AgentActivityEntry(kind: kind, id: other, atMs: atMs, key: key);

  Map<String, Object?> toWire() => {
    'catalogId': id,
    'kind': kind.name,
    'atMs': atMs,
  };

  /// Null when the payload is unusable, so an older phone ignores unknown kinds.
  static AgentActivityEntry? tryFromWire(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['catalogId'] ?? raw['paneId'];
    final kind = AgentActivityKind.parse(raw['kind']);
    if (id is! String || id.isEmpty || kind == null) return null;
    final at = raw['atMs'];
    return AgentActivityEntry(
      kind: kind,
      id: id,
      atMs: at is num ? at.toInt() : 0,
    );
  }

  static List<AgentActivityEntry> listFromWire(Object? raw) => [
    if (raw is List)
      for (final item in raw)
        if (tryFromWire(item) case final entry?) entry,
  ];
}
