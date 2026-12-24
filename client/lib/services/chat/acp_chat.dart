import 'dart:convert';

import 'chat_transcript_row.dart';
import 'rpc_chat.dart';
import 'streaming_agent_chat.dart';

/// Agent Client Protocol v1 over stdio. Neither file access nor terminal
/// execution is delegated to this client. The CLI owns its own workspace.
class AcpChat extends StreamingAgentChat {
  AcpChat({
    required NativeChatCommand command,
    required super.directory,
    required super.target,
    ChatSpawn? spawn,
  }) : assert(
         command == NativeChatCommand.opencode ||
             command == NativeChatCommand.omp,
       ),
       super(
         command == NativeChatCommand.omp ? 'ohMyPi' : 'opencode',
         spawn: spawn ?? command.spawn,
       );
  @override
  bool supportsImages = false;
  final _sent = <int, String>{};
  String? _modelConfig, _selection;
  String? _textKey;
  void _request(String method, Map<String, Object?> params) {
    _sent[++sequence] = method;
    write({
      'jsonrpc': '2.0',
      'method': method,
      'id': sequence,
      'params': params,
    });
  }

  @override
  void initialize() => _request('initialize', {
    'protocolVersion': 1,
    'clientCapabilities': <String, Object?>{},
    'clientInfo': {'name': 'teampilot', 'version': '1.0.0'},
  });
  @override
  void send(String text) {
    _textKey = null;
    _request('session/prompt', {
      'sessionId': session,
      'prompt': [
        for (final file in images)
          {'type': 'image', 'data': file.data, 'mimeType': file.mime},
        {'type': 'text', 'text': text},
      ],
    });
  }

  @override
  void stop() => write({
    'jsonrpc': '2.0',
    'method': 'session/cancel',
    'params': {'sessionId': session},
  });
  @override
  void select(String model) {
    _selection = model;
    ready = false;
    if (_modelConfig == null) {
      _request('session/set_model', {'sessionId': session, 'modelId': model});
    } else {
      _request('session/set_config_option', {
        'sessionId': session,
        'configId': _modelConfig,
        'value': model,
      });
    }
  }

  Iterable<Map> _maps(Object? list) =>
      list is List ? list.whereType<Map>() : const [];
  void _config(Map data) {
    if (data['models'] case final Map catalog) {
      model = catalog['currentModelId'] as String?;
      models
        ..clear()
        ..addAll(
          _maps(
            catalog['availableModels'],
          ).map((m) => m['modelId']).whereType<String>(),
        );
    }
    for (final config in _maps(data['configOptions'])) {
      if (config['category'] != 'model' && config['id'] != 'model') continue;
      _modelConfig = config['id'] as String;
      model = config['currentValue'] as String?;
      models.clear();
      for (final opt in _maps(config['options'])) {
        if (opt['value'] case final String value) models.add(value);
        models.addAll(
          _maps(opt['options']).map((m) => m['value']).whereType<String>(),
        );
      }
    }
  }

  void _result(Map record) {
    final method = _sent.remove(record['id']);
    if (method == null) return;
    final data = record['result'];
    if (data is! Map) {
      error = (record['error'] as Map?)?['message']?.toString();
      if (method == 'initialize' ||
          method == 'session/new' ||
          method == 'session/load') {
        return fail();
      }
      if (method == 'session/prompt') finish();
      ready = true;
      return;
    }
    switch (method) {
      case 'initialize':
        if (data['protocolVersion'] != 1) return fail();
        supportsImages =
            ((data['agentCapabilities'] as Map?)?['promptCapabilities']
                as Map?)?['image'] ==
            true;
        if (session != null &&
            (data['agentCapabilities'] as Map?)?['loadSession'] != true) {
          return fail();
        }
        _request(session == null ? 'session/new' : 'session/load', {
          if (session != null) 'sessionId': session,
          'cwd': directory,
          'mcpServers': <Object>[],
        });
      case 'session/load':
        if (data['sessionId'] != null && data['sessionId'] != session) {
          return fail();
        }
        _config(data);
        handshakeComplete();
        ready = true;
      case 'session/new':
        final sid = data['sessionId'];
        if (sid is! String || sid.isEmpty) return fail();
        session = sid;
        _config(data);
        handshakeComplete();
        ready = true;
      case 'session/set_model':
      case 'session/set_config_option':
        model = _selection;
        _config(data);
        ready = true;
      case 'session/prompt':
        finish();
    }
  }

