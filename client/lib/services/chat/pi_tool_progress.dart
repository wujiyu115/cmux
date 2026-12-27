import 'chat_workflow.dart';
import 'tool_interruption.dart';

/// Bounded progress of the tool work a Pi turn reported on its native RPC
/// stream.
///
/// ## Compatibility scope
///
/// Confirmed against the local Pi docs (`docs/json.md`,
/// `docs/message-types.md`), all addressed by the same `toolCallId`:
///
/// * `tool_execution_start` — `toolCallId`, `toolName`, `args`.
/// * `tool_execution_update` — `partialResult` (`content` + `details`).
/// * `tool_execution_end` — `result` (`content` + `details`), `isError`,
///   `durationMs`.
/// * `message_end` with `message.role == "toolResult"` — the authoritative
///   message form (`toolCallId`, `toolName`, `content`, `details`, `isError`,
///   `usage`).
///
/// Pi sends both `tool_execution_end` and the matching `toolResult` message, so
/// every mutation is idempotent: a repeated or replayed frame changes nothing
/// and returns `false`.
///
/// Best effort, **unverified** — no pi-subagents install was inspected and no
/// live session was read:
///
/// * `details.results` — a list of per-agent results. Expanded into one row per
///   entry only when the parent call is batch/delegation shaped
///   ([_isBatchTool]) or when an entry carries an explicit agent marker, so a
///   generic tool's `results` list (search hits, file matches, …) is never
///   presented as subagents. Field names are probed, not contracted:
///   `description`/`title`/`name`/`agent` for the title,
///   `subagent_type`/`subagentType`/`agent_type`/`agentType`/`agent`/
///   `agentName`/`agent_name` for the agent type, `status`/`isError`/`ok`/
///   `success`/`error` for the phase, plus `usage`/`durationMs`. An entry is
///   keyed by its own id (`id`/`toolCallId`/`taskId`/`agentId`/`runId`) when it
///   has one, otherwise by its index — which assumes the list order is stable
///   across updates.
/// * `multi_tool_use.parallel` — `args.tool_uses[].recipient_name` (a
///   `functions.`-style prefix is stripped) expands into one row per parallel
///   tool. Those children only follow the parent call's outcome: their
///   individual results arrive as text in `content`, which this tracker never
///   reads.
///
/// Explicitly out of scope: `nestedCalls` (documented on `ToolResultMessage`),
/// `content` in any shape, and `turn_end.toolResults`.
///
/// ## What is shown
///
/// Only a title and a phase. [ChatWorkflowAgent.steps],
/// [ChatWorkflowAgent.summary] and [ChatWorkflowAgent.lastTool] stay empty on
/// purpose, so a command, an environment variable or raw tool output can never
/// reach the pane or a paired phone. A plain tool keeps
/// [ChatWorkflowAgent.type] empty: the agent-type label is reserved for calls
/// that really are delegation.
///
/// ## Memory
///
/// Rows are capped by [ChatWorkflowBounds.agents] (oldest finished dropped
/// first) and row keys by [_droppedIds]; the tool-call bookkeeping map never
/// outlives the rows it owns, and every string is clipped through
/// [clipWorkflowText].
class PiToolProgress {
  /// [clock] stamps [ChatWorkflowAgent.startedAtMs] / `settledAtMs`; tests
  /// inject a fake one so timings are deterministic.
  PiToolProgress({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// Recently evicted row keys / `toolCallId`s. A late frame of a call that was
  /// already dropped must not resurrect a row, so the ring is bounded instead
  /// of remembering every id of a long turn.
  static const _droppedIds = 64;

  /// Tracked rows keyed by display id (`toolCallId` for a single call,
  /// `toolCallId#sub` for one entry of a batch call).
  final _rows = <String, _Row>{};

  /// Bookkeeping per `toolCallId`. Every call owns at least one row, so this
  /// map can never outgrow [_rows].
  final _calls = <String, _Call>{};

  final _dropped = <String>{};
  ChatWorkflowState? _cached;
  bool _dirty = false;

  /// Bounded aggregate for the pane; `null` while nothing is tracked.
  ChatWorkflowState? get workflow {
    if (_rows.isEmpty) return null;
    return _cached ??= ChatWorkflowState(
      agents: [for (final row in _rows.values) row.freeze()],
    );
  }

  /// Folds one Pi RPC record. Returns whether the snapshot a caller renders
  /// changed, so an unrelated or replayed frame never republishes the pane.
  bool onRecord(Map<String, Object?> event) {
    switch (event['type']) {
      case 'tool_execution_start':
        return _onStart(event);
      case 'tool_execution_update':
        return _onUpdate(event);
      case 'tool_execution_end':
        return _onTerminal(
          toolCallId: _idOf(event['toolCallId']),
          toolName: _label(event['toolName']),
          isError: event['isError'] == true,
          payload: event['result'],
          usage: event['usage'],
          durationMs: event['durationMs'],
        );
      case 'message_end':
        final message = event['message'];
        if (message is! Map || message['role'] != 'toolResult') return false;
        return _onTerminal(
          toolCallId: _idOf(message['toolCallId']),
          toolName: _label(message['toolName']),
          isError: message['isError'] == true,
          payload: message,
          usage: message['usage'],
          durationMs: message['durationMs'],
        );
    }
    return false;
  }

  /// Drop everything. Called on disconnect and when a new turn starts, so a
  /// reconnected process can never inherit a dead run's rows.
  void clear() {
    _rows.clear();
    _calls.clear();
    _dropped.clear();
    _cached = null;
    _dirty = false;
  }

  /// The turn is over (Pi `agent_settled` / `agent_end`). Nothing can still be
  /// running: a tool whose end frame never arrived becomes
  /// [ChatWorkflowPhase.stopped] instead of looking alive, and its late frames
  /// are ignored afterwards. Rows that already finished stay for review.
  ///
  /// [aborted] mirrors Pi's `agent_settled.aborted`. Both endings are terminal
  /// in the same way on purpose: an interrupt is not a failure, and a missing
  /// end frame is no evidence of completion.
  void finish({bool aborted = false}) {
    final terminal = ChatWorkflowPhase.stopped;
    for (final call in _calls.values) {
      if (call.ended) continue;
      call.ended = true;
      for (final key in call.rows) {
        final row = _rows[key];
        if (row != null && row.phase.working && row.setPhase(terminal)) {
          _touch();
        }
      }
    }
    _dirty = false;
  }

  // --- frames ---------------------------------------------------------------

  bool _onStart(Map<String, Object?> event) {
    final toolCallId = _idOf(event['toolCallId']);
    if (toolCallId.isEmpty || _dropped.contains(toolCallId)) return false;
    final existing = _calls[toolCallId];
    if (existing != null) {
      if (existing.ended) return false;
      _applyArgs(existing, event['args']);
      return _flush();
    }
    final call = _call(toolCallId, _label(event['toolName']));
    _applyArgs(call, event['args']);
    // The tool is executing now. Children of a parallel batch stay `starting`
    // until one of them reports work of its own.
    if (!call.batch) {
      final row = _rows[call.toolCallId];
      if (row != null &&
          row.phase == ChatWorkflowPhase.starting &&
          row.setPhase(ChatWorkflowPhase.running)) {
        _touch();
      }
    }
    return _flush();
  }

  bool _onUpdate(Map<String, Object?> event) {
    final toolCallId = _idOf(event['toolCallId']);
    if (toolCallId.isEmpty || _dropped.contains(toolCallId)) return false;
    final existing = _calls[toolCallId];
    if (existing != null && existing.ended) return false;
    final call = existing ?? _call(toolCallId, _label(event['toolName']));
    final name = _label(event['toolName']);
    if (name.isNotEmpty) call.toolName = name;
    _applyArgs(call, event['args']);
    final partial = event['partialResult'];
    if (partial is Map) {
      _applyDetails(call, partial['details']);
      _applyUsage(call, partial['usage']);
    }
    // A tool that reported a partial result is executing right now. Batch
    // children keep whatever status their own entries reported.
    if (!call.batch) {
      for (final key in List.of(call.rows)) {
        final row = _rows[key];
        if (row != null &&
            row.phase == ChatWorkflowPhase.starting &&
            row.setPhase(ChatWorkflowPhase.running)) {
          _touch();
        }
      }
    }
    return _flush();
  }

  /// Shared tail of `tool_execution_end` and the `toolResult` message: both
  /// carry `details`, `usage` and `isError` for the same call.
  bool _onTerminal({
    required String toolCallId,
    required String toolName,
    required bool isError,
    Object? payload,
    Object? usage,
    Object? durationMs,
  }) {
    if (toolCallId.isEmpty || _dropped.contains(toolCallId)) return false;
    final existing = _calls[toolCallId];
    // First terminal outcome wins: the second channel (message vs. execution
    // event) is a duplicate, never an override.
    if (existing != null && existing.ended) return false;
    final call = existing ?? _call(toolCallId, toolName);
    if (toolName.isNotEmpty) call.toolName = toolName;
    if (payload is Map) _applyDetails(call, payload['details']);
    // A terminal frame without a start frame still names a real tool call.
    if (call.rows.isEmpty) _applyInputHint(_ownRow(call), call.toolName, null);
    _applyUsage(call, usage);
    // An explicit abort status on the result is an interruption, not a clean
    // completion; a reported error still wins over it.
    final terminal = isError
        ? ChatWorkflowPhase.failed
        : toolWasInterrupted(payload)
        ? ChatWorkflowPhase.stopped
        : ChatWorkflowPhase.completed;
    final millis = _count(durationMs);
    for (final key in List.of(call.rows)) {
      final row = _rows[key];
      if (row == null) continue;
      // A row keeps the duration it measured itself; the call's own duration
      // is only a fallback for the rows that reported none.
      if (millis != null && row.durationMs == null) {
        row.durationMs = millis;
        _touch();
      }
      if (row.phase.working && row.setPhase(terminal)) _touch();
    }
    call.ended = true;
    return _flush();
  }

  // --- inputs ---------------------------------------------------------------

  /// `args` on start/update: either a batch of parallel tools
  /// (`tool_uses`) or a single call whose only safe content is its title hint.
  void _applyArgs(_Call call, Object? args) {
    final entries = _parallelEntries(args);
    if (entries.isEmpty) {
      if (call.batch) return;
      _applyInputHint(_ownRow(call), call.toolName, args);
      return;
    }
    call.batch = true;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final name = _recipientName(entry);
      final row = _childRow(call, '$i');
      _applyInputHint(
        row,
        name.isNotEmpty ? name : call.toolName,
        entry['parameters'] ?? entry['arguments'] ?? entry['args'],
      );
    }
    // The parallel wrapper itself is plumbing, not a tool the user asked for.
    call.indexed = true;
    _dropOwnRow(call);
  }

  /// `details` on update/end/result. Only a batch-shaped call (or explicit
  /// agent markers) may open one row per result entry.
  void _applyDetails(_Call call, Object? details) {
    if (details is! Map) return;
    final results = details['results'];
    if (results is! List || results.isEmpty) return;
    final entries = [
      for (final entry in results)
        if (entry is Map) entry,
    ];
    if (entries.isEmpty) return;
    if (!call.batch &&
        !_isBatchTool(call.toolName) &&
        !entries.any(_hasAgentMarker)) {
      return;
    }
    call.batch = true;
    final seen = <String, int>{};
    final next = <String>[];
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final id = _entryId(entry);
      final ordinal = seen.update(id, (n) => n + 1, ifAbsent: () => 0);
      final key = _detailKey(call, i, id, ordinal, next);
      next.add(key);
      _applyEntry(_childRow(call, key), entry);
    }
    call.detailKeys = next;
    _dropOwnRow(call);
  }

