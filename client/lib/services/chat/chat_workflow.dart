import 'package:flutter/foundation.dart';

/// Where one delegated subagent task is in its life.
///
/// A stream reports activity (tool calls, token counts, elapsed time), never a
/// total to divide by, so nothing here is turnable into a percentage: a task is
/// either working or in a terminal state. A UI that shows a bar or "60%" is
/// inventing it.
enum ChatWorkflowPhase {
  /// Announced, but no work has been reported yet.
  starting,

  /// The agent is calling tools (or a CLI reported progress).
  running,

  /// The CLI reported a clean result.
  completed,

  /// The CLI reported a failed result.
  failed,

  /// Stopped before finishing (interrupt, cancel, disconnect).
  stopped;

  /// True for phases where the task has not reached an outcome yet.
  bool get working =>
      this == ChatWorkflowPhase.starting || this == ChatWorkflowPhase.running;

  /// True for phases that end the task.
  bool get finished => !working;

  static ChatWorkflowPhase parse(
    Object? raw, {
    ChatWorkflowPhase? whenUnknown,
  }) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return whenUnknown ?? ChatWorkflowPhase.starting;
  }
}

/// Upper bounds on everything the pane forwards to the paired phone.
///
/// A long turn can produce hundreds of subagent tool calls; the phone gets a
/// fixed-size summary instead of the stream.
class ChatWorkflowBounds {
  const ChatWorkflowBounds._();

  /// Tasks shown at once. Oldest finished tasks are dropped first.
  static const agents = 8;

  /// Tool previews kept per running task.
  static const steps = 6;

  /// One tool preview (`Read lib/main.dart`).
  static const step = 120;

  /// Task label (`description` of the delegation call).
  static const title = 120;

  /// Bounded result summary kept after a task finishes.
  static const summary = 280;

  /// Tool / agent-type label.
  static const label = 40;
}

/// One compiled pattern for the whole workflow pipeline: every subagent tool
/// call clips its label and preview, so compiling a `RegExp` per call would be
/// the hottest allocation in the tracker.
final _whitespace = RegExp(r'\s+');

/// Collapse whitespace and cut a string to [max] characters (ellipsis included).
///
/// Length is measured in runes so a cut never splits a surrogate pair.
String clipWorkflowText(String value, int max) {
  if (max <= 0) return '';
  final collapsed = value.replaceAll(_whitespace, ' ').trim();
  if (collapsed.length <= max) return collapsed;
  final runes = collapsed.runes;
  final cut = runes.take(max - 1);
  return '${String.fromCharCodes(cut)}…';
}

/// The counters a CLI attaches to a subagent task.
///
/// These describe work *done*, not work remaining.
@immutable
class ChatWorkflowUsage {
  const ChatWorkflowUsage({this.totalTokens, this.toolUses, this.durationMs});

  final int? totalTokens;
  final int? toolUses;
  final int? durationMs;

  bool get isEmpty =>
      totalTokens == null && toolUses == null && durationMs == null;

  static ChatWorkflowUsage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final usage = ChatWorkflowUsage(
      totalTokens: _count(raw['totalTokens'] ?? raw['total_tokens']),
      toolUses: _count(raw['toolUses'] ?? raw['tool_uses']),
      durationMs: _count(raw['durationMs'] ?? raw['duration_ms']),
    );
    return usage.isEmpty ? null : usage;
  }

  Map<String, Object?> toJson() => {
    if (totalTokens != null) 'totalTokens': totalTokens,
    if (toolUses != null) 'toolUses': toolUses,
    if (durationMs != null) 'durationMs': durationMs,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatWorkflowUsage &&
          other.totalTokens == totalTokens &&
          other.toolUses == toolUses &&
          other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(totalTokens, toolUses, durationMs);
}

int? _count(Object? raw) {
  final value = raw is num
      ? raw.round()
      : raw is String
      ? int.tryParse(raw)
      : null;
  if (value == null || value < 0) return null;
  return value;
}

/// One delegated subagent task, keyed by the `Task`/`Agent` tool call that
/// started it (`parent_tool_use_id` of every message it emits).
@immutable
class ChatWorkflowAgent {
  const ChatWorkflowAgent({
    required this.id,
    this.toolUseId = '',
    this.title = '',
    this.type = '',
    this.phase = ChatWorkflowPhase.starting,
    this.lastTool = '',
    this.usage,
    this.steps = const [],
    this.summary = '',
    this.startedAtMs,
    this.settledAtMs,
  });

  /// Stable key: the delegation tool-use id, or the CLI's `task_id`.
  final String id;

  /// `tool_use_id` of the delegation call, when the CLI gave one.
  ///
  /// An empty value and a value equal to [id] denote the same link; the JSON
  /// form omits the redundant copy, and equality compares the resolved id.
  final String toolUseId;

  String get _resolvedToolUseId => toolUseId.isEmpty ? id : toolUseId;

  /// Human label (`description` of the delegation call, else `prompt`).
  final String title;

  /// `task_type` / `subagent_type` (`Explore`, `general-purpose`, …).
  final String type;

  final ChatWorkflowPhase phase;

  /// Most recent tool the agent was seen calling.
  final String lastTool;

  final ChatWorkflowUsage? usage;

  /// Tool previews while the task runs. Emptied when it finishes.
  final List<String> steps;

  /// Bounded result summary kept after the task finishes.
  final String summary;

