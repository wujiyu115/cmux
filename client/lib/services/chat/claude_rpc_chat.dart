import 'dart:convert';

import 'chat_transcript_row.dart';
import 'chat_workflow_archive.dart';
import 'chat_workflow_tracker.dart';
import 'rpc_chat.dart';
import 'streaming_agent_chat.dart';
import 'tool_interruption.dart';

/// Claude Code stream-json. Only the current tool invocation can be allowed.
class ClaudeRpcChat extends StreamingAgentChat {
  ClaudeRpcChat({
    required super.target,
    required super.directory,
    ChatSpawn? spawn,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now,
       super('claude', spawn: spawn ?? NativeChatCommand.claude.spawn);
  final _requests = <String, Map<String, Object?>>{};
  final _partials = <String>[];
  final _workflow = ChatWorkflowTracker();

  /// Stream-json carries no timings, so a tool's duration is the local wall
  /// clock between its `tool_use` and its `tool_result`.
  final DateTime Function() _now;
  final _toolStarted = <String, DateTime>{};
  int _block = 0;

  int? _takeElapsed(String key) {
    final started = _toolStarted.remove(key);
    if (started == null) return null;
    return ChatTranscriptRow.normalizeDurationMs(
      _now().difference(started).inMilliseconds,
    );
  }

  @override
  ChatWorkflowState? get workflowState =>
      _workflow.isEmpty ? null : _workflow.snapshot();

  /// Drop the turn's workflow, freezing its finished tasks into the transcript
  /// first. A running task is live state and never archived; a turn that only
  /// has those left archives nothing.
  void _releaseWorkflow() {
    if (_workflow.isEmpty) return;
    final state = _workflow.snapshot();
    if (state.agents.any((agent) => agent.phase.finished)) {
      final list = rows.values.toList();
      archiveChatWorkflow(list, state);
      for (final row in list) {
        if (rows[row.id] != row) rows[row.id] = row;
      }
    }
    _workflow.clear();
  }

  /// A new prompt starts a new turn: the previous turn's subagent history moves
  /// from the live controls to the row that turn ended on, so the desktop keeps
  /// the current turn in the strip and a paired phone keeps the older ones.
  @override
  void preserveTurnHistory() => _releaseWorkflow();

  void _control(String subtype, [Map<String, Object?> extra = const {}]) {
    final id = 'tp-${++sequence}';
    final request = {'subtype': subtype, ...extra};
    _requests[id] = request;
    write({'type': 'control_request', 'request_id': id, 'request': request});
  }

  @override
  void initialize() => _control('initialize');

  @override
  void onDisconnect() {
    _requests.clear();
    _partials.clear();
    _toolStarted.clear();
    _block++;
    // A dead process can never finish its tasks; never carry them across a
    // reconnect. Unfinished ones are dropped, finished ones are frozen onto
    // the transcript row the turn ended on.
    super.onDisconnect();
    _releaseWorkflow();
  }

  @override
  void send(String text) {
    // Each turn gets its own workflow view: the previous turn's tasks are
    // review material, not live state. [preserveTurnHistory] already archived
    // them before this prompt joined the transcript; this is a no-op then.
    _releaseWorkflow();
    write({
      'type': 'user',
      'message': {
        'role': 'user',
        'content': images.isEmpty
            ? text
            : [
                for (final file in images)
                  {
                    'type': 'image',
                    'source': {
                      'type': 'base64',
                      'media_type': file.mime,
                      'data': file.data,
                    },
                  },
                {'type': 'text', 'text': text},
              ],
      },
      'parent_tool_use_id': null,
      'session_id': session ?? '',
    });
  }

  @override
  void stop() => _control('interrupt');
  @override
  void select(String model) => _control('set_model', {'model': model});

  void _response(Map response) {
    final req = _requests.remove(response['request_id']);
    if (req == null) return;
    if (response['subtype'] != 'success') {
      error = response['error']?.toString();
      if (req['subtype'] == 'initialize') fail();
      return;
    }
    if (req['subtype'] == 'initialize') {
      final data = response['response'] as Map? ?? const {};
      for (final m in (data['models'] as List? ?? const []).whereType<Map>()) {
        if (m['value'] case final String name) models.add(name);
      }
      for (final c
          in (data['commands'] as List? ?? const []).whereType<Map>()) {
        if (c['name'] case final String name) commands.add('/$name');
      }
      ready = true;
      handshakeComplete();
    } else if (req['subtype'] == 'set_model') {
      model = req['model'] as String;
    }
  }

  void _permission(String id, Map request) {
    final input = request['input'];
    final name = request['tool_name'];
    void answer(bool allow) => write({
      'type': 'control_response',
      'response': {
        'subtype': 'success',
        'request_id': id,
        'response': allow
            ? {'behavior': 'allow', 'updatedInput': input}
            : {'behavior': 'deny', 'message': 'Declined'},
      },
    });
    if (request['subtype'] != 'can_use_tool' ||
        input is! Map ||
        name is! String) {
      write({
        'type': 'control_response',
        'response': {
          'subtype': 'error',
          'request_id': id,
          'error': 'Unsupported request',
        },
      });
      return;
    }
    ask(id, name, jsonEncode(input), answer);
  }

  void _message(Map event) {
    final content = (event['message'] as Map?)?['content'];
    if (content is! List) return;
    if (event['type'] == 'assistant') {
      for (final id in _partials) {
        rows.remove(id);
      }
      _partials.clear();
      _block++;
    }
    for (final b in content.whereType<Map>()) {
      switch (b['type']) {
        case 'text':
          if (event['type'] == 'assistant') {
            append(
              'assistant-${++sequence}',
              ChatTranscriptRowKind.assistant,
              b['text'] as String,
            );
          }
        case 'tool_use':
          final key = 'tool-${b['id']}';
          _toolStarted.putIfAbsent(key, _now);
          final previous = rows[key];
          final interrupted =
              toolWasInterrupted(b) || (previous?.interrupted ?? false);
          rows[key] = ChatTranscriptRow(
            id: key,
            kind: ChatTranscriptRowKind.tool,
            toolName: b['name'] as String,
            detail: jsonEncode(b['input']),
            // The same call can be re-emitted while the turn streams; a
            // known failure, interruption, success or duration stays.
            running: previous?.running ?? true,
            interrupted: interrupted,
            failed: previous?.failed ?? false,
            durationMs: previous?.durationMs,
          );
          if (b['id'] case final String id) {
            _workflow.onDelegationToolUse(
              toolUseId: id,
              toolName: b['name'] as String? ?? '',
              input: b['input'],
            );
          }
        case 'tool_result':
          final part = b['content'];
          final text = part is List
              ? part
                    .whereType<Map>()
                    .map((v) => v['text'])
                    .whereType<String>()
                    .join('\n')
              : part?.toString() ?? '';
          if (b['tool_use_id'] case final String id) {
            _workflow.onDelegationToolResult(
              id,
              isError: b['is_error'] == true,
              interrupted: toolWasInterrupted(b),
              text: text,
            );
          }
          final key = 'tool-${b['tool_use_id']}';
          final row = rows[key];
          if (row == null) continue;
          rows[key] = row.copyWith(
            text: text.length > 4000 ? '${text.substring(0, 4000)}…' : text,
            running: false,
            failed: b['is_error'] == true,
            interrupted: toolWasInterrupted(b),
            durationMs: _takeElapsed(key),
          );
      }
    }
  }

  /// Subagent traffic: no transcript rows (the main conversation stays the
  /// main conversation), only the bounded workflow summary.
  void _subagentRecord(Map<String, Object?> event) {
    if (event['parent_tool_use_id'] == null) return;
    final changed = switch (event['type']) {
      'progress' => _workflow.onProgress(event),
      'assistant' || 'user' => _workflow.onSubagentMessage(event),
      'system' => _workflow.onSystem(event),
      _ => false,
    };
    // Subagent streams are chatty; fold bursts into one frame.
    if (changed) refresh(streaming: true);
  }

  @override
  void onRecord(Map<String, Object?> event) {
    if (event['parent_tool_use_id'] != null) {
      // A nested tool may still require the user's permission on the parent
      // control channel. Dispatch it without replacing the parent's session ID.
      switch (event['type']) {
        case 'control_request':
          _permission(event['request_id'] as String, event['request'] as Map);
          refresh();
        case 'control_cancel_request':
          withdraw(event['request_id']);
          refresh();
        default:
          _subagentRecord(event);
      }
      return;
    }
    final sid = event['session_id'];
    if (sid is String && sid.isNotEmpty) {
      if (session != null && session != sid) {
        if (remote) fail();
        return;
      }
      session = sid;
    }
    switch (event['type']) {
      case 'control_response':
        _response(event['response'] as Map);
      case 'control_request':
        _permission(event['request_id'] as String, event['request'] as Map);
      case 'control_cancel_request':
        withdraw(event['request_id']);
      case 'system':
        if (event['subtype'] == 'init') {
          model = event['model'] as String? ?? model;
        } else if (ChatWorkflowTracker.systemTaskSubtypes.contains(
          event['subtype'],
        )) {
          // Task bookkeeping: only a real change is worth a frame. An
          // unchanged task frame must not republish the whole transcript.
          if (_workflow.onSystem(event)) refresh(streaming: true);
          return;
        }
      case 'progress':
        if (_workflow.onProgress(event)) {
          refresh(streaming: true);
          return;
        }
        return;
      case 'stream_event':
        final part = event['event'] as Map;
        if (!busy || part['type'] != 'content_block_delta') return;
        final delta = part['delta'] as Map;
        if (delta['type'] != 'text_delta') return;
        final key = 'partial-$_block-${part['index']}';
        if (!_partials.contains(key)) _partials.add(key);
        append(key, ChatTranscriptRowKind.assistant, delta['text'] as String);
        refresh(streaming: true);
        return;
      case 'assistant':
      case 'user':
        _message(event);
      case 'result':
        if (event['is_error'] == true || event['subtype'] != 'success') {
          error =
              event['result']?.toString() ??
              (event['errors'] as List?)?.join('\n') ??
              event['subtype']?.toString();
        }
        // The turn is over: nothing can still be running. Finished tasks stay
        // for review, unfinished ones stop instead of looking alive.
        _workflow.closeTurn();
        _partials.clear();
        _block++;
        finish();
      default:
        return;
    }
    refresh();
  }
}