  /// A missing ID only affects its own slot. Remember IDs learned later so
  /// named siblings can reorder without changing identity. Repeated IDs use
  /// occurrence order within this frame, never the human-readable name.
  String _detailKey(
    _Call call,
    int index,
    String id,
    int ordinal,
    List<String> next,
  ) {
    if (call.indexed) return '$index';
    final token = (id, ordinal);
    final known = call.namedKeys[token];
    if (known != null && !next.contains(known)) return known;
    final prior = index < call.detailKeys.length
        ? call.detailKeys[index]
        : null;
    String key;
    if (prior != null &&
        !next.contains(prior) &&
        (id.isEmpty || !call.namedKeys.containsValue(prior))) {
      key = prior;
    } else {
      key = id.isEmpty ? '$index' : id;
      while (!call.usedKeys.add(key)) {
        key = '${id.isEmpty ? index : id}#${call.suffix++}';
      }
    }
    if (id.isNotEmpty) call.namedKeys[token] = key;
    return key;
  }

  void _applyEntry(_Row row, Map entry) {
    final type = _agentType(entry);
    if (type.isNotEmpty) {
      if (row.setType(type)) _touch();
      if (row.setTitle(type, 1)) _touch();
    }
    final title =
        _text(entry['description']) ??
        _text(entry['title']) ??
        _text(entry['name']) ??
        _text(entry['agent']);
    if (title != null && row.setTitle(title, 2)) _touch();
    if (_mergeUsage(row, entry)) _touch();
    if (_mergeUsage(row, entry['usage'])) _touch();
    final phase = _entryPhase(entry);
    if (phase != null && row.setPhase(phase)) _touch();
  }