  /// Wall-clock millis when the task was first seen (`null` when unknown, e.g.
  /// a payload produced before these fields existed).
  final int? startedAtMs;

  /// Wall-clock millis when the task entered a finished phase. `null` while the
  /// task is still working, and never overwritten by a replayed frame.
  final int? settledAtMs;

  bool get hasDetail => steps.isNotEmpty || summary.isNotEmpty;

  static ChatWorkflowAgent? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _asString(raw['id']);
    if (id.isEmpty) return null;
    final steps = [
      for (final step in (raw['steps'] as List?) ?? const [])
        if (step is String && step.trim().isNotEmpty)
          clipWorkflowText(step, ChatWorkflowBounds.step),
    ];
    return ChatWorkflowAgent(
      id: id,
      toolUseId: _asString(raw['toolUseId']).isEmpty
          ? id
          : _asString(raw['toolUseId']),
      title: clipWorkflowText(
        _asString(raw['title']),
        ChatWorkflowBounds.title,
      ),
      type: clipWorkflowText(_asString(raw['type']), ChatWorkflowBounds.label),
      phase: ChatWorkflowPhase.parse(raw['phase']),
      lastTool: clipWorkflowText(
        _asString(raw['lastTool']),
        ChatWorkflowBounds.label,
      ),
      usage: ChatWorkflowUsage.fromJson(raw['usage']),
      steps: steps.length > ChatWorkflowBounds.steps
          ? steps.sublist(steps.length - ChatWorkflowBounds.steps)
          : steps,
      summary: clipWorkflowText(
        _asString(raw['summary']),
        ChatWorkflowBounds.summary,
      ),
      startedAtMs: _count(raw['startedAtMs']),
      settledAtMs: _count(raw['settledAtMs']),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    if (toolUseId.isNotEmpty && toolUseId != id) 'toolUseId': toolUseId,
    if (title.isNotEmpty) 'title': title,
    if (type.isNotEmpty) 'type': type,
    'phase': phase.name,
    if (lastTool.isNotEmpty) 'lastTool': lastTool,
    if (usage case final counters?) 'usage': counters.toJson(),
    if (steps.isNotEmpty) 'steps': steps,
    if (summary.isNotEmpty) 'summary': summary,
    if (startedAtMs != null) 'startedAtMs': startedAtMs,
    if (settledAtMs != null) 'settledAtMs': settledAtMs,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatWorkflowAgent &&
          other.id == id &&
          other._resolvedToolUseId == _resolvedToolUseId &&
          other.title == title &&
          other.type == type &&
          other.phase == phase &&
          other.lastTool == lastTool &&
          other.usage == usage &&
          other.summary == summary &&
          other.startedAtMs == startedAtMs &&
          other.settledAtMs == settledAtMs &&
          listEquals(other.steps, steps);

  @override
  int get hashCode => Object.hash(
    id,
    _resolvedToolUseId,
    title,
    type,
    phase,
    lastTool,
    usage,
    summary,
    startedAtMs,
    settledAtMs,
    Object.hashAll(steps),
  );

  @override
  String toString() => 'ChatWorkflowAgent(${phase.name}, $id)';
}

/// Aggregate of one turn's delegated subagent tasks.
///
/// Counts are derived from [agents] so the header can never disagree with the
/// rows underneath it.
@immutable
class ChatWorkflowState {
  const ChatWorkflowState({this.agents = const []});

  final List<ChatWorkflowAgent> agents;

  bool get isEmpty => agents.isEmpty;
  bool get isNotEmpty => agents.isNotEmpty;

  int get total => agents.length;
  int get running => _counts.running;
  int get completed => _counts.completed;
  int get failed => _counts.failed;
  int get stopped => _counts.stopped;

  /// True while at least one task has not reached an outcome.
  bool get active => _counts.running > 0;

  /// All four counters in one pass. Serialization asks for every counter at
  /// once, so scanning the list once per counter would be four times the work.
  ({int running, int completed, int failed, int stopped}) get _counts {
    var running = 0, completed = 0, failed = 0, stopped = 0;
    for (final agent in agents) {
      switch (agent.phase) {
        case ChatWorkflowPhase.starting || ChatWorkflowPhase.running:
          running++;
        case ChatWorkflowPhase.completed:
          completed++;
        case ChatWorkflowPhase.failed:
          failed++;
        case ChatWorkflowPhase.stopped:
          stopped++;
      }
    }
    return (
      running: running,
      completed: completed,
      failed: failed,
      stopped: stopped,
    );
  }

  static ChatWorkflowState? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final agents = [
      for (final agent in (raw['agents'] as List?) ?? const [])
        if (ChatWorkflowAgent.fromJson(agent) case final parsed?) parsed,
    ];
    if (agents.isEmpty) return null;
    return ChatWorkflowState(
      agents: agents.length > ChatWorkflowBounds.agents
          ? agents.sublist(agents.length - ChatWorkflowBounds.agents)
          : agents,
    );
  }

  Map<String, Object?> toJson() {
    final counts = _counts;
    return {
      'agents': [for (final agent in agents) agent.toJson()],
      'running': counts.running,
      if (counts.completed > 0) 'completed': counts.completed,
      if (counts.failed > 0) 'failed': counts.failed,
      if (counts.stopped > 0) 'stopped': counts.stopped,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatWorkflowState && listEquals(other.agents, agents);

  @override
  int get hashCode => Object.hashAll(agents);
}

String _asString(Object? raw) => raw is String ? raw.trim() : '';
