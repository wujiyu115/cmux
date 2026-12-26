import 'dart:async';

import 'package:flutter/foundation.dart';

import 'agent_activity.dart';

/// Host-side inbox of every pane's current run state plus its most recent
/// outcome. Pending approvals stay in `ChatTranscriptRegistry.pendingPanes`;
/// this only carries running / completed / failed / cancelled / unconfirmed.
///
/// Fed by transcript edges the pane already publishes, so no pane is polled.
class AgentActivityInbox {
  AgentActivityInbox({
    this.finishedTtl = agentActivityTtl,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration finishedTtl;
  final DateTime Function() _clock;

  final _byPane = <String, AgentActivityEntry>{};
  final _entries = ValueNotifier<List<AgentActivityEntry>>(const []);
  final _edge = StreamController<AgentActivityEntry?>.broadcast();
  Timer? _expiry;
  bool _disposed = false;

  ValueListenable<List<AgentActivityEntry>> get entries => _entries;

  /// One event per transition: the new entry, or null when the pane left.
  Stream<AgentActivityEntry?> get changes => _edge.stream;

  /// Publishes [kind] for [paneId]; null clears the pane. Unchanged kinds keep
  /// their original timestamp so a re-render does not reset "recently done".
  void publish(String paneId, AgentActivityKind? kind) {
    if (_disposed || paneId.isEmpty) return;
    if (kind == null) {
      remove(paneId);
      return;
    }
    if (_byPane[paneId]?.kind == kind) return;
    final entry = AgentActivityEntry(
      kind: kind,
      id: paneId,
      atMs: _clock().millisecondsSinceEpoch,
    );
    _byPane[paneId] = entry;
    _commit(entry);
  }

  void remove(String paneId) {
    if (_disposed || _byPane.remove(paneId) == null) return;
    _commit(null);
  }

  void clear() {
    if (_disposed || _byPane.isEmpty) return;
    _byPane.clear();
    _commit(null);
  }

  /// Drops finished entries past [finishedTtl]. Running entries never expire.
  void prune() {
    if (_disposed) return;
    final cutoff = _clock().millisecondsSinceEpoch - finishedTtl.inMilliseconds;
    final stale = [
      for (final entry in _byPane.values)
        if (entry.kind.isFinished && entry.atMs <= cutoff) entry.id,
    ];
    if (stale.isEmpty) return;
    for (final id in stale) {
      _byPane.remove(id);
    }
    _commit(null);
  }

  void _commit(AgentActivityEntry? edge) {
    final sorted = _byPane.values.toList()
      ..sort((a, b) {
        if (a.kind.isFinished != b.kind.isFinished) {
          return a.kind.isFinished ? 1 : -1;
        }
        return b.atMs.compareTo(a.atMs);
      });
    _entries.value = List.unmodifiable(sorted);
    if (!_edge.isClosed) _edge.add(edge);
    _scheduleExpiry();
  }

  void _scheduleExpiry() {
    _expiry?.cancel();
    _expiry = null;
    final ttl = finishedTtl.inMilliseconds;
    if (ttl <= 0) return;
    int? earliest;
    for (final entry in _byPane.values) {
      if (!entry.kind.isFinished) continue;
      final due = entry.atMs + ttl;
      if (earliest == null || due < earliest) earliest = due;
    }
    if (earliest == null) return;
    final delay = earliest - _clock().millisecondsSinceEpoch;
    _expiry = Timer(Duration(milliseconds: delay < 0 ? 0 : delay), () {
      _expiry = null;
      prune();
    });
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _expiry?.cancel();
    _expiry = null;
    _entries.dispose();
    unawaited(_edge.close());
  }
}