  /// A tool call's own title hint. Only a delegation call may read `args` at
  /// all — a plain tool is titled by its name, so no `command`, `cmd`, `path`
  /// or environment value can leak through an argument.
  void _applyInputHint(_Row row, String toolName, Object? input) {
    final delegation = _isDelegationTool(toolName);
    if (!delegation) {
      if (toolName.isNotEmpty && row.setTitle(toolName, 0)) _touch();
      return;
    }
    final type = input is Map ? _agentType(input) : '';
    if (type.isNotEmpty && row.setType(type)) _touch();
    final description = input is Map ? _text(input['description']) : null;
    if (description != null) {
      if (row.setTitle(description, 2)) _touch();
    } else if (type.isNotEmpty) {
      if (row.setTitle(type, 1)) _touch();
    } else if (toolName.isNotEmpty && row.setTitle(toolName, 0)) {
      _touch();
    }
  }

  void _applyUsage(_Call call, Object? usage) {
    if (usage is! Map) return;
    // Parent usage is whole-tool work; folding it into every child would count
    // it once per child.
    if (call.rows.length != 1) return;
    final row = _rows[call.rows.first];
    if (row != null && _mergeUsage(row, usage)) _touch();
  }

  bool _mergeUsage(_Row row, Object? raw) {
    if (raw is! Map) return false;
    var changed = false;
    final tokens = _count(
      raw['totalTokens'] ?? raw['total_tokens'] ?? raw['tokens'],
    );
    if (tokens != null && tokens != row.totalTokens) {
      row.totalTokens = tokens;
      changed = true;
    }
    final uses = _count(raw['toolUses'] ?? raw['tool_uses']);
    if (uses != null && uses != row.toolUses) {
      row.toolUses = uses;
      changed = true;
    }
    final millis = _count(raw['durationMs'] ?? raw['duration_ms']);
    if (millis != null && millis != row.durationMs) {
      row.durationMs = millis;
      changed = true;
    }
    return changed;
  }

