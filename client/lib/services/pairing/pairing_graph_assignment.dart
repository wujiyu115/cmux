import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../chat/agent_graph_assignment.dart';
import '../chat/agent_graph_runner.dart';
import '../chat/chat_transcript_registry.dart';
import '../chat/rpc_chat.dart';
import '../terminal/workspace_terminal_registry.dart';

/// How long a reviewed assignment stays confirmable.
const Duration pairingGraphAssignmentTtl = Duration(minutes: 2);

const int _maxPanes = 50;
const int _maxPending = 16;
const int _titleLimit = 120;
const int _labelLimit = 80;
const int _idLimit = 200;

const Map<String, Object?> _rejected = {'ok': false};

/// Injectable wall clock so expiry is deterministic in tests.
@visibleForTesting
DateTime Function() pairingGraphAssignmentNow = DateTime.now;

final _pending = <String, _PendingAssignment>{};

class _PendingAssignment {
  _PendingAssignment({
    required this.owner,
    required this.group,
    required this.graph,
    required this.graphRevision,
    required this.plan,
    required this.selectedPaneIds,
    required this.createdAt,
  });

  final Object owner;
  final WorkspaceTerminalGroup group;
  final AgentTaskGraph graph;
  final int graphRevision;
  final AgentGraphAssignmentPlan plan;
  final List<String> selectedPaneIds;
  final DateTime createdAt;
  final String ticket = const Uuid().v4();

  bool expired(DateTime now) =>
      now.difference(createdAt) >= pairingGraphAssignmentTtl;
}

/// Forgets any cached ticket; only tests need this.
@visibleForTesting
void clearPairingGraphAssignmentCache() => _pending.clear();

/// Paired-phone batch assignment for the panes already open in [group].
///
/// `preview` freezes the exact task to pane selection behind an opaque ticket;
/// `apply` executes that same frozen plan once after revalidating it. The graph
/// is never created, started, approved or dispatched from here, and failures
/// only ever return `{'ok': false}`.
Map<String, Object?> pairingGraphAssignment(
  WorkspaceTerminalGroup group,
  ChatTranscriptRegistry transcripts,
  Map<String, Object?> params,
  bool Function() active, {
  required Object owner,
}) {
  try {
    if (!active()) {
      _discardOwner(owner);
      return _rejected;
    }
    final op = params['op'];
    if (op == 'preview') {
      return _preview(group, transcripts, params, active, owner);
    }
    if (op == 'apply') {
      return _apply(group, transcripts, params, active, owner);
    }
    return _rejected;
  } on Object {
    return _rejected;
  }
}

Map<String, Object?> _preview(
  WorkspaceTerminalGroup group,
  ChatTranscriptRegistry transcripts,
  Map<String, Object?> params,
  bool Function() active,
  Object owner,
) {
  _discardOwner(owner);
  if (!active()) return _rejected;
  final graph = transcripts.tasks.graphOf(group.workspaceId);
  if (graph == null || !_canAssign(graph)) return _rejected;
  final panes = _selectedPanes(params['panes']);
  if (panes == null) return _rejected;
  final chats = _liveChats(group, transcripts);
  if (panes.any(
    (id) => group.entryById(id) == null || !chats.containsKey(id),
  )) {
    return _rejected;
  }
  final plan = buildAgentGraphAssignmentPlan(
    graph: graph,
    chats: chats,
    selectedPaneIds: panes,
  );
  if (plan.selectedPanes.length != panes.length ||
      plan.entries.isEmpty ||
      !_canAssign(graph)) {
    return _rejected;
  }
  final entries = <Map<String, Object?>>[];
  for (final entry in plan.entries) {
    entries.add({
      'task': entry.task.id,
      'pane': entry.pane.id,
      'title': _boundedText(entry.task.title, _titleLimit),
      'label': _boundedText(group.paneAttribution(entry.pane.id), _labelLimit),
    });
  }
  final pending = _PendingAssignment(
    owner: owner,
    group: group,
    graph: graph,
    graphRevision: graph.revision,
    plan: plan,
    selectedPaneIds: List.unmodifiable(panes),
    createdAt: pairingGraphAssignmentNow(),
  );
  _store(pending);
  return {'ok': true, 'ticket': pending.ticket, 'entries': entries};
}