  @override
  void onDisconnect() {
    _sent.clear();
    _textKey = null;
    super.onDisconnect();
  }

  void _permission(Object id, Map p) {
    final options = _maps(p['options']);
    final tool = p['toolCall'] as Map?;
    final allow = options
        .where((o) => o['kind'] == 'allow_once')
        .firstOrNull?['optionId'];
    final reject = options
        .where((o) => o['kind'] == 'reject_once')
        .firstOrNull?['optionId'];
    void answer(bool grant) {
      final option = grant ? allow : reject;
      write({
        'jsonrpc': '2.0',
        'id': id,
        'result': {
          'outcome': option is String
              ? {'outcome': 'selected', 'optionId': option}
              : {'outcome': 'cancelled'},
        },
      });
    }

    if (session == null ||
        p['sessionId'] != session ||
        allow is! String ||
        tool == null) {
      answer(false);
      return;
    }
    ask(
      id,
      tool['title']?.toString() ?? tool['toolCallId'].toString(),
      jsonEncode(tool['rawInput'] ?? tool),
      answer,
    );
  }

  void _update(Map data) {
    final kind = data['sessionUpdate'];
    switch (kind) {
      case 'agent_message_chunk':
        if (!busy) return;
        final content = data['content'] as Map;
        if (content['type'] == 'text') {
          append(
            _textKey ??= 'acp-${++sequence}',
            ChatTranscriptRowKind.assistant,
            content['text'] as String,
          );
        }
      case 'tool_call':
      case 'tool_call_update':
        if (!busy) return;
        _textKey = null;
        final key = 'tool-${data['toolCallId']}';
        final old = rows[key];
        final text = _maps(data['content'])
            .map((c) => c['content'])
            .whereType<Map>()
            .map((c) => c['text'])
            .whereType<String>()
            .join('\n');
        final output = text.isEmpty
            ? data['rawOutput']?.toString() ?? old?.text ?? ''
            : text;
        rows[key] = ChatTranscriptRow(
          id: key,
          kind: ChatTranscriptRowKind.tool,
          toolName:
              data['title'] as String? ??
              old?.toolName ??
              data['kind']?.toString() ??
              'tool',
          detail: old?.detail ?? '',
          text: output.length > 4000 ? '${output.substring(0, 4000)}…' : output,
          running: !const ['completed', 'failed'].contains(data['status']),
        );
      case 'available_commands_update':
        commands
          ..clear()
          ..addAll(
            _maps(
              data['availableCommands'],
            ).map((c) => c['name']).whereType<String>().map((name) => '/$name'),
          );
      case 'config_option_update':
        _config(data);
    }
  }

  @override
  void onRecord(Map<String, Object?> event) {
    final method = event['method'];
    final id = event['id'];
    final params = event['params'] as Map? ?? const {};
    if (method == null) {
      _result(event);
    } else if (id != null) {
      if (method == 'session/request_permission') {
        _permission(id, params);
      } else {
        write({
          'jsonrpc': '2.0',
          'id': id,
          'error': {'code': -32601, 'message': 'Unsupported client method'},
        });
      }
    } else if (method == 'session/update' &&
        params['sessionId'] == session &&
        session != null) {
      final data = params['update'] as Map;
      _update(data);
      if (data['sessionUpdate'] == 'agent_message_chunk') {
        return refresh(streaming: true);
      }
    } else {
      return;
    }
    refresh();
  }
}