  // --- rows -----------------------------------------------------------------

  _Call _call(String toolCallId, String toolName) {
    final call = _Call(toolCallId, toolName);
    _calls[toolCallId] = call;
    return call;
  }

  _Row _ownRow(_Call call) {
    final id = call.toolCallId;
    final existing = _rows[id];
    if (existing != null) return existing;
    // Evicted already: a detached row keeps the mutation inert instead of
    // resurrecting a slot the bounds gave away.
    if (_dropped.contains(id)) return _Row(id, id, _clock);
    final row = _Row(id, id, _clock);
    _rows[id] = row;
    call.rows.add(id);
    _touch();
    return row;
  }

  _Row _childRow(_Call call, String subKey) {
    final id = '${call.toolCallId}#$subKey';
    final existing = _rows[id];
    if (existing != null) return existing;
    if (_dropped.contains(id)) return _Row(id, call.toolCallId, _clock);
    final row = _Row(id, call.toolCallId, _clock);
    _rows[id] = row;
    call.rows.add(id);
    _touch();
    return row;
  }

  /// A batch wrapper is not a row of its own once it has children.
  void _dropOwnRow(_Call call) {
    if (_rows.remove(call.toolCallId) == null) return;
    call.rows.remove(call.toolCallId);
    _touch();
  }

  void _evict() {
    while (_rows.length > ChatWorkflowBounds.agents) {
      String? victim;
      for (final entry in _rows.entries) {
        // Finished rows are review material; a running one is live state.
        if (entry.value.phase.finished) {
          victim = entry.key;
          break;
        }
      }
      _forgetRow(victim ?? _rows.keys.first);
    }
  }

  void _forgetRow(String key) {
    final row = _rows.remove(key);
    if (row == null) return;
    _touch();
    _remember(key);
    final call = _calls[row.toolCallId];
    if (call == null) return;
    call.rows.remove(key);
    if (call.rows.isEmpty) {
      _calls.remove(row.toolCallId);
      _remember(row.toolCallId);
    }
  }

