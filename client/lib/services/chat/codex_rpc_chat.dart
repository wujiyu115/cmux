import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'chat_transcript_row.dart';
import 'tool_interruption.dart';
import 'codex_interaction.dart';
import 'codex_turn_items.dart';
import 'codex_workflow.dart';
import 'rpc_chat.dart';

/// Codex app-server v2 over stdio. A new pane always starts a new thread.
/// The server retains the user's configured sandbox and approval policy.
class CodexRpcChat extends RpcChat {
  CodexRpcChat({
    required super.target,
    required super.directory,
    ChatSpawn? spawn,
    this.resumeId,
  }) : super(spawn: spawn ?? NativeChatCommand.codex.spawn);

  final _state = ValueNotifier(
    const ChatTranscriptSnapshot(family: 'codex', controls: ChatControls()),
  );
  @override
  ValueListenable<ChatTranscriptSnapshot> get transcript => _state;
  final String? resumeId;
  var _items = CodexTurnItems();
  final _workflow = CodexWorkflow();
  bool _ready = false;
  String? get _resume => _thread ?? resumeId;
  final _requests = <int, String>{};
  final _levels = <String, List<String>>{};
  final _defaults = <String, String?>{};
  String? _effort;
  int? _tokens, _percent;
  final _models = <String>{};
  final _pages = <String>{};
  final _interactions = <Object, CodexInteraction>{};

  /// Tool outcomes the app-server reported per item, keyed by row id. Codex
  /// only exposes a failure when the item carries one; otherwise the row stays
  /// optimistic.
  final _failures = <String, bool>{};
  final _interruptions = <String, bool>{};
  final _durations = <String, int>{};
  int _seq = 0;
  String? _thread, _turn, _model, _error;
  bool _busy = false, _stopPending = false;

  void _request(String method, Map<String, Object?> params) {
    final id = ++_seq;
    _requests[id] = method;
    write({'id': id, 'method': method, 'params': params});
  }

  @override
  void initialize() => _request('initialize', {
    'clientInfo': {
      'name': 'teampilot',
      'title': 'TeamPilot',
      'version': '1.0.0',
    },
    'capabilities': {'experimentalApi': false},
  });

  @override
  bool act(String action, String value, {String? requestId}) {
    if (!connected || !_ready || _thread == null) return false;
    switch (action) {
      case 'send':
        if (_busy || value.trim().isEmpty) return false;
        _busy = true;
        _error = null;
        // Keep exactly one copy in the live controls until the next prompt.
        if (_workflow.turn case final previous?) {
          _items.archiveWorkflow(previous, _workflow.endTurn());
        }
        _workflow.clear();
        if (images.isEmpty && value.trim() == '/compact') {
          _request('thread/compact/start', {'threadId': _thread});
          break;
        }
        if (images.isEmpty && value.trim() == '/review') {
          _request('review/start', {
            'threadId': _thread,
            'target': {'type': 'uncommittedChanges'},
            'delivery': 'inline',
          });
          break;
        }
        _request('turn/start', {
          'threadId': _thread,
          if (_model != null) 'model': _model,
          if (_effort != null && (_levels[_model]?.contains(_effort) ?? false))
            'effort': _effort,
          'input': [
            for (final file in images)
              {'type': 'image', 'url': 'data:${file.mime};base64,${file.data}'},
            {'type': 'text', 'text': value, 'text_elements': <Object>[]},
          ],
        });
      case 'stop':
        if (!_busy || _stopPending) return false;
        _stopPending = true;
        if (_turn != null) _interrupt();
      case 'model':
        if (_busy || !_models.contains(value)) return false;
        _model = value;
        _effort = _defaults[value];
        _percent = null;
      case 'effort':
        if (_busy || !(_levels[_model]?.contains(value) ?? false)) return false;
        _effort = value;
      case 'answer':
      case 'cancel':
        final first = _interactions.entries.firstOrNull;
        if (first == null ||
            !first.value.answer(requestId, value, cancel: action == 'cancel')) {
          return false;
        }
        if (first.value.result case final result?) {
          _interactions.remove(first.key);
          write({'id': first.key, 'result': result});
        }
      default:
        return false;
    }
    refresh();
    return !failed;
  }

  void _interrupt() =>
      _request('turn/interrupt', {'threadId': _thread, 'turnId': _turn});

  void _bindTurn(Object? id) {
    if (!_busy || _turn != null || id is! String || id.isEmpty) return;
    _turn = id;
    if (_stopPending) _interrupt();
  }

  void _trackItem(String turn, Map? item) {
    final id = item?['id'];
    if (item == null || id is! String || id.isEmpty) return;
    final rowId = jsonEncode([turn, id]);
    if (_itemFailed(item)) _failures[rowId] = true;
    if (toolWasInterrupted(item)) _interruptions[rowId] = true;
    final duration = ChatTranscriptRow.normalizeDurationMs(
      item['durationMs'] ?? item['duration_ms'],
    );
    if (duration != null) _durations[rowId] = duration;
  }

