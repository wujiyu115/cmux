import 'dart:async';

import 'package:flutter/foundation.dart';

import 'agent_activity.dart';

/// Host-side inbox of every pane's current run state plus its most recent
/// outcome. Pending approvals stay in `ChatTranscriptRegistry.pendingPanes`;
/// this only carries running / waiting / completed / failed / cancelled /
/// unconfirmed / interrupted.
///
/// Fed by transcript edges the pane already publishes and by terminal-hook
/// snapshots merged through [mergeTerminal], so no pane is polled.
class AgentActivityInbox {
  AgentActivityInbox({
    this.finishedTtl = agentActivityTtl,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration finishedTtl;
  final DateTime Function() _clock;

  final _byPane = <String, AgentActivityEntry>{};
  final _native = <String>{};
  final _projected = <String>{};

  /// Last edge key seen per pane for projected terminal snapshots. Kept after
  /// expiry/removal so a repeated snapshot cannot revive the same edge or reset
  /// its timestamp; only a new edge key is accepted again.
  final _projectedKeys = <String, String>{};
  static const _maxProjectedKeys = 1024;

  final _entries = ValueNotifier<List<AgentActivityEntry>>(const []);
  final _edge = StreamController<AgentActivityEntry?>.broadcast();
  Timer? _expiry;
  bool _disposed = false;

  ValueListenable<List<AgentActivityEntry>> get entries => _entries;

  /// One event per transition: the new entry, or null when the pane left.
  Stream<AgentActivityEntry?> get changes => _edge.stream;

  /// Publishes a native transcript activity [kind] for [paneId]; null clears
  /// the pane. Unchanged kinds keep their original timestamp so a re-render
  /// does not reset "recently done". Native activity wins over projected
  /// terminal activity for the same pane.
  void publish(String paneId, AgentActivityKind? kind) {
    if (_disposed || paneId.isEmpty) return;
    if (kind == null) {
      // An idle transcript poll has no authority over a terminal hook.
      if (_projected.contains(paneId)) return;
      remove(paneId);
      return;
    }
    final unchanged = _byPane[paneId]?.kind == kind;
    _native.add(paneId);
    _projected.remove(paneId);
    if (unchanged) return;
    final entry = AgentActivityEntry(
      kind: kind,
      id: paneId,
      atMs: _clock().millisecondsSinceEpoch,
    );
    _byPane[paneId] = entry;
    _commit(entry);
  }

  void remove(String paneId) {
    if (_disposed) return;
    _native.remove(paneId);
    _projected.remove(paneId);
    if (_byPane.remove(paneId) == null) return;
    _commit(null);
  }

  void clear() {
    if (_disposed || _byPane.isEmpty) return;
    _native.clear();
    _projected.clear();
    _byPane.clear();
    _commit(null);
  }

  /// Merges a complete terminal-hook snapshot (one entry per live pane).
  ///
  /// Projected panes missing from [snapshot] are dropped; native entries are
  /// never replaced. Entries carry their original [AgentActivityEntry.atMs]
  /// and a host-local [AgentActivityEntry.key]. A key already seen for a pane
  /// is ignored entirely, so repeated snapshots neither reset timestamps nor
  /// revive entries that expired or were removed.
  void mergeTerminal(Iterable<AgentActivityEntry> snapshot) {
    if (_disposed) return;
    final next = <String, AgentActivityEntry>{};
    for (final entry in snapshot) {
      if (entry.id.isEmpty) continue;
      next[entry.id] = entry;
    }
    final edges = <AgentActivityEntry?>[];
    for (final id in _projected.toList()) {
      if (next.containsKey(id)) continue;
      _projected.remove(id);
      if (_byPane.remove(id) != null) edges.add(null);
    }
    for (final entry in next.values) {
      final key = entry.key ?? '${entry.kind.name}:${entry.atMs}';
      if (_projectedKeys[entry.id] == key) continue;
      _rememberProjectedKey(entry.id, key);
      if (_native.contains(entry.id)) continue;
      final previous = _byPane[entry.id];
      _projected.add(entry.id);
      _byPane[entry.id] = entry;
      if (previous == null ||
          previous.kind != entry.kind ||
          previous.atMs != entry.atMs ||
          previous.key != entry.key) {
        edges.add(entry);
      }
    }
    if (edges.isNotEmpty) _commitEdges(edges);
  }

  void _rememberProjectedKey(String paneId, String key) {
    _projectedKeys.remove(paneId);
    _projectedKeys[paneId] = key;
    while (_projectedKeys.length > _maxProjectedKeys) {
      _projectedKeys.remove(_projectedKeys.keys.first);
    }
  }

  /// Drops finished entries past [finishedTtl]. Running and waiting entries
  /// never expire.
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
      _native.remove(id);
      _projected.remove(id);
    }
    _commit(null);
  }

  void _commit(AgentActivityEntry? edge) => _commitEdges([edge]);

  void _commitEdges(List<AgentActivityEntry?> edges) {
    final sorted = _byPane.values.toList()
      ..sort((a, b) {
        if (a.kind.isFinished != b.kind.isFinished) {
          return a.kind.isFinished ? 1 : -1;
        }
        return b.atMs.compareTo(a.atMs);
      });
    _entries.value = List.unmodifiable(sorted);
    if (!_edge.isClosed) {
      for (final edge in edges) {
        _edge.add(edge);
      }
    }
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
    _native.clear();
    _projected.clear();
    _projectedKeys.clear();
    _entries.dispose();
    unawaited(_edge.close());
  }
}
