import 'dart:async';
import 'dart:io';
import 'pi_idle.dart';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../models/runtime_target.dart';

import 'chat_transcript_parser.dart';
import 'pi_tool_progress.dart';
import 'pi_outbox_controller.dart';
import 'chat_transcript_row.dart';
import 'chat_workflow_archive.dart';
import 'tool_interruption.dart';
import 'rpc_chat.dart';

// Only send the visible tail back from the worker. Image payloads, complete
// tool outputs and older turns stay in the worker's decoded JSON graph.
Map<String, Object?>? _decodeHistory(String line) {
  final event = RpcChat.decodeLine(line);
  if (event == null ||
      event['type'] != 'response' ||
      event['command'] != 'get_messages' ||
      event['success'] != true) {
    return event;
  }
  final data = event['data'];
  final messages = data is Map ? data['messages'] : null;
  if (messages is! List) return event;
  event['data'] = {
    'rows': const PiChatTranscriptParser().parseHistory(messages),
  };
  return event;
}

class PiRpcChat extends RpcChat {
  PiRpcChat({
    required super.target,
    required super.directory,
    ChatSpawn? spawn,
    this.idleAllowed,
    this.idleDelay = const Duration(minutes: 30),
    this.reopenLocal,
    this.resumeId,
  }) : super(
         spawn:
             spawn ??
             ((target, directory) => NativeChatCommand.pi.spawn(
               target,
               directory,
               resumeId: resumeId,
             )),
       );

  /// Exact session reopened with --session; never silently accept another.
  final String? resumeId;
  final Duration idleDelay;
  final bool Function()? idleAllowed;
  final Future<Process> Function(String id)? reopenLocal;
  final _idleChecks = <String, Completer<Map?>>{};
  @override
  Future<Process> openLocal() => _session != null && reopenLocal != null
      ? reopenLocal!(_session!)
      : super.openLocal();

  late final PiIdle? idle = idleAllowed == null || reopenLocal == null || remote
      ? null
      : PiIdle(
          delay: idleDelay,
          eligible: () =>
              connected &&
              _ready &&
              !_busy &&
              !_stopping &&
              !_messagesPending &&
              _dialogs.isEmpty &&
              _turnOutcome == 'completed' &&
              _session != null &&
              _receipts.isEmpty &&
              _queued == 0 &&
              _outbox.items.isEmpty &&
              !_outbox.sending &&
              idleAllowed!(),
          suspend: suspendLocal,
          resume: () {
            refresh();
            unawaited(start());
          },
          changed: () => refresh(),
          inspect: () async {
            final check = Completer<Map?>();
            final id = _request('get_state');
            if (!connected) return null;
            _idleChecks[id] = check;
            try {
              return await check.future.timeout(const Duration(seconds: 5));
            } finally {
              _idleChecks.remove(id);
              _requests.remove(id);
            }
          },
        );
  @override
  String? get resumeSessionId => resumeId;
  final _toolProgress = PiToolProgress();
  final _toolStarted = <String, DateTime>{};
  bool _actorBusy = false, _messagesPending = false;
  bool _compacting = false, _autoRetry = false;
  int _pendingSteers = 0, _pendingFollowUps = 0;
  String? _activity;
  int get _queued => _pendingSteers + _pendingFollowUps;

  final _state = ValueNotifier(
    const ChatTranscriptSnapshot(family: 'pi', controls: ChatControls()),
  );
  @override
  ValueListenable<ChatTranscriptSnapshot> get transcript => _state;
  final _rows = <ChatTranscriptRow>[];
  final _partial = <int, ChatTranscriptRow>{};
  final _dialogs = <String, Map<String, Object?>>{};
  final _timeouts = <String, Timer>{};
  final _models = <String, (String, String)>{};
  final _requests = <String, String>{};
  final _receipts = <String, (Completer<bool>?, Timer)>{};
  // Only queue counts added since the last authoritative queue_update can
  // be rolled back by a rejection or an extension handling the input.
  final _optimistic = <String>{};
  String? _starting;
  String? _turnOutcome;
  String? _lastStop;
  bool _stopping = false;
  int _turnGeneration = 0;
  int _turnStart = 0;
  String? _sideTicket, _previousReply;
  bool _openingSide = false;