  bool _itemFailed(Map item) {
    final status = item['status'];
    if (status == 'failed' || status == 'declined') return true;
    final exit = item['exitCode'];
    if (exit is num && exit != 0) return true;
    final error = item['error'];
    if (error is Map) return error.isNotEmpty;
    if (error is String) return error.isNotEmpty;
    return error == true;
  }

  void _finish() {
    final current = _turn;
    if (current != null) {
      // A tool still running when its turn completes, aborts or disconnects
      // never reported a result. Finished failed/successful rows stay put.
      for (final row in _items.rows) {
        if (!row.running || row.kind != ChatTranscriptRowKind.tool) continue;
        if (_failures[row.id] == true) continue;
        final decoded = jsonDecode(row.id);
        if (decoded is List && decoded.isNotEmpty && decoded.first == current) {
          _interruptions[row.id] = true;
        }
      }
      _items.finish(current);
      _workflow.endTurn();
    }
    _turn = null;
    _busy = _stopPending = false;
    _interactions.clear();
    // A late start/interrupt reply must never affect the next turn.
    _requests.removeWhere(
      (_, method) =>
          method.startsWith('turn/') ||
          method == 'review/start' ||
          method == 'thread/compact/start',
    );
  }

  @override
  void onRecord(Map<String, Object?> event) {
    final method = event['method'];
    final id = event['id'];
    if (method == null) {
      final pending = _requests.remove(id);
      if (pending == null) return;
      _response(pending, event);
    } else if (method is String) {
      final params = event['params'] as Map? ?? const {};
      if (id is String || id is int) {
        _serverRequest(id!, method, params);
      } else {
        if (_thread == null || params['threadId'] != _thread) return;
        if (method == 'thread/tokenUsage/updated') {
          final usage = params['tokenUsage'] as Map;
          _tokens = (usage['total'] as Map?)?['totalTokens'] as int?;
          final used = (usage['last'] as Map?)?['totalTokens'];
          final max = usage['modelContextWindow'];
          _percent = used is int && max is int && max > 0
              ? (100 * used / max).round()
              : null;
        } else if (method == 'serverRequest/resolved') {
          _interactions.remove(params['requestId']);
        } else if (method == 'turn/started') {
          _bindTurn((params['turn'] as Map?)?['id']);
        } else if (method == 'turn/completed') {
          final turn = params['turn'] as Map?;
          if (_turn == null || turn?['id'] != _turn) return;
          _error = (turn?['error'] as Map?)?['message'] as String?;
          _finish();
        } else {
          final turn = _turn;
          if (turn == null || params['turnId'] != turn) return;
          switch (method) {
            case 'item/started':
            case 'item/completed':
              final item = params['item'] as Map?;
              _items.update(
                turn,
                params['item'] as Map,
                completed: method == 'item/completed',
              );
              _trackItem(turn, item);
              _workflow.onItem(turn, item);
            case 'error':
              _error = (params['error'] as Map?)?['message'] as String?;
            case 'item/agentMessage/delta':
            case 'item/plan/delta':
            case 'item/reasoning/summaryTextDelta':
            case 'item/commandExecution/outputDelta':
            case 'item/fileChange/outputDelta':
              _items.delta(turn, method, params);
              refresh(streaming: true);
              return;
            default:
              return;
          }
        }
      }
    } else {
      return;
    }
    refresh();
  }