  void _remember(String id) {
    if (id.isEmpty) return;
    _dropped.add(id);
    while (_dropped.length > _droppedIds) {
      _dropped.remove(_dropped.first);
    }
  }

  void _touch() {
    _dirty = true;
    _cached = null;
  }

  bool _flush() {
    _evict();
    final changed = _dirty;
    _dirty = false;
    return changed;
  }
}

/// One tool call's bookkeeping: the rows it owns and whether it is closed. Kept
/// separate from [_Row] so a late or replayed frame can never reopen a call that
/// already reached an outcome.
class _Call {
  _Call(this.toolCallId, this.toolName);

  final String toolCallId;
  String toolName;

  /// Row keys owned by this call (one for a single call, N for a batch).
  final rows = <String>[];

  bool batch = false;

  /// Children created from `args.tool_uses` always align by index.
  bool indexed = false;

  /// The sub-key each `details.results` position was rendered under, so an
  /// entry that loses (or gains) its id keeps the row it already owns.
  var detailKeys = <String>[];
  final namedKeys = <(String, int), String>{};
  final usedKeys = <String>{};
  int suffix = 1;

  bool ended = false;
}

/// One mutable row on its way to an immutable [ChatWorkflowAgent].
class _Row {
  _Row(this.id, this.toolCallId, DateTime Function() clock)
    : _clock = clock,
      startedAtMs = clock().millisecondsSinceEpoch;

  final String id;
  final String toolCallId;
  final DateTime Function() _clock;

  /// Wall-clock millis when the row was first created.
  final int startedAtMs;

  /// Wall-clock millis when the row first entered a finished phase.
  int? settledAtMs;

  String title = '';
  String type = '';
  ChatWorkflowPhase phase = ChatWorkflowPhase.starting;
  int? totalTokens;
  int? toolUses;
  int? durationMs;

  /// 0 = tool name, 1 = agent type, 2 = an explicit description. A richer
  /// source wins over a poorer one, so a title first seeded from the tool name
  /// is upgraded when a real description arrives, but never downgraded.
  int _titleRank = 0;

  bool setTitle(String value, int rank) {
    final clipped = clipWorkflowText(value, ChatWorkflowBounds.title);
    if (clipped.isEmpty) return false;
    if (_titleRank > rank) return false;
    _titleRank = rank;
    if (clipped == title) return false;
    title = clipped;
    return true;
  }

  bool setType(String value) {
    final clipped = clipWorkflowText(value, ChatWorkflowBounds.label);
    if (clipped.isEmpty || type.isNotEmpty) return false;
    type = clipped;
    return true;
  }

  bool setPhase(ChatWorkflowPhase next) {
    // A finished row never goes back to working: replays stay quiet.
    if (phase == next || phase.finished) return false;
    // Settle once, on the first transition into a finished phase.
    if (next.finished && settledAtMs == null) {
      settledAtMs = _clock().millisecondsSinceEpoch;
    }
    phase = next;
    return true;
  }

  ChatWorkflowAgent freeze() => ChatWorkflowAgent(
    id: id,
    toolUseId: toolCallId,
    title: title,
    type: type,
    phase: phase,
    startedAtMs: startedAtMs,
    settledAtMs: settledAtMs,
    usage:
        ChatWorkflowUsage(
          totalTokens: totalTokens,
          toolUses: toolUses,
          durationMs: durationMs,
        ).isEmpty
        ? null
        : ChatWorkflowUsage(
            totalTokens: totalTokens,
            toolUses: toolUses,
            durationMs: durationMs,
          ),
    // `steps`, `summary` and `lastTool` are deliberately left empty: only a
    // title and a status leave this file.
  );
}

// --- parsing helpers --------------------------------------------------------

/// Claude-style delegation tool names plus the `subagent` family. pi-subagents'
/// own tool name is unverified, so the test is name shaped and conservative.
bool _isDelegationTool(String name) {
  final lower = name.toLowerCase();
  return lower == 'task' ||
      lower == 'agent' ||
      lower.contains('subagent') ||
      lower == 'spawn_agent';
}

/// Tools whose payload is a batch of child calls, so `details.results` may be
/// rendered as one row per entry.
bool _isBatchTool(String name) {
  final lower = name.toLowerCase();
  return lower == 'multi_tool_use.parallel' ||
      lower == 'multi_tool_use' ||
      lower == 'parallel' ||
      _isDelegationTool(name);
}