  // A phone may request a side chat, but never supplies its context. Only
  // settled visible text is eligible. Never read the active Pi session file.
  String? get sideTicket =>
      target.kind == RuntimeKind.local &&
          connected &&
          _ready &&
          _actorBusy &&
          !_stopping &&
          !_messagesPending &&
          !_openingSide &&
          _model != null
      ? _sideTicket
      : null;

  Future<T?> withSideQuestion<T>(
    String ticket,
    Future<T?> Function(String? reply, bool Function() current) open,
  ) async {
    if (sideTicket != ticket) return null;
    final model = _model;
    final session = _session;
    bool current() =>
        connected &&
        _ready &&
        _actorBusy &&
        !_stopping &&
        _sideTicket == ticket &&
        _model == model &&
        _session == session;
    _openingSide = true;
    refresh();
    try {
      return await open(_previousReply, current);
    } finally {
      _openingSide = false;
      if (_sideTicket == ticket) _sideTicket = const Uuid().v4();
      if (connected) refresh();
    }
  }

  /// Freeze the turn's finished subagent roster onto the last transcript row,
  /// so a paired phone keeps it once the live controls move on to the next
  /// prompt. Only agent-typed entries are archived: a plain tool call stays a
  /// transcript row and never becomes a frozen subagent. A roster that still
  /// has a working task is live state and stays in the controls instead, so
  /// the same task is never both live and archived — unless [dropActive] says
  /// the caller is about to replace the whole roster anyway.
  void _archiveTurnWorkflow({bool dropActive = false}) {
    final workflow = _toolProgress.workflow;
    if (workflow == null) return;
    if (workflow.active && !dropActive) return;
    final agents = [
      for (final agent in workflow.agents)
        if (agent.type.isNotEmpty) agent,
    ];
    if (agents.isNotEmpty) {
      archiveChatWorkflow(_rows, ChatWorkflowState(agents: agents));
    }
    if (!workflow.active) _toolProgress.clear();
  }

  void _rememberReply() {
    if (_lastStop != 'stop' || _turnOutcome != 'completed') return;
    for (var i = _rows.length - 1; i >= _turnStart; i--) {
      final row = _rows[i];
      if (row.kind == ChatTranscriptRowKind.user) return;
      if (row.kind != ChatTranscriptRowKind.assistant || row.running) continue;
      final text = row.text.trim();
      if (text.isEmpty) continue;
      if (text.length <= 1200) {
        _previousReply = text;
      } else {
        final end = (text.codeUnitAt(1198) & 0xfc00) == 0xd800 ? 1198 : 1199;
        _previousReply = '${text.substring(0, end)}…';
      }
      return;
    }
  }

  final _stopRequests = <String, Completer<bool>>{};
  late final _outbox = PiOutboxController(
    changed: () => refresh(),
    available: () =>
        _ready &&
        connected &&
        !_busy &&
        !_stopping &&
        _dialogs.isEmpty &&
        _receipts.isEmpty,
    send: (action, text) => dispatchConfirmed(action, text),
  );

