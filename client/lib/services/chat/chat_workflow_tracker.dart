import 'chat_workflow.dart';

/// Folds one Claude stream-json turn's subagent traffic into a single bounded
/// summary per pane.
///
/// Claude reports one delegated task through several channels: the
/// `Task`/`Agent` `tool_use` on the main thread, `system`/`task_started`,
/// `task_progress` and `task_notification`, plus the subagent's own
/// `assistant`/`user` messages and `progress` records that carry
/// `parent_tool_use_id`. Every channel is resolved back to the delegation tool
/// call, so the pane keeps exactly one entry per task and each mutation
/// returns whether anything changed (the caller decides when to publish).
///
/// Nothing here derives a percentage: the CLI reports work done (tool calls,
/// tokens, elapsed time) and never a total.
class ChatWorkflowTracker {
  /// [clock] stamps [ChatWorkflowAgent.startedAtMs] / `settledAtMs`; tests
  /// inject a fake one so timings are deterministic.
  ChatWorkflowTracker({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// The Claude tools that delegate to a subagent.
  static const delegationTools = {'Task', 'Agent'};

  /// `type: system` subtypes that belong to subagent bookkeeping. A caller
  /// uses this to tell such a frame apart from a `system` frame that carries
  /// other state (`init`), so an unchanged task frame never republishes.
  static const systemTaskSubtypes = {
    'task_started',
    'task_progress',
    'task_notification',
  };

  static bool isDelegationTool(String name) => delegationTools.contains(name);

  final _tasks = <String, _Task>{};
  final _byTaskId = <String, String>{};
  final _byToolId = <String, String>{};
  ChatWorkflowState? _cached;
  bool _dirty = false;

  bool get isEmpty => _tasks.isEmpty;
  bool get isNotEmpty => _tasks.isNotEmpty;

  /// Number of tracked tasks (bounded by [ChatWorkflowBounds.agents]).
  int get length => _tasks.length;

  /// Bounded aggregate for the pane. Cached until the next mutation.
  ChatWorkflowState snapshot() => _cached ??= ChatWorkflowState(
    agents: [for (final task in _tasks.values) task.freeze()],
  );

  /// Drop everything. Called on disconnect and when a new turn starts, so a
  /// reconnected process can never inherit a dead run's tasks.
  bool clear() {
    final had = _tasks.isNotEmpty;
    _tasks.clear();
    _byTaskId.clear();
    _byToolId.clear();
    _cached = null;
    _dirty = false;
    return had;
  }

  void _touch() {
    _dirty = true;
    _cached = null;
  }

  bool _flush() {
    final changed = _dirty;
    _dirty = false;
    return changed;
  }

  _Task _task({String taskId = '', String toolUseId = ''}) {
    final key =
        _byTaskId[taskId] ??
        _byToolId[toolUseId] ??
        (toolUseId.isNotEmpty ? toolUseId : taskId);
    var task = _tasks[key];
    if (task == null) {
      task = _Task(key, _clock);
      _tasks[key] = task;
      _touch();
    }
    if (taskId.isNotEmpty) {
      _byTaskId[taskId] = key;
      if (task.taskId != taskId) {
        task.taskId = taskId;
        _touch();
      }
    }
    if (toolUseId.isNotEmpty) {
      _byToolId[toolUseId] = key;
      if (task.toolUseId != toolUseId) {
        task.toolUseId = toolUseId;
        _touch();
      }
    }
    _evict();
    return task;
  }

  void _evict() {
    while (_tasks.length > ChatWorkflowBounds.agents) {
      String? victim;
      for (final entry in _tasks.entries) {
        // Finished tasks stay for review; a running one is live state.
        if (entry.value.phase.finished) {
          victim = entry.key;
          break;
        }
      }
      _forget(victim ?? _tasks.keys.first);
    }
  }

  void _forget(String key) {
    _tasks.remove(key);
    _byTaskId.removeWhere((_, value) => value == key);
    _byToolId.removeWhere((_, value) => value == key);
    _touch();
  }

  /// [ChatWorkflowPhase.stopped] once the turn is over: a task that is still
  /// marked working can never finish after the CLI sent `result`, and leaving
  /// it "running" would make the header lie until the next turn. Tasks that
  /// already finished stay for review.
  bool closeTurn() {
    var changed = false;
    for (final task in _tasks.values) {
      if (task.phase.working && task.finish(ChatWorkflowPhase.stopped)) {
        changed = true;
      }
    }
    if (!changed) return false;
    _touch();
    _flush();
    return true;
  }

  /// The main thread issued a `Task`/`Agent` tool call. The task is visible
  /// from this moment, even before (or without) a `task_started` record.
  bool onDelegationToolUse({
    required String toolUseId,
    required String toolName,
    Object? input,
  }) {
    if (toolUseId.isEmpty || !isDelegationTool(toolName)) return false;
    final task = _task(toolUseId: toolUseId);
    _applyDelegationInput(task, input);
    return _flush();
  }

  void _applyDelegationInput(_Task task, Object? input) {
    if (input is! Map) return;
    final title = _text(input['description']) ?? _text(input['prompt']);
    if (title != null && task.title.isEmpty) {
      task.title = clipWorkflowText(title, ChatWorkflowBounds.title);
      _touch();
    }
    final type = _text(input['subagent_type']);
    if (type != null && task.type.isEmpty) {
      task.type = clipWorkflowText(type, ChatWorkflowBounds.label);
      _touch();
    }
  }

  /// The main thread's `tool_result` for a delegation call. A
  /// `task_notification` that already landed wins: it carries the CLI's own
  /// summary and status.
  ///
  /// An explicit interruption (the CLI marked the result cancelled, aborted,
  /// interrupted, …) stops the task instead of reporting it completed, the
  /// same way the transcript marks such a row. An error still wins over both,
  /// so a failed-and-cancelled result stays failed.
  bool onDelegationToolResult(
    String toolUseId, {
    required bool isError,
    bool interrupted = false,
    String? text,
  }) {
    if (toolUseId.isEmpty) return false;
    final key = _byToolId[toolUseId];
    final task = key == null ? null : _tasks[key];
    if (task == null || task.phase.finished) return false;
    task.finish(
      isError
          ? ChatWorkflowPhase.failed
          : interrupted
          ? ChatWorkflowPhase.stopped
          : ChatWorkflowPhase.completed,
      text: text,
    );
    _touch();
    return _flush();
  }

  /// `type: system` records with a `task_*` subtype (`task_started`,
  /// `task_progress`, `task_notification`).
  bool onSystem(Map<String, Object?> event) {
    final taskId = _text(event['task_id']) ?? '';
    final toolUseId = _text(event['tool_use_id']) ?? '';
    if (taskId.isEmpty && toolUseId.isEmpty) return false;
    switch (event['subtype']) {
      case 'task_started':
        final task = _task(taskId: taskId, toolUseId: toolUseId);
        final description =
            _text(event['description']) ?? _text(event['prompt']);
        if (description != null && task.title.isEmpty) {
          task.title = clipWorkflowText(description, ChatWorkflowBounds.title);
          _touch();
        }
        final type = _text(event['task_type']) ?? _text(event['subagent_type']);
        if (type != null && task.type.isEmpty) {
          task.type = clipWorkflowText(type, ChatWorkflowBounds.label);
          _touch();
        }
        return _flush();
      case 'task_progress':
        final task = _task(taskId: taskId, toolUseId: toolUseId);
        if (task.phase == ChatWorkflowPhase.starting) {
          task.phase = ChatWorkflowPhase.running;
          _touch();
        }
        final description = _text(event['description']);
        if (description != null && task.title.isEmpty) {
          task.title = clipWorkflowText(description, ChatWorkflowBounds.title);
          _touch();
        }
        final lastTool = _text(event['last_tool_name']);
        if (lastTool != null && task.setLastTool(lastTool)) _touch();
        if (task.mergeUsage(event['usage'])) _touch();
        return _flush();
      case 'task_notification':
        final task = _task(taskId: taskId, toolUseId: toolUseId);
        final status = (_text(event['status']) ?? '').toLowerCase();
        var changed = task.finish(switch (status) {
          'failed' || 'error' => ChatWorkflowPhase.failed,
          'stopped' ||
          'cancelled' ||
          'canceled' ||
          'interrupted' => ChatWorkflowPhase.stopped,
          _ => ChatWorkflowPhase.completed,
        }, text: _text(event['summary']));
        // A repeated notification (a replayed frame or a second channel) is a
        // no-op, so it never republishes the snapshot.
        if (task.mergeUsage(event['usage'])) changed = true;
        if (changed) _touch();
        return _flush();
    }
    return false;
  }

  /// `type: progress` records. Subagent tool activity arrives both here
  /// (`agent_progress`, `bash_progress`, …) and as `parent_tool_use_id`
  /// messages; both funnel through [_recordToolUse].
  bool onProgress(Map<String, Object?> event) {
    final data = event['data'];
    if (data is! Map) return false;
    final parent = _text(event['parentToolUseID']) ?? '';
    final toolUseId = _text(event['toolUseID']) ?? '';
    final task = _resolve(parent) ?? _resolve(toolUseId);
    // A progress record for a main-thread tool is not subagent work.
    if (task == null) return false;
    if (task.phase == ChatWorkflowPhase.starting) {
      task.phase = ChatWorkflowPhase.running;
      _touch();
    }
    final message = data['message'];
    if (message is Map) {
      final inner = message['message'];
      final content =
          message['content'] ?? (inner is Map ? inner['content'] : null);
      _recordContent(task, content);
    }
    if (task.phase.finished) return _flush();
    final lastTool =
        _text(data['tool_name']) ??
        _text(data['toolName']) ??
        _text(event['tool_name']);
    if (lastTool != null && task.setLastTool(lastTool)) _touch();
    return _flush();
  }

  /// An `assistant` / `user` record carrying `parent_tool_use_id`, i.e. a
  /// message the subagent (not the main thread) produced.
  bool onSubagentMessage(Map<String, Object?> event) {
    final parent = _text(event['parent_tool_use_id']) ?? '';
    if (parent.isEmpty) return false;
    final task = _resolve(parent) ?? _task(toolUseId: parent);
    if (task.phase == ChatWorkflowPhase.starting) {
      task.phase = ChatWorkflowPhase.running;
      _touch();
    }
    if (event['type'] == 'assistant') {
      final message = event['message'];
      if (message is Map) _recordContent(task, message['content']);
    }
    return _flush();
  }

  void _recordContent(_Task task, Object? content) {
    if (content is! List) return;
    for (final block in content) {
      if (block is! Map || block['type'] != 'tool_use') continue;
      final name = _text(block['name']) ?? '';
      if (name.isEmpty) continue;
      _recordToolUse(task, name, block['input']);
      // A subagent delegating further gets its own entry: the nested
      // subagent's records point at this call, so without it they would open
      // an untitled orphan and the parent would grow a duplicate.
      final id = _text(block['id']) ?? '';
      if (id.isNotEmpty && isDelegationTool(name)) {
        _applyDelegationInput(_task(toolUseId: id), block['input']);
      }
    }
  }

  void _recordToolUse(_Task task, String name, Object? input) {
    if (task.phase.finished) return;
    if (task.phase == ChatWorkflowPhase.starting) {
      task.phase = ChatWorkflowPhase.running;
      _touch();
    }
    if (task.setLastTool(name)) _touch();
    final target = _toolTarget(input);
    final step = clipWorkflowText(
      target.isEmpty ? name : '$name $target',
      ChatWorkflowBounds.step,
    );
    if (task.pushStep(step)) _touch();
  }

  _Task? _resolve(String id) {
    if (id.isEmpty) return null;
    final key = _byToolId[id] ?? _byTaskId[id];
    return key == null ? null : _tasks[key];
  }
}

/// One task while it is being assembled. Only [freeze] produces the immutable
/// model that leaves this file.
class _Task {
  _Task(this.id, DateTime Function() clock)
    : _clock = clock,
      startedAtMs = clock().millisecondsSinceEpoch;

  final String id;
  final DateTime Function() _clock;

  /// Wall-clock millis when the task was first created.
  final int startedAtMs;

  /// Wall-clock millis when the task first entered a finished phase.
  int? settledAtMs;
  String taskId = '';
  String toolUseId = '';
  String title = '';
  String type = '';
  String lastTool = '';
  String summary = '';
  int? totalTokens;
  int? toolUses;
  int? durationMs;
  ChatWorkflowPhase phase = ChatWorkflowPhase.starting;
  final steps = <String>[];

  bool setLastTool(String value) {
    final next = clipWorkflowText(value, ChatWorkflowBounds.label);
    if (next.isEmpty || next == lastTool) return false;
    lastTool = next;
    return true;
  }

  bool pushStep(String value) {
    if (value.isEmpty) return false;
    if (steps.isNotEmpty && steps.last == value) return false;
    steps.add(value);
    if (steps.length > ChatWorkflowBounds.steps) {
      steps.removeRange(0, steps.length - ChatWorkflowBounds.steps);
    }
    return true;
  }

  bool mergeUsage(Object? raw) {
    if (raw is! Map) return false;
    int? read(Object? value) {
      final parsed = value is num
          ? value.round()
          : value is String
          ? int.tryParse(value)
          : null;
      return parsed == null || parsed < 0 ? null : parsed;
    }

    final tokens = read(raw['total_tokens'] ?? raw['totalTokens']);
    final uses = read(raw['tool_uses'] ?? raw['toolUses']);
    final duration = read(raw['duration_ms'] ?? raw['durationMs']);
    var changed = false;
    if (tokens != null && tokens != totalTokens) {
      totalTokens = tokens;
      changed = true;
    }
    if (uses != null && uses != toolUses) {
      toolUses = uses;
      changed = true;
    }
    if (duration != null && duration != durationMs) {
      durationMs = duration;
      changed = true;
    }
    return changed;
  }

  /// Finish the task and release the tool previews it accumulated.
  ///
  /// Returns whether anything actually changed, so replayed frames stay quiet.
  bool finish(ChatWorkflowPhase next, {String? text}) {
    var changed = phase != next || steps.isNotEmpty;
    // Settle once: a replayed frame must never move the timestamp.
    if (next.finished && settledAtMs == null) {
      settledAtMs = _clock().millisecondsSinceEpoch;
    }
    phase = next;
    steps.clear();
    if (text != null && text.trim().isNotEmpty) {
      final clipped = clipWorkflowText(text, ChatWorkflowBounds.summary);
      if (clipped != summary) {
        summary = clipped;
        changed = true;
      }
    }
    return changed;
  }

  ChatWorkflowAgent freeze() {
    final usage = ChatWorkflowUsage(
      totalTokens: totalTokens,
      toolUses: toolUses,
      durationMs: durationMs,
    );
    return ChatWorkflowAgent(
      id: id,
      toolUseId: toolUseId,
      title: title,
      type: type,
      phase: phase,
      lastTool: lastTool,
      usage: usage.isEmpty ? null : usage,
      // Previews belong to a live task; a finished one keeps only its summary.
      steps: phase.finished ? const [] : List.unmodifiable(steps),
      summary: summary,
      startedAtMs: startedAtMs,
      settledAtMs: settledAtMs,
    );
  }
}

String? _text(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// The argument that identifies a tool call's target, in the same order the
/// transcript parser uses for one-line tool rows.
String _toolTarget(Object? input) {
  if (input is! Map) return '';
  for (final key in const [
    'command',
    'cmd',
    'file_path',
    'notebook_path',
    'path',
    'pattern',
    'url',
    'query',
    'description',
    'prompt',
    'skill',
  ]) {
    final value = input[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim().split('\n').first;
    }
  }
  return '';
}
