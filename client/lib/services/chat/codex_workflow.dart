import 'chat_workflow.dart';

/// Folds Codex app-server `collabAgentToolCall` items into the bounded
/// [ChatWorkflowState] a pane publishes for one turn.
///
/// Schema confirmed locally with
/// `codex app-server generate-json-schema --out <dir>`:
///
/// * `CollabAgentToolCallThreadItem`: `id`, `type`, `tool`, `status`,
///   `senderThreadId`, `receiverThreadIds`, `agentsStates`, `prompt`, `model`,
///   `reasoningEffort`.
/// * `CollabAgentTool`: `spawnAgent`, `sendInput`, `resumeAgent`, `wait`,
///   `closeAgent`, `sendMessage`, `followupTask`, `interruptAgent`,
///   `listAgents`.
/// * `CollabAgentStatus`: `pendingInit`, `running`, `interrupted`, `completed`,
///   `errored`, `shutdown`, `notFound`.
/// * `CollabAgentToolCallStatus`: `inProgress`, `completed`, `failed`,
///   `interrupted`.
///
/// ## Identity and labels
///
/// A subagent is keyed by its **receiver thread id**, the only identity a
/// spawn, a later `wait`/`sendInput` and a replayed turn agree on, so one agent
/// stays one row across all of them. The thread id is an opaque key: it is
/// never used as a label. A row is labelled by the spawn `prompt` (clipped and
/// scrubbed of thread ids); when the provider sent none the row keeps an empty
/// title and the UI falls back to its generic localized "subagent" text.
///
/// ## Provider states, never guesses
///
/// A row's phase comes from `agentsStates[threadId].status`; the tool call's own
/// `status` only bounds receivers that the provider still reports as working
/// (`failed` → failed, `interrupted` → stopped). A `completed` spawn or wait
/// never claims the agent finished on its own, and `closeAgent`/`interruptAgent`
/// → stopped is the only tool-level terminal action. Unknown status strings are
/// ignored instead of guessed. `notFound` maps to failed: the thread the row
/// tracks can no longer complete.
///
/// ## What is shown
///
/// [ChatWorkflowAgent.type], `lastTool` and `steps` stay empty: a Codex
/// collab item carries no agent-type label and the subagent's own tool calls
/// live in another thread, so nothing here is invented. The terminal status
/// `message` is kept as a bounded, scrubbed [ChatWorkflowAgent.summary].
///
/// ## Memory
///
/// Rows are bounded by [ChatWorkflowBounds.agents] (oldest finished dropped
/// first); evicted thread ids go into a small ring so a late frame of a dropped
/// agent cannot resurrect it, and every string is clipped through
/// [clipWorkflowText].
class CodexWorkflow {
  /// [clock] stamps [ChatWorkflowAgent.startedAtMs] / `settledAtMs`; tests
  /// inject a fake one so timings are deterministic.
  CodexWorkflow({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// The only item type that describes delegated subagent work. Every other
  /// item (a command, a file change, an MCP call, …) is ignored.
  static const itemType = 'collabAgentToolCall';

  /// Tools that act on subagent threads, so their receivers may become rows.
  static const agentTools = {
    'spawnAgent',
    'resumeAgent',
    'sendInput',
    'sendMessage',
    'followupTask',
    'wait',
    'closeAgent',
    'interruptAgent',
  };

  /// Tools whose successful completion shuts the targeted agents down.
  static const terminalTools = {'closeAgent', 'interruptAgent'};

  /// Evicted thread ids remembered, so a late frame cannot revive a row.
  static const _droppedIds = 64;

  static final _uuid = RegExp(
    r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
  );

  final _agents = <String, _Agent>{};
  final _dropped = <String>{};
  String? _turn;
  ChatWorkflowState? _cached;

  /// Turn the tracked agents belong to, if any.
  String? get turn => _turn;

  bool get isEmpty => _agents.isEmpty;
  bool get isNotEmpty => _agents.isNotEmpty;

  /// Bounded aggregate for the current (or latest settled) turn; `null` while
  /// nothing is tracked.
  ChatWorkflowState? get snapshot {
    if (_agents.isEmpty) return null;
    return _cached ??= ChatWorkflowState(
      agents: [for (final agent in _agents.values) agent.freeze()],
    );
  }

  /// Point the tracker at [turn]. A different turn replaces the previous view:
  /// the caller archives the finished turn before starting the next one.
  bool beginTurn(String turn) {
    if (turn.isEmpty || _turn == turn) return false;
    final had = _agents.isNotEmpty;
    _agents.clear();
    _dropped.clear();
    _turn = turn;
    _cached = null;
    return had;
  }

  /// Drop everything (new prompt, reconnect before replay, dispose).
  void clear() {
    _agents.clear();
    _dropped.clear();
    _turn = null;
    _cached = null;
  }

  /// Settle the tracked turn: a task still working can never finish after the
  /// turn ended, so it becomes [ChatWorkflowPhase.stopped]. Finished tasks keep
  /// their provider outcome. Returns the settled snapshot for archiving; the
  /// view stays published as the latest completed turn until the next begins.
  ChatWorkflowState? endTurn() {
    var changed = false;
    for (final agent in _agents.values) {
      if (agent.phase.working &&
          agent.setPhase(ChatWorkflowPhase.stopped, _clock)) {
        changed = true;
      }
    }
    if (changed) _cached = null;
    return snapshot;
  }

  /// Folds one app-server item of [turn]. Returns whether the published
  /// workflow changed; any other item type is a no-op.
  bool onItem(String turn, Map? item) {
    if (turn.isEmpty || item == null || item['type'] != itemType) return false;
    var changed = beginTurn(turn);
    final tool = item['tool'];
    if (tool is! String || tool.isEmpty) return changed;
    final sender = item['senderThreadId'];
    final receivers = [
      for (final id in (item['receiverThreadIds'] as List? ?? const []))
        if (id is String && id.isNotEmpty) id,
    ];
    final states = item['agentsStates'];
    final ids = <String>{
      if (sender is String && sender.isNotEmpty) sender,
      ...receivers,
      if (states is Map)
        for (final key in states.keys)
          if (key is String && key.isNotEmpty) key,
    };
    final creates = agentTools.contains(tool);
    final title = _title(item, ids);
    var locally = false;

    for (final id in receivers) {
      if (id == sender) continue;
      final ensured = _ensure(id, create: creates);
      if (ensured == null) continue;
      final (agent, created) = ensured;
      if (created) locally = true;
      if (title != null && agent.title.isEmpty) {
        agent.title = title;
        locally = true;
      }
    }

    // The provider's own per-agent status is the source of truth for a phase.
    if (states is Map) {
      for (final entry in states.entries) {
        final id = entry.key;
        final state = entry.value;
        if (id is! String || id.isEmpty || id == sender || state is! Map) {
          continue;
        }
        final ensured = _ensure(id, create: creates);
        if (ensured == null) continue;
        final (agent, created) = ensured;
        if (created) locally = true;
        final phase = _phaseFor(state['status']);
        // A late spawn/wait replay cannot restart a settled receiver. Only
        // an explicit new assignment reporting work opens another interval.
        if (phase != null &&
            agent.phase.finished &&
            phase.working &&
            !const {
              'resumeAgent',
              'sendInput',
              'sendMessage',
              'followupTask',
            }.contains(tool)) {
          continue;
        }
        if (phase != null && agent.setPhase(phase, _clock)) locally = true;
        final message = state['message'];
        if (phase != null && phase.finished && message is String) {
          if (agent.setSummary(_sanitize(message, ids))) locally = true;
        }
      }
    }

    // The collab call's own outcome only bounds receivers still reported as
    // working; a completed spawn/wait says nothing about the agent's finish.
    for (final id in ids) {
      if (id == sender) continue;
      final agent = _agents[id];
      if (agent == null || !agent.phase.working) continue;
      final next = switch (item['status']) {
        'failed' => ChatWorkflowPhase.failed,
        'interrupted' => ChatWorkflowPhase.stopped,
        'completed' when terminalTools.contains(tool) =>
          ChatWorkflowPhase.stopped,
        _ => null,
      };
      if (next != null && agent.setPhase(next, _clock)) locally = true;
    }
    if (locally) {
      _cached = null;
      changed = true;
    }
    return changed;
  }

  (_Agent, bool)? _ensure(String id, {required bool create}) {
    final existing = _agents[id];
    if (existing != null) return (existing, false);
    if (!create || _dropped.contains(id)) return null;
    final agent = _Agent(id, _clock);
    _agents[id] = agent;
    _evict(keep: id);
    return (agent, true);
  }

  void _evict({required String keep}) {
    while (_agents.length > ChatWorkflowBounds.agents) {
      String? victim;
      for (final entry in _agents.entries) {
        if (entry.key != keep && entry.value.phase.finished) {
          victim = entry.key;
          break;
        }
      }
      victim ??= _agents.keys.where((id) => id != keep).firstOrNull;
      if (victim == null) break;
      _agents.remove(victim);
      _dropped.add(victim);
      if (_dropped.length > _droppedIds) _dropped.remove(_dropped.first);
    }
  }

  static ChatWorkflowPhase? _phaseFor(Object? status) => switch (status) {
    'pendingInit' => ChatWorkflowPhase.starting,
    'running' => ChatWorkflowPhase.running,
    'completed' => ChatWorkflowPhase.completed,
    'errored' || 'notFound' => ChatWorkflowPhase.failed,
    'interrupted' || 'shutdown' => ChatWorkflowPhase.stopped,
    _ => null,
  };

  static String? _title(Map item, Set<String> ids) {
    if (item['tool'] != 'spawnAgent') return null;
    final prompt = item['prompt'];
    if (prompt is! String) return null;
    final text = clipWorkflowText(
      _sanitize(prompt, ids),
      ChatWorkflowBounds.title,
    );
    return text.isEmpty ? null : text;
  }

  /// Thread ids are internal routing keys; scrub them from any text that can
  /// reach a label or summary.
  static String _sanitize(String value, Set<String> ids) {
    var text = value;
    for (final id in ids) {
      if (id.length < 6) continue;
      text = text.replaceAll(id, '');
    }
    return text.replaceAll(_uuid, '');
  }
}

/// One subagent while its turn is being assembled. Only [freeze] produces the
/// immutable model that leaves this file.
class _Agent {
  _Agent(this.id, DateTime Function() clock)
    : startedAtMs = clock().millisecondsSinceEpoch;

  final String id;
  int startedAtMs;

  /// Wall-clock millis when the agent first reached a finished phase.
  int? settledAtMs;
  String title = '';
  String summary = '';
  ChatWorkflowPhase phase = ChatWorkflowPhase.starting;

  bool setPhase(ChatWorkflowPhase next, DateTime Function() clock) {
    if (phase == next) return false;
    if (phase.finished && next.working) {
      startedAtMs = clock().millisecondsSinceEpoch;
      settledAtMs = null;
      summary = '';
    }
    phase = next;
    if (next.finished && settledAtMs == null) {
      settledAtMs = clock().millisecondsSinceEpoch;
    }
    return true;
  }

  bool setSummary(String text) {
    final next = clipWorkflowText(text, ChatWorkflowBounds.summary);
    if (next.isEmpty || next == summary) return false;
    summary = next;
    return true;
  }

  ChatWorkflowAgent freeze() => ChatWorkflowAgent(
    id: id,
    title: title,
    phase: phase,
    summary: summary,
    startedAtMs: startedAtMs,
    settledAtMs: settledAtMs,
  );
}