  Future<bool> _stopAndRecover() async {
    if (_stopping ||
        _outbox.sending ||
        !_ready ||
        !connected ||
        !_busy ||
        _receipts.isNotEmpty) {
      return false;
    }
    _stopping = true;
    _outbox.pause();
    final generation = epoch;
    final turn = _turnGeneration;
    final clear = Completer<bool>();
    final id = _request('clear_queue');
    if (!isCurrent(generation)) return false;
    _stopRequests[id] = clear;
    refresh();
    // Keep a timed-out clear request registered: a late response is the only
    // remaining copy of the text. Never abort a later turn on its behalf.
    final ok = await clear.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => false,
    );
    if (!isCurrent(generation)) return false;
    var stopped = ok;
    if (ok && _busy && turn == _turnGeneration) {
      final abort = Completer<bool>();
      final abortId = _request('abort');
      if (!isCurrent(generation)) return false;
      _stopRequests[abortId] = abort;
      stopped = await abort.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => false,
      );
      _stopRequests.remove(abortId);
      _requests.remove(abortId);
    }
    if (!isCurrent(generation)) return false;
    _stopping = false;
    refresh();
    return stopped;
  }

  Timer? _startWatch;
  String? _startProbe;

  void _clearWatch() {
    _startWatch?.cancel();
    _startWatch = null;
    _requests.remove(_startProbe);
    _startProbe = null;
  }

  // A successful prompt response only acknowledges acceptance. Probe once if
  // no lifecycle event follows it. Don't poll healthy sessions or replay input.
  void _watchForStart() {
    _startWatch = Timer(const Duration(seconds: 5), () {
      _startProbe = _request('get_state');
      if (!connected) return;
      _startWatch = Timer(const Duration(seconds: 8), () {
        _clearWatch();
        _activity = _turnOutcome = 'unconfirmed';
        _busy = _staysBusy();
        _outbox.pause();
        refresh();
      });
    });
  }

  List<String> _levels = const [];
  String? _level;
  int? _tokens, _percent;
  List<String> _commands = const [];

  /// Re-read the live Pi catalog when the phone opens the picker. Coalesce
  /// overlapping reads without retrying any prompt or changing the session.
  void refreshCatalog() {
    if (!connected || !_ready || failed) return;
    for (final type in ['get_commands', 'get_available_models']) {
      if (!_requests.containsValue(type)) _request(type);
    }
  }

  String? _model, _session, _error;
  bool _ready = false, _busy = false;
  int _seq = 0, _message = 0;

  @override
  FutureOr<Map<String, Object?>?> decodeRecord(String line) {
    if (!_messagesPending) return super.decodeRecord(line);
    return line.length >= 65536
        ? compute(_decodeHistory, line)
        : _decodeHistory(line);
  }

  @override
  void initialize() {
    _request('get_state');
    _request('get_available_models');
    _request('get_commands');
  }

  Map<String, Object?> _payload(String text) => {
    'message': text,
    if (images.isNotEmpty)
      'images': [
        for (final file in images)
          {'type': 'image', 'data': file.data, 'mimeType': file.mime},
      ],
  };

  bool _staysBusy() =>
      _actorBusy ||
      _starting != null ||
      _startWatch != null ||
      _queued > 0 ||
      _messagesPending ||
      _compacting ||
      _autoRetry;

  String _request(
    String type, [
    Map<String, Object?> fields = const {},
    Completer<bool>? receipt,
  ]) {
    final id = 'tp-${++_seq}';
    _requests[id] = type;
    if (type == 'prompt' || type == 'steer' || type == 'follow_up') {
      if (type == 'prompt') {
        _starting = id;
      } else {
        _optimistic.add(id);
      }
      // Leave room for the paired client's 10s RPC deadline. Never replay an
      // uncertain input. A real agent_start still owns the running turn.
      _receipts[id] = (
        receipt,
        Timer(const Duration(seconds: 8), () {
          _requests.remove(id);
          if (id == _starting && !_actorBusy) {
            _turnOutcome = 'unconfirmed';
            _outbox.pause();
          }
          _resolve(id, type, accepted: false, handled: false);
          _busy = _staysBusy();
          refresh();
        }),
      );
    }
    write({'type': type, 'id': id, ...fields});
    return id;
  }

  void _resolve(
    String id,
    String command, {
    required bool accepted,
    required bool handled,
  }) {
    final receipt = _receipts.remove(id);
    if (receipt == null) return;
    receipt.$2.cancel();
    if (_starting == id) {
      _starting = null;
      if (!_actorBusy && (!accepted || handled)) {
        _turnOutcome ??= accepted ? 'completed' : 'failed';
        if (!accepted) _outbox.pause();
      }
      if (accepted && !handled && !_actorBusy && !_autoRetry && !_compacting) {
        _watchForStart();
      }
    }
    if (_optimistic.remove(id) && (!accepted || handled)) {
      if (command == 'steer') _pendingSteers--;
      if (command == 'follow_up') _pendingFollowUps--;
    }
    receipt.$1?.complete(accepted);
  }

  @override
  FutureOr<bool> dispatchConfirmed(
    String action,
    String value, {
    String? requestId,
  }) {
    if (action == 'wake' && idle?.sleeping == true) {
      idle!.wake();
      return true;
    }
    if (action == 'stopRecover') return _stopAndRecover();
    if (action == 'outbox') {
      if (!_ready || _messagesPending || !connected || _stopping) return false;
      return _outbox.edit(value);
    }
    if (!const {'send', 'attach', 'steer', 'followUp'}.contains(action)) {
      return dispatch(action, value, requestId: requestId);
    }
    final receipt = Completer<bool>();
    final sent = action == 'attach'
        ? withAttachments(value, (text) => act('send', text, receipt: receipt))
        : act(action, value, receipt: receipt);
    if (!sent) return false;
    return receipt.future;
  }

  @override
  bool act(
    String action,
    String value, {
    String? requestId,
    Completer<bool>? receipt,
  }) {
    if (!connected || _stopping) return false;
    if (!_ready && action != 'answer' && action != 'cancel') return false;
    switch (action) {
      case 'send':
        if (_busy ||
            _messagesPending ||
            !_ready ||
            _dialogs.isNotEmpty ||
            (value.trim().isEmpty && images.isEmpty)) {
          return false;
        }
        _busy = true;
        _lastStop = _turnOutcome = null;
        _error = null;
        _activity = null;
        // The previous turn is over: freeze its finished subagent roster onto
        // the row it ended on while the rows still end there.
        _archiveTurnWorkflow(dropActive: true);
        _toolProgress.clear();
        _request('prompt', _payload(value), receipt);
      case 'steer' || 'followUp':
        if (!_busy ||
            !_ready ||
            _messagesPending ||
            _dialogs.isNotEmpty ||
            (value.trim().isEmpty && images.isEmpty) ||
            (action == 'steer' ? _pendingSteers : _pendingFollowUps) >= 16) {
          return false;
        }
        if (action == 'steer') {
          _pendingSteers++;
        } else {
          _pendingFollowUps++;
        }
        _request(
          action == 'steer' ? 'steer' : 'follow_up',
          _payload(value),
          receipt,
        );
      case 'stop':
        if (!_busy && !_actorBusy && _queued == 0) return false;
        _outbox.pause();
        _request('abort');
      case 'effort':
        if (_busy || !_levels.contains(value)) return false;
        _request('set_thinking_level', {'level': value});
      case 'model':
        final selected = _models[value];
        if (_busy || selected == null) return false;
        _request('set_model', {
          'provider': selected.$1,
          'modelId': selected.$2,
        });
      case 'answer':
      case 'cancel':
        final dialog = _dialogs[requestId];
        if (dialog == null || _dialogs.keys.first != requestId) return false;
        final reply = <String, Object?>{
          'type': 'extension_ui_response',
          'id': requestId,
        };
        if (action == 'cancel') {
          reply['cancelled'] = true;
        } else if (dialog['method'] == 'confirm') {
          if (value != 'true' && value != 'false') return false;
          reply['confirmed'] = value == 'true';
        } else {
          if (dialog['method'] == 'select' &&
              !(dialog['options'] as List).contains(value)) {
            return false;
          }
          reply['value'] = value;
        }
        _dialogs.remove(requestId);
        _timeouts.remove(requestId)?.cancel();
        write(reply);
      default:
        return false;
    }
    refresh();
    return !failed;
  }

  @override
  void onRecord(Map<String, Object?> event) {
    switch (event['type']) {
      case 'response':
        final id = event['id'];
        if (id is! String) return;
        final command = _requests[id];
        if (command == null || command != event['command']) return;
        _requests.remove(id);
        final data = event['data'] is Map ? event['data'] as Map : const {};
        final inspection = _idleChecks.remove(id);
        if (inspection != null) {
          inspection.complete(
            event['success'] == true && data['sessionId'] == _session
                ? data
                : null,
          );
          return;
        }
        if (command == 'clear_queue' || command == 'abort') {
          var ok = event['success'] == true;
          if (command == 'clear_queue' && ok) {
            final steering = data['steering'];
            final follow = data['followUp'];
            ok = steering is List && follow is List;
            if (ok) {
              _optimistic.clear();
              _pendingSteers = _pendingFollowUps = 0;
              _outbox.recover([
                ...steering.whereType<String>(),
                ...follow.whereType<String>(),
              ]);
              _busy = _staysBusy();
            }
          }
          _stopRequests.remove(id)?.complete(ok);
          if (!ok) _error = event['error'] as String?;
          break;
        }
        if (id == _startProbe) {
          _clearWatch();
          if (event['success'] == true && data['sessionId'] != _session) {
            return fail();
          }
          _actorBusy = data['isStreaming'] == true;
          _compacting = data['isCompacting'] == true;
          _busy = _staysBusy();
          if (!_busy) {
            _activity = _turnOutcome = 'unconfirmed';
            _outbox.pause();
          }
          break;
        }
        _resolve(
          id,
          command,
          accepted: event['success'] == true,
          handled: data['disposition'] == 'handled',
        );
        if (event['success'] != true) {
          if (command == 'get_state' || command == 'get_messages') {
            _error = event['error'] as String?;
            return fail();
          }
          _busy = _staysBusy();
          _error = event['error'] as String?;
          break;
        }
        switch (command) {
          case 'get_state':
            final sid = data['sessionId'] as String?;
            final expected = _session ?? resumeId;
            if (expected != null && sid != expected || sid == null) {
              return fail();
            }
            if (!_ready) {
              _messagesPending = data['messageCount'] != 0;
              if (_messagesPending) {
                _request('get_messages');
              } else {
                handshakeComplete();
              }
            }
            _ready = true;
            _session = sid;
            _model = _modelLabel(data['model']);
            _level = data['thinkingLevel'] as String?;
            _compacting = data['isCompacting'] == true;
            _actorBusy = _actorBusy || data['isStreaming'] == true;
            _busy = _staysBusy();
            _request('get_available_thinking_levels');
            _request('get_session_stats');
          case 'get_messages':
            final rows = data['rows'];
            if (rows is! List<ChatTranscriptRow>) return fail();
            _rows
              ..clear()
              ..addAll(rows);
            // The history belongs to the session being loaded: a roster from
            // any earlier stream must never attach to one of its rows.
            _toolProgress.clear();
            _messagesPending = false;
            handshakeComplete();
            _busy = _staysBusy();
          case 'get_available_thinking_levels':
            _levels = (data['levels'] as List? ?? const [])
                .whereType<String>()
                .toList();
          case 'set_thinking_level':
            _request('get_state');
          case 'get_session_stats':
            _tokens = (data['tokens'] as Map?)?['total'] as int?;
            _percent = ((data['contextUsage'] as Map?)?['percent'] as num?)
                ?.round();
          case 'get_available_models':
            if (data['models'] is! List) break;
            _models.clear();
            for (final model
                in (data['models'] as List? ?? const []).whereType<Map>()) {
              final label = _modelLabel(model);
              if (label != null) {
                _models[label] = (
                  model['provider'] as String,
                  model['id'] as String,
                );
              }
            }
          case 'get_commands':
            _commands = [
              for (final c
                  in (data['commands'] as List? ?? const []).whereType<Map>())
                if (c['name'] is String) '/${c['name']}',
            ];
          case 'set_model':
            _model = _modelLabel(data) ?? _model;
            refreshCatalog();
            _levels = const [];
            _request('get_state');
            _error = null;
          case 'prompt' || 'steer' || 'follow_up':
            _busy = _staysBusy();
        }
      case 'extension_ui_request':
        final method = event['method'];
        final id = event['id'];
        if (method == 'notify') {
          _error = event['message'] as String?;
        } else if (id is String &&
            const ['confirm', 'select', 'input', 'editor'].contains(method)) {
          if (method == 'select' && event['options'] is! List) return;
          _dialogs[id] = event;
          final timeout = event['timeout'];
          if (timeout is int && timeout > 0) {
            _timeouts[id] = Timer(Duration(milliseconds: timeout), () {
              _dialogs.remove(id);
              _timeouts.remove(id);
              refresh();
            });
          }
        }
      case 'agent_start':
        _turnStart = _rows.length;
        _sideTicket = const Uuid().v4();
        _turnGeneration++;
        _clearWatch();
        _lastStop = _turnOutcome = null;
        if (_activity == 'unconfirmed') _activity = null;
        _actorBusy = _busy = true;
      case 'message_update':
        _delta(event['assistantMessageEvent'] as Map);
        refresh(streaming: true);
        return;
      case 'message_end':
        final message = event['message'] as Map;
        if (message['role'] == 'assistant') {
          _partial.clear();
          _lastStop = message['stopReason'] as String?;
          if (_lastStop == 'error') {
            _error = message['errorMessage'] as String?;
          }
          _rememberToolStarts(message);
        }
        _toolProgress.onRecord(event);
        if (message['role'] == 'user') {
          // A new turn starts here, including queued steering/follow-up and an
          // automatically continued run that never sends another prompt.
          // Archive before the new user row joins, so the previous turn's
          // subagents keep their own anchor.
          _archiveTurnWorkflow();
        }
        if (message['role'] == 'toolResult') {
          _result(
            message['toolCallId'],
            message['content'],
            isError: message['isError'] == true,
            details: message['details'],
            aborted: toolWasInterrupted(message),
            durationMs: message['durationMs'],
            finishedAt: message['timestamp'],
          );
        } else {
          _appendMessage(message);
        }
      case 'tool_execution_start' ||
          'tool_execution_update' ||
          'tool_execution_end':
        _toolProgress.onRecord(event);
        if (event['type'] == 'tool_execution_start') {
          _toolStart(event['toolCallId'], event['timestamp']);
        }
        if (event['type'] == 'tool_execution_end') {
          final result = event['result'];
          // The abort marker rides on `result.details` for the execution
          // channel and on the message itself for the toolResult channel.
          final details = result is Map
              ? result['details'] ?? event['details']
              : event['details'];
          _result(
            event['toolCallId'],
            result is Map ? result['content'] : null,
            isError: event['isError'] == true,
            details: details,
            aborted: toolWasInterrupted(event) || toolWasInterrupted(result),
            durationMs: event['durationMs'],
            finishedAt: event['timestamp'],
          );
        }
      case 'agent_end':
        // A low-level run can be followed by auto-retry, compaction or queue.
        _partial.clear();
        _toolProgress.finish();
        // A tool still marked running will never report now: the run is over.
        _interruptRunningTools();
        _busy = _staysBusy();
        if (!_busy) _request('get_session_stats');
      case 'queue_update':
        _optimistic.clear();
        _pendingSteers = (event['steering'] as List? ?? const []).length.clamp(
          0,
          16,
        );
        _pendingFollowUps = (event['followUp'] as List? ?? const []).length
            .clamp(0, 16);
        _busy = _staysBusy();
      case 'compaction_start':
        _clearWatch();
        _compacting = true;
        _activity = 'compacting';
        _busy = true;
      case 'compaction_end':
        _compacting = false;
        _activity = null;
        _autoRetry = event['willRetry'] == true;
        if (event['errorMessage'] case final String error) {
          if (error.isNotEmpty) _error = error;
        }
        _busy = _staysBusy();
      case 'auto_retry_start':
        _clearWatch();
        _autoRetry = true;
        _activity = 'retry';
        _busy = true;
        if (event['errorMessage'] case final String error) {
          if (error.isNotEmpty) _error = error;
        }
      case 'auto_retry_end':
        _autoRetry = false;
        _activity = null;
        if (event['success'] == true) {
          _error = null;
        } else {
          _error = event['finalError'] as String? ?? _error;
          _lastStop = 'error';
        }
        _busy = _staysBusy();
      case 'agent_settled':
        _turnGeneration++;
        _turnOutcome = event['aborted'] == true || _lastStop == 'aborted'
            ? 'cancelled'
            : _lastStop == null || _lastStop == 'error'
            ? 'failed'
            : 'completed';
        _sideTicket = null;
        _rememberReply();
        if (_turnOutcome != 'completed') _outbox.pause();
        _clearWatch();
        _starting = null;
        _optimistic.clear();
        _actorBusy = _compacting = _autoRetry = false;
        _pendingSteers = _pendingFollowUps = 0;
        _activity = null;
        _busy = _staysBusy();
        if (!_busy) _request('get_session_stats');
        _partial.clear();
        _toolProgress.finish(aborted: event['aborted'] == true);
        _interruptRunningTools();
      default:
        return;
    }
    refresh();
    if (_turnOutcome == 'completed') {
      _outbox.pump();
      if (!_busy) idle?.reset();
    }
  }

  void _appendMessage(Map message) {
    final parsed = const PiChatTranscriptParser().parseMessage(
      message,
      'rpc-${_message++}',
    );
    if (parsed.isEmpty && message['role'] == 'user') {
      final hasImage =
          message['content'] is List &&
          (message['content'] as List).any(
            (b) => b is Map && b['type'] == 'image',
          );
      if (hasImage) {
        _rows.add(
          ChatTranscriptRow(
            id: 'rpc-image-${_message++}',
            kind: ChatTranscriptRowKind.user,
            text: '[Image]',
          ),
        );
      }
    }
    _rows.addAll(parsed);
  }

  String? _modelLabel(Object? model) =>
      model is Map && model['provider'] is String && model['id'] is String
      ? '${model['provider']}/${model['id']}'
      : null;

  void _delta(Map event) {
    final index = event['contentIndex'];
    final type = event['type'];
    if (index is! int ||
        !const [
          'text_delta',
          'thinking_delta',
          'text_end',
          'thinking_end',
        ].contains(type)) {
      return;
    }
    final thinking = type == 'thinking_delta' || type == 'thinking_end';
    final previous = _partial[index]?.text ?? '';
    _partial[index] = ChatTranscriptRow(
      id: 'rpc-$_message#${thinking ? 'thinking' : 'text'}$index',
      kind: thinking
          ? ChatTranscriptRowKind.thought
          : ChatTranscriptRowKind.assistant,
      text: event['content'] as String? ?? '$previous${event['delta'] ?? ''}',
    );
  }

  void _result(
    Object? id,
    Object? content, {
    bool isError = false,
    Object? details,
    bool aborted = false,
    Object? durationMs,
    Object? finishedAt,
  }) {
    if (id is! String) return;
    final i = _rows.lastIndexWhere((r) => r.id.endsWith('#tool:$id'));
    if (i < 0) return;
    final row = _rows[i];
    // A settled row is never reactivated: no later channel may make it run
    // again, rewrite its text or stretch an already measured duration.
    if (!row.running) {
      // A failure is the one thing a late channel can still establish: a
      // failed tool must never be left looking completed or interrupted.
      if (isError && !row.failed) {
        _rows[i] = row.copyWith(failed: true, interrupted: false);
      } else if (!isError &&
          !row.failed &&
          !row.interrupted &&
          (aborted || toolWasInterrupted(details))) {
        // A later channel's explicit abort is evidence too: a plain success
        // from the first channel must not make an interrupted call look clean.
        _rows[i] = row.copyWith(interrupted: true);
      }
      return;
    }
    final interrupted =
        !isError && !row.failed && (aborted || toolWasInterrupted(details));
    final text = content is List
        ? content
              .whereType<Map>()
              .map((b) => b['text'])
              .whereType<String>()
              .join('\n')
        : '';
    _rows[i] = row.copyWith(
      running: false,
      text: text.length > 4000 ? '${text.substring(0, 4000)}…' : text,
      failed: isError,
      interrupted: interrupted,
      durationMs:
          ChatTranscriptRow.normalizeDurationMs(durationMs) ??
          _toolElapsed(id, finishedAt) ??
          _storedElapsed(row.at, finishedAt),
    );
  }

  /// A tool row that is still running when the run ends or the process goes
  /// away has no result coming: it is interrupted, never left running. Rows
  /// that already finished keep their outcome.
  void _interruptRunningTools() {
    for (var i = 0; i < _rows.length; i++) {
      final row = _rows[i];
      if (!row.running) continue;
      _rows[i] = row.failed
          ? row.copyWith(running: false)
          : row.copyWith(running: false, interrupted: true);
    }
  }

  /// pi timestamps are epoch numbers (seconds or milliseconds).
  DateTime? _eventTime(Object? raw) {
    if (raw is num) {
      final ms = raw.abs() < 100000000000 ? (raw * 1000).round() : raw.round();
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  void _toolStart(Object? id, Object? timestamp) {
    if (id is! String || id.isEmpty) return;
    _toolStarted.putIfAbsent(id, () => _eventTime(timestamp) ?? DateTime.now());
  }

  int? _toolElapsed(Object? id, Object? finishedAt) {
    if (id is! String) return null;
    final start = _toolStarted.remove(id);
    if (start == null) return null;
    final end = _eventTime(finishedAt) ?? DateTime.now();
    return ChatTranscriptRow.normalizeDurationMs(
      end.difference(start).inMilliseconds,
    );
  }

  int? _storedElapsed(DateTime? start, Object? finishedAt) {
    final end = _eventTime(finishedAt);
    if (start == null || end == null) return null;
    return ChatTranscriptRow.normalizeDurationMs(
      end.difference(start).inMilliseconds,
    );
  }

  /// A tool call's assistant message already knows when the call was issued.
  void _rememberToolStarts(Map message) {
    final content = message['content'];
    if (content is! List) return;
    for (final block in content.whereType<Map>()) {
      if (block['type'] == 'toolCall') {
        _toolStart(block['id'], message['timestamp']);
      }
    }
  }

  @override
  void publish() {
    _state.value = ChatTranscriptSnapshot(
      family: 'pi',
      sessionId: _session,
      rows: [..._rows, ..._partial.values],
      busy: _busy,
      controls: ChatControls(
        efforts: _levels,
        effort: _level,
        totalTokens: _tokens,
        contextPercent: _percent,
        files: true,
        images: supportsImages,
        ready: _ready && !_messagesPending,
        failed: failed,
        remote: remote,
        model: _model,
        models: _models.keys.toList(),
        commands: _commands,
        dialog: _dialogs.values.firstOrNull,
        turnOutcome: _turnOutcome,
        sideTicket: sideTicket,
        outboxSupported: true,
        outbox: _outbox.items,
        outboxPaused: _outbox.paused,
        outboxSending: _outbox.sending || _stopping,
        outboxRevision: _outbox.revision,
        piPhase: idle?.sleeping == true
            ? 'sleeping'
            : _activity ?? (_startWatch != null ? 'starting' : null),
        pendingSteers: _pendingSteers,
        pendingFollowUps: _pendingFollowUps,
        workflow: _toolProgress.workflow,
        error: _error,
      ),
    );
  }

  @override
  void onDisconnect() {
    _sideTicket = null;
    if (_busy) _turnOutcome = 'unconfirmed';
    for (final check in _idleChecks.values) {
      check.complete(null);
    }
    _idleChecks.clear();
    _outbox.disconnect();
    _stopping = false;
    for (final request in _stopRequests.values) {
      request.complete(false);
    }
    _stopRequests.clear();
    _clearWatch();
    _ready = _busy = _actorBusy = false;
    _messagesPending = _compacting = _autoRetry = false;
    _pendingSteers = _pendingFollowUps = 0;
    _activity = null;
    _toolProgress.finish();
    // A dead process can never finish its tasks: finished subagents stay as
    // frozen history, the rest is dropped with the live controls.
    _archiveTurnWorkflow();
    _toolProgress.clear();
    _interruptRunningTools();
    _starting = null;
    for (final (receipt, timer) in _receipts.values) {
      timer.cancel();
      receipt?.complete(false);
    }
    _receipts.clear();
    _optimistic.clear();
    _requests.clear();
    _partial.clear();
    _toolStarted.clear();
    _dialogs.clear();
    for (final t in _timeouts.values) {
      t.cancel();
    }
    _timeouts.clear();
  }

  @override
  void dispose() {
    if (_disposedResources) return;
    _disposedResources = true;
    idle?.dispose();
    super.dispose();
    _state.dispose();
  }

  bool _disposedResources = false;
}
