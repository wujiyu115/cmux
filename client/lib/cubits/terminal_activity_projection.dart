import 'dart:async';

import '../services/agent_status/agent_attention_state.dart';
import '../services/agent_status/agent_turn_outcome.dart';
import '../services/chat/agent_activity.dart';
import '../services/terminal/workspace_shell_connector.dart';
import '../services/terminal/workspace_terminal_registry.dart';
import 'agent_attention_cubit.dart';

final Expando<_TerminalActivityProjection> _bindings =
    Expando<_TerminalActivityProjection>('terminalActivityProjection');

/// Projects fresh terminal-hook attention (`ws:<paneId>` seats) onto the live
/// workspace panes into [WorkspaceTerminalRegistry.chatTranscripts]'s activity
/// inbox, so the desktop inbox and the paired phone see the same body-free
/// snapshot for terminal agents as they do for native chat panes.
///
/// Call once after both objects exist (app lifetime). Repeated calls with the
/// same pair are a no-op; binding a different registry replaces the old one.
void bindTerminalActivity(
  AgentAttentionCubit attention,
  WorkspaceTerminalRegistry terminals,
) {
  final existing = _bindings[attention];
  if (existing != null) {
    if (identical(existing.terminals, terminals)) return;
    existing.dispose();
  }
  final projection = _TerminalActivityProjection(attention, terminals);
  _bindings[attention] = projection;
  projection.start();
}

class _TerminalActivityProjection {
  _TerminalActivityProjection(this._attention, this.terminals);

  final AgentAttentionCubit _attention;
  final WorkspaceTerminalRegistry terminals;

  /// Last seat entries seen, kept by identity so a new event for the same seat
  /// (even with the same kind) gets a fresh edge key.
  final Map<String, AgentSeatAttentionEntry> _lastSeats = {};
  final Map<String, int> _seatRevisions = {};
  int _nextRevision = 0;

  StreamSubscription<AgentAttentionState>? _subscription;
  bool _started = false;
  bool _disposed = false;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _subscription = _attention.stream.listen(
      (_) => _sync(),
      onDone: _onAttentionClosed,
    );
    terminals.changes.addListener(_onTerminalsChanged);
    _sync();
  }

  void _onAttentionClosed() {
    _subscription = null;
    _detach();
  }

  void _onTerminalsChanged() => _sync();

  void _detach() {
    if (_disposed) return;
    _disposed = true;
    terminals.changes.removeListener(_onTerminalsChanged);
    final sub = _subscription;
    _subscription = null;
    sub?.cancel();
    final existing = _bindings[_attention];
    if (identical(existing, this)) _bindings[_attention] = null;
  }

  void dispose() => _detach();

  void _sync() {
    if (_disposed) return;
    final state = _attention.state;
    _trackSeats(state);
    terminals.chatTranscripts.activity.mergeTerminal(_snapshot(state).values);
  }

  void _trackSeats(AgentAttentionState state) {
    for (final entry in state.seats.entries) {
      if (identical(_lastSeats[entry.key], entry.value)) continue;
      _lastSeats[entry.key] = entry.value;
      _seatRevisions[entry.key] = ++_nextRevision;
    }
    final removed = [
      for (final key in _lastSeats.keys)
        if (!state.seats.containsKey(key)) key,
    ];
    for (final key in removed) {
      _lastSeats.remove(key);
      _seatRevisions.remove(key);
    }
  }

  Map<String, AgentActivityEntry> _snapshot(AgentAttentionState state) {
    final livePaneIds = <String>{
      for (final group in terminals.groups)
        for (final entry in group.entries) entry.id,
    };
    if (livePaneIds.isEmpty) return const {};
    final chosen = <String, _Candidate>{};
    for (final mapEntry in state.seats.entries) {
      final seatKey = mapEntry.key;
      final separator = seatKey.indexOf('\u0000');
      if (separator <= 0 || separator == seatKey.length - 1) continue;
      final sessionId = seatKey.substring(0, separator);
      final memberId = seatKey.substring(separator + 1);
      final paneId = WorkspaceShellConnector.paneIdOfSeat(sessionId);
      if (paneId == null || !livePaneIds.contains(paneId)) continue;
      // Let the attention state's own clock decide staleness (same rule as
      // navigation/sidebar consumers), instead of a second wall clock here.
      if (state.attentionFor(sessionId: sessionId, memberId: memberId) ==
          null) {
        continue;
      }
      final seat = mapEntry.value;
      final kind = _kindFor(seat);
      final atMs = seat.updatedAt.millisecondsSinceEpoch;
      final outcome = seat.lastEvent?.outcome?.name ?? '';
      final revision = _seatRevisions[seatKey] ?? 0;
      final candidate = _Candidate(
        kind: kind,
        priority: _priorityFor(kind),
        atMs: atMs,
        key: '$seatKey#$revision#${kind.name}#$atMs#$outcome',
        memberId: memberId,
      );
      final previous = chosen[paneId];
      if (previous == null || candidate.preferredOver(previous)) {
        chosen[paneId] = candidate;
      }
    }
    return {
      for (final entry in chosen.entries)
        entry.key: AgentActivityEntry(
          kind: entry.value.kind,
          id: entry.key,
          atMs: entry.value.atMs,
          key: entry.value.key,
        ),
    };
  }

  static AgentActivityKind _kindFor(AgentSeatAttentionEntry entry) =>
      switch (entry.attention) {
        AgentSeatAttention.waiting => AgentActivityKind.waiting,
        AgentSeatAttention.working => AgentActivityKind.running,
        AgentSeatAttention.done => switch (entry.lastEvent?.outcome) {
          null || AgentTurnOutcome.completed => AgentActivityKind.completed,
          AgentTurnOutcome.cancelled ||
          AgentTurnOutcome.failed => AgentActivityKind.interrupted,
        },
      };

  static int _priorityFor(AgentActivityKind kind) => switch (kind) {
    AgentActivityKind.waiting => 4,
    AgentActivityKind.running => 3,
    AgentActivityKind.interrupted => 2,
    AgentActivityKind.completed ||
    AgentActivityKind.failed ||
    AgentActivityKind.cancelled ||
    AgentActivityKind.unconfirmed => 1,
  };
}

class _Candidate {
  const _Candidate({
    required this.kind,
    required this.priority,
    required this.atMs,
    required this.key,
    required this.memberId,
  });

  final AgentActivityKind kind;
  final int priority;
  final int atMs;
  final String key;
  final String memberId;

  bool preferredOver(_Candidate other) {
    if (priority != other.priority) return priority > other.priority;
    if (atMs != other.atMs) return atMs < other.atMs;
    return memberId.compareTo(other.memberId) < 0;
  }
}