Map<String, Object?> _apply(
  WorkspaceTerminalGroup group,
  ChatTranscriptRegistry transcripts,
  Map<String, Object?> params,
  bool Function() active,
  Object owner,
) {
  final now = pairingGraphAssignmentNow();
  _purgeExpired(now);
  final ticket = params['ticket'];
  if (ticket is! String || ticket.isEmpty || ticket.length > 64) {
    return _rejected;
  }
  final pending = _pending[ticket];
  if (pending == null || pending.ticket != ticket) return _rejected;
  if (!identical(pending.owner, owner) ||
      !identical(pending.group, group) ||
      pending.group.workspaceId != group.workspaceId) {
    return _rejected;
  }
  if (pending.expired(now)) {
    _pending.remove(ticket);
    return _rejected;
  }
  final graph = transcripts.tasks.graphOf(group.workspaceId);
  if (graph == null ||
      !identical(graph, pending.graph) ||
      graph.revision != pending.graphRevision ||
      !_canAssign(graph)) {
    _pending.remove(ticket);
    return _rejected;
  }
  if (!active()) {
    _pending.remove(ticket);
    return _rejected;
  }
  final chats = _liveChats(group, transcripts);
  if (pending.selectedPaneIds.any(
    (id) => group.entryById(id) == null || !chats.containsKey(id),
  )) {
    _pending.remove(ticket);
    return _rejected;
  }
  bool applied;
  try {
    applied = applyAgentGraphAssignmentPlan(
      plan: pending.plan,
      graph: graph,
      chats: chats,
      selectedPaneIds: pending.selectedPaneIds,
    );
  } finally {
    _pending.remove(ticket);
  }
  return applied ? const {'ok': true} : _rejected;
}

bool _canAssign(AgentTaskGraph graph) =>
    canAgentGraphAssign(graph) &&
    graph.stopped &&
    !graph.running &&
    !graph.workspaceMutation;

Map<String, RpcChat> _liveChats(
  WorkspaceTerminalGroup group,
  ChatTranscriptRegistry transcripts,
) {
  final chats = <String, RpcChat>{};
  for (final pane in group.entries) {
    final rpc = transcripts[pane.id]?.rpc;
    if (rpc != null) chats[pane.id] = rpc;
  }
  return chats;
}

List<String>? _selectedPanes(Object? value) {
  if (value is! List || value.isEmpty || value.length > _maxPanes) {
    return null;
  }
  final panes = <String>[];
  final seen = <String>{};
  for (final item in value) {
    if (item is! String ||
        item.isEmpty ||
        item.length > _idLimit ||
        !seen.add(item)) {
      return null;
    }
    panes.add(item);
  }
  return panes;
}

void _store(_PendingAssignment pending) {
  _purgeExpired(pending.createdAt);
  _discardOwner(pending.owner);
  while (_pending.length >= _maxPending) {
    _pending.remove(_pending.keys.first);
  }
  _pending[pending.ticket] = pending;
}

void _discardOwner(Object owner) {
  _pending.removeWhere((_, pending) => identical(pending.owner, owner));
}

void _purgeExpired(DateTime now) {
  _pending.removeWhere((_, pending) => pending.expired(now));
}

/// Bound and strip control characters from text that leaves the host.
final _controlChars = RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]+');
final _spaces = RegExp(r'\s+');
final _absPath = RegExp(r'''(?:[A-Za-z]:[\\/]|/)[^\s"'`]+''');

String _boundedText(String? value, int max) {
  if (value == null || value.isEmpty) return '';
  final cleaned = value
      .replaceAll(_absPath, '<path>')
      .replaceAll(_controlChars, ' ')
      .replaceAll(_spaces, ' ')
      .trim();
  if (cleaned.isEmpty) return '';
  if (cleaned.runes.length <= max) return cleaned;
  final head = String.fromCharCodes(cleaned.runes.take(max - 1));
  return '$head…';
}
