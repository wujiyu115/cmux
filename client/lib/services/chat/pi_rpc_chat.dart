import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'chat_transcript_parser.dart';
import 'chat_transcript_row.dart';
import 'rpc_chat.dart';

class PiRpcChat extends RpcChat {
  PiRpcChat({required super.target, required super.directory, ChatSpawn? spawn})
    : super(spawn: spawn ?? NativeChatCommand.pi.spawn);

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
  List<String> _levels = const [];
  String? _level;
  int? _tokens, _percent;
  List<String> _commands = const [];
  String? _model, _session, _error;
  bool _ready = false, _busy = false;
  int _seq = 0, _message = 0;

  @override
  void initialize() {
    _request('get_state');
    _request('get_available_models');
    _request('get_commands');
  }

  void _request(String type, [Map<String, Object?> fields = const {}]) {
    final id = 'tp-${++_seq}';
    _requests[id] = type;
    write({'type': type, 'id': id, ...fields});
  }

  @override
  bool act(String action, String value, {String? requestId}) {
    if (!connected) return false;
    if (!_ready && action != 'answer' && action != 'cancel') return false;
    switch (action) {
      case 'send':
        if (_busy || value.trim().isEmpty || _dialogs.isNotEmpty) return false;
        _busy = true;
        _error = null;
        _request('prompt', {
          'message': value,
          if (images.isNotEmpty)
            'images': [
              for (final file in images)
                {'type': 'image', 'data': file.data, 'mimeType': file.mime},
            ],
        });
      case 'stop':
        if (!_busy) return false;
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
        final command = _requests.remove(event['id']);
        if (command == null || command != event['command']) return;
        if (event['success'] != true) {
          if (command == 'get_state') return fail();
          if (command == 'prompt') _busy = false;
          _error = event['error'] as String?;
          break;
        }
        final data = event['data'] as Map? ?? const {};
        switch (command) {
          case 'get_state':
            final sid = data['sessionId'] as String?;
            if (!_ready && _session != null && sid != _session) return fail();
            handshakeComplete();
            _ready = true;
            _session = sid;
            _model = _modelLabel(data['model']);
            _level = data['thinkingLevel'] as String?;
            _request('get_available_thinking_levels');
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
            _levels = const [];
            _request('get_state');
            _error = null;
          case 'prompt':
            if (data['disposition'] == 'handled') _busy = false;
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
        _busy = true;
      case 'message_update':
        _delta(event['assistantMessageEvent'] as Map);
        refresh(streaming: true);
        return;
      case 'message_end':
        final message = event['message'] as Map;
        if (message['role'] == 'assistant') {
          _partial.clear();
          if (message['stopReason'] == 'error') {
            _error = message['errorMessage'] as String?;
          }
        }
        if (message['role'] == 'toolResult') {
          _result(message['toolCallId'], message['content']);
        } else {
          _rows.addAll(
            const PiChatTranscriptParser().parse(
              utf8.encode(
                jsonEncode({
                  'type': 'message',
                  'id': 'rpc-${_message++}',
                  'message': message,
                }),
              ),
            ),
          );
        }
      case 'tool_execution_end':
        _result(event['toolCallId'], (event['result'] as Map?)?['content']);
      case 'agent_end':
      case 'agent_settled':
        if (_busy) _request('get_session_stats');
        _busy = false;
        _partial.clear();
      default:
        return;
    }
    refresh();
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

  void _result(Object? id, Object? content) {
    if (id is! String) return;
    final i = _rows.lastIndexWhere((r) => r.id.endsWith('#tool:$id'));
    if (i < 0) return;
    final text = content is List
        ? content
              .whereType<Map>()
              .map((b) => b['text'])
              .whereType<String>()
              .join('\n')
        : '';
    _rows[i] = _rows[i].copyWith(
      running: false,
      text: text.length > 4000 ? '${text.substring(0, 4000)}…' : text,
    );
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
        ready: _ready,
        failed: failed,
        remote: remote,
        model: _model,
        models: _models.keys.toList(),
        commands: _commands,
        dialog: _dialogs.values.firstOrNull,
        error: _error,
      ),
    );
  }

  @override
  void onDisconnect() {
    _ready = _busy = false;
    _requests.clear();
    _partial.clear();
    _dialogs.clear();
    for (final t in _timeouts.values) {
      t.cancel();
    }
  }

  @override
  void dispose() {
    super.dispose();
    _state.dispose();
  }
}