  void _response(String method, Map event) {
    final result = event['result'];
    if (result is! Map || event['error'] != null) {
      _error = (event['error'] as Map?)?['message'] as String?;
      switch (method) {
        case 'initialize':
        case 'thread/start':
        case 'thread/resume':
          fail();
        case 'thread/compact/start':
        case 'review/start':
        case 'turn/start':
          _finish();
        case 'turn/interrupt':
          _stopPending = false;
      }
      return;
    }
    switch (method) {
      case 'initialize':
        write({'method': 'initialized', 'params': <String, Object?>{}});
        if (_resume == null) {
          _request('thread/start', {'cwd': directory});
        } else {
          _request('thread/resume', {'threadId': _resume, 'cwd': directory});
        }
        _request('model/list', {});
      case 'thread/start':
      case 'thread/resume':
        final thread = result['thread'] as Map?;
        final id = thread?['id'];
        if (id is! String || id.isEmpty || (_resume != null && id != _resume)) {
          return fail();
        }
        if (_resume != null) {
          _items = CodexTurnItems();
          _workflow.clear();
          String? replayedTurn;
          var replayedActive = false;
          for (final turn
              in (thread?['turns'] as List? ?? const []).whereType<Map>()) {
            final key = turn['id'];
            if (key is! String) continue;
            // The previous replayed turn is history now: settle it onto its own
            // last row before the next turn replaces the live view.
            if (replayedTurn != null) {
              _items.archiveWorkflow(replayedTurn, _workflow.endTurn());
            }
            final active = turn['status'] == 'inProgress';
            replayedTurn = key;
            replayedActive = active;
            _workflow.beginTurn(key);
            for (final item
                in (turn['items'] as List? ?? const []).whereType<Map>()) {
              _items.update(
                key,
                item,
                completed: !active || item['status'] != 'inProgress',
              );
              _trackItem(key, item);
              _workflow.onItem(key, item);
            }
            if (active) {
              _busy = true;
              _turn = key;
            }
          }
          if (replayedTurn != null && !replayedActive) _workflow.endTurn();
        }
        _thread = id;
        _ready = true;
        _model = result['model'] as String?;
        _effort = result['reasoningEffort'] as String? ?? _defaults[_model];
        handshakeComplete();
      case 'model/list':
        for (final m
            in (result['data'] as List? ?? const []).whereType<Map>()) {
          final name = m['model'] ?? m['id'];
          if (name is String && name.isNotEmpty && m['hidden'] != true) {
            _models.add(name);
            _defaults[name] = m['defaultReasoningEffort'] as String?;
            _levels[name] =
                (m['supportedReasoningEfforts'] as List? ?? const [])
                    .whereType<Map>()
                    .map((e) => e['reasoningEffort'])
                    .whereType<String>()
                    .toList();
            if (name == _model) _effort ??= _defaults[name];
          }
        }
        final next = result['nextCursor'];
        if (next is String && next.isNotEmpty && _pages.add(next)) {
          _request('model/list', {'cursor': next});
        }
      case 'review/start':
      case 'turn/start':
        _bindTurn((result['turn'] as Map?)?['id']);
        if (_turn == null) fail();
    }
  }

  void _serverRequest(Object id, String method, Map params) {
    if (_interactions.containsKey(id)) return;
    final turn = _turn;
    final active =
        turn != null &&
        params['threadId'] == _thread &&
        params['turnId'] == turn;
    final token = '$_thread-$turn-${++_seq}';
    if (method == 'item/tool/requestUserInput') {
      final questions = active
          ? CodexInteraction.questions(token, params['questions'])
          : null;
      if (questions == null) {
        write({
          'id': id,
          'result': {'answers': <String, Object?>{}},
        });
      } else {
        _interactions[id] = questions;
      }
      return;
    }
    final command = method == 'item/commandExecution/requestApproval';
    final files = method == 'item/fileChange/requestApproval';
    if (!command && !files) {
      write({
        'id': id,
        'error': {'code': -32601, 'message': 'Unsupported client method'},
      });
      return;
    }
    final item = active ? _items.find(turn, params['itemId']) : null;
    final detail = command ? params['command'] ?? item?.detail : item?.detail;
    if (!active ||
        detail is! String ||
        detail.trim().isEmpty ||
        params['grantRoot'] != null ||
        (command && (params['kind'] ?? 'command') != 'command')) {
      write({
        'id': id,
        'result': {'decision': 'decline'},
      });
      return;
    }
    // The UI token is unique even if the server reuses an old numeric ID.
    _interactions[id] = CodexInteraction.approval({
      'id': token,
      'method': 'confirm',
      'approval': command ? 'command' : 'files',
      'title': detail,
      'message': [
        if (files) item?.text,
        params['cwd'] ?? directory,
        params['networkApprovalContext'],
        params['reason'],
      ].whereType<Object>().join('\n'),
    });
  }

  @override
  void publish() {
    _state.value = ChatTranscriptSnapshot(
      family: 'codex',
      sessionId: _thread,
      rows: [
        for (final row in _items.rows)
          if (_failures[row.id] == true ||
              _interruptions[row.id] == true ||
              _durations[row.id] != null)
            row.copyWith(
              failed: _failures[row.id] == true,
              interrupted: _interruptions[row.id] == true,
              durationMs: _durations[row.id],
            )
          else
            row,
      ],
      busy: _busy,
      controls: ChatControls(
        totalTokens: _tokens,
        contextPercent: _percent,
        effort: _effort,
        efforts: _levels[_model] ?? const [],
        files: true,
        images: supportsImages,
        ready: _ready,
        remote: remote,
        failed: failed,
        commands: const ['/review', '/compact'],
        model: _model,
        models: _models.toList(),
        dialog: _interactions.values.firstOrNull?.current,
        error: _error,
        workflow: _workflow.snapshot,
      ),
    );
  }

  @override
  void onDisconnect() {
    _ready = false;
    _finish();
    _requests.clear();
    _pages.clear();
  }

  @override
  void dispose() {
    super.dispose();
    _state.dispose();
  }
}