bool _hasAgentMarker(Map entry) => _agentType(entry).isNotEmpty;

String _agentType(Map raw) {
  for (final key in const [
    'subagent_type',
    'subagentType',
    'agent_type',
    'agentType',
    'agent',
    'agentName',
    'agent_name',
  ]) {
    final value = _text(raw[key]);
    if (value != null) {
      final clipped = clipWorkflowText(value, ChatWorkflowBounds.label);
      if (clipped.isNotEmpty) return clipped;
    }
  }
  return '';
}

List<Map> _parallelEntries(Object? args) {
  if (args is! Map) return const [];
  final raw = args['tool_uses'] ?? args['toolUses'];
  if (raw is! List) return const [];
  return [
    for (final entry in raw)
      if (entry is Map) entry,
  ];
}

/// `recipient_name` of one parallel entry, without its `functions.`-style
/// namespace prefix. Nothing else is read from the entry but its parameters'
/// title hint.
String _recipientName(Map entry) {
  final raw =
      _text(entry['recipient_name']) ??
      _text(entry['recipientName']) ??
      _text(entry['tool_name']) ??
      _text(entry['toolName']) ??
      _text(entry['name']);
  if (raw == null) return '';
  final dot = raw.lastIndexOf('.');
  final short = dot >= 0 && dot < raw.length - 1 ? raw.substring(dot + 1) : raw;
  return clipWorkflowText(short, ChatWorkflowBounds.label);
}

String _entryId(Map entry) {
  for (final key in const ['id', 'toolCallId', 'taskId', 'agentId', 'runId']) {
    final value = _text(entry[key]);
    if (value != null) return clipWorkflowText(value, ChatWorkflowBounds.label);
  }
  return '';
}

ChatWorkflowPhase? _entryPhase(Map entry) {
  final status = entry['status'];
  if (status is String) {
    final phase = _phaseOf(status);
    if (phase != null) return phase;
  }
  if (entry['isError'] == true) return ChatWorkflowPhase.failed;
  final error = entry['error'];
  if (error is String && error.trim().isNotEmpty) {
    return ChatWorkflowPhase.failed;
  }
  // An explicitly interrupted agent is stopped, never a clean completion.
  if (toolWasInterrupted(entry)) return ChatWorkflowPhase.stopped;
  if (entry['ok'] == true ||
      entry['success'] == true ||
      entry['completed'] == true) {
    return ChatWorkflowPhase.completed;
  }
  if (entry['ok'] == false || entry['success'] == false) {
    return ChatWorkflowPhase.failed;
  }
  if (entry['isError'] == false) return ChatWorkflowPhase.completed;
  return null;
}

ChatWorkflowPhase? _phaseOf(String raw) => switch (raw.trim().toLowerCase()) {
  'starting' ||
  'pending' ||
  'queued' ||
  'waiting' => ChatWorkflowPhase.starting,
  'running' ||
  'working' ||
  'in_progress' ||
  'started' ||
  'active' => ChatWorkflowPhase.running,
  'completed' ||
  'complete' ||
  'success' ||
  'succeeded' ||
  'ok' ||
  'done' ||
  'finished' => ChatWorkflowPhase.completed,
  'failed' || 'failure' || 'error' || 'errored' => ChatWorkflowPhase.failed,
  'stopped' ||
  'cancelled' ||
  'canceled' ||
  'aborted' ||
  'interrupted' ||
  'killed' ||
  'timeout' ||
  'timed_out' => ChatWorkflowPhase.stopped,
  _ => null,
};

/// A `toolCallId`: bounded so an absurd id cannot grow the map keys, and never
/// empty (an empty id cannot be deduplicated).
String _idOf(Object? raw) {
  if (raw is! String) return '';
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return clipWorkflowText(trimmed, 128);
}

/// A tool name label (`bash`, `read`, `multi_tool_use.parallel`).
String _label(Object? raw) {
  if (raw is! String) return '';
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return clipWorkflowText(trimmed, ChatWorkflowBounds.label);
}

String? _text(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _count(Object? raw) {
  final value = raw is num
      ? raw.round()
      : raw is String
      ? int.tryParse(raw)
      : null;
  return value == null || value < 0 ? null : value;
}
