import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/runtime_target.dart';
import '../host/host_wsl_argv.dart';
import 'chat_transcript_parser.dart';
import 'chat_transcript_row.dart';

/// Explicit opt-in. JSONL needs clean pipes, so never write RPC records or
/// prompts to an interactive shell, even when startup fails.
class PiRpcChat {
  PiRpcChat({
    required this.target,
    required this.directory,
    this.spawn = _spawn,
  });

  static bool matches(String command) => command.trim() == 'pi --mode rpc';
  final RuntimeTarget target;
  final String directory;
  final Future<Process> Function(RuntimeTarget, String) spawn;
  static Future<Process> _spawn(RuntimeTarget target, String cwd) {
    if (cwd.trim().isEmpty) throw StateError('Missing cwd');
    return switch (target.kind) {
      RuntimeKind.local => Process.start('pi', const [
        '--mode',
        'rpc',
      ], workingDirectory: cwd),
      RuntimeKind.wsl => Process.start(
        'wsl.exe',
        HostWslArgv.processInvocation(
          distro: target.wslDistro,
          workingDirectory: cwd,
          executable: 'bash',
          arguments: const ['-lc', 'exec pi --mode rpc'],
        ),
      ),
      RuntimeKind.ssh => throw UnsupportedError('SSH'),
    };
  }

  final _state = ValueNotifier(
    const ChatTranscriptSnapshot(family: 'pi', controls: ChatControls()),
  );
  ValueListenable<ChatTranscriptSnapshot> get transcript => _state;
  final _rows = <ChatTranscriptRow>[];
  final _partial = <int, ChatTranscriptRow>{};
  final _dialogs = <String, Map<String, Object?>>{};
  final _timeouts = <String, Timer>{};
  final _models = <String, (String, String)>{};
  final _requests = <String, String>{};
  List<String> _commands = const [];
  String? _model, _session, _error;
  bool _ready = false, _failed = false, _busy = false, _disposed = false;
  int _seq = 0, _message = 0;
  Timer? _startup, _frame;
  Process? _process;

  Future<void> start() async {
    if (_disposed || _startup != null || _process != null) return;
    _startup = Timer(const Duration(seconds: 30), _fail);
    try {
      final child = await spawn(target, directory);
      if (_disposed || _failed) {
        child.kill();
        return;
      }
      _process = child;
      unawaited(child.stderr.drain<void>().catchError((Object _) {}));
      unawaited(child.stdin.done.catchError((Object _) => _fail()));
      child.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (_disposed || _failed) return;
              try {
                final record = jsonDecode(line);
                if (record is Map<String, Object?>) _event(record);
              } on FormatException {
                // An extension may print non-protocol diagnostics on startup.
              } on TypeError {
                // Ignore records from incompatible extension versions.
              }
            },
            onError: (Object _) => _fail(),
            onDone: _fail,
          );
      _request('get_state');
      _request('get_available_models');
      _request('get_commands');
    } on Object {
      _fail();
    }
  }

  void _request(String type, [Map<String, Object?> fields = const {}]) {
    final id = 'tp-${++_seq}';
    _requests[id] = type;
    _write({'type': type, 'id': id, ...fields});
  }

  void _write(Map<String, Object?> data) {
    try {
      _process!.stdin.add(utf8.encode('${jsonEncode(data)}\n'));
    } on Object {
      _fail();
    }
  }

  bool act(String action, String value, {String? requestId}) {
    if (_disposed || _failed || _process == null) return false;
    if (!_ready && action != 'answer' && action != 'cancel') return false;
    switch (action) {
      case 'send':
        if (_busy || value.trim().isEmpty || _dialogs.isNotEmpty) return false;
        _busy = true;
        _error = null;
        _request('prompt', {'message': value});
      case 'stop':
        if (!_busy) return false;
        _request('abort');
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
        _write(reply);
      default:
        return false;
    }
    _publish();
    return !_failed;
  }

  void _event(Map<String, Object?> event) {
    switch (event['type']) {
      case 'response':
        final command = _requests.remove(event['id']);
        if (command == null || command != event['command']) return;
        if (event['success'] != true) {
          if (command == 'get_state') return _fail();
          if (command == 'prompt') _busy = false;
          _error = event['error'] as String?;
          break;
        }
        final data = event['data'] as Map? ?? const {};
        switch (command) {
          case 'get_state':
            _startup?.cancel();
            _ready = true;
            _session = data['sessionId'] as String?;
            _model = _modelLabel(data['model']);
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
              _publish();
            });
          }
        }
      case 'agent_start':
        _busy = true;
      case 'message_update':
        _delta(event['assistantMessageEvent'] as Map);
        _frame ??= Timer(const Duration(milliseconds: 32), _publish);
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
        _busy = false;
        _partial.clear();
      default:
        return;
    }
    _publish();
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

  void _publish() {
    _frame?.cancel();
    _frame = null;
    if (_disposed) return;
    _state.value = ChatTranscriptSnapshot(
      family: 'pi',
      sessionId: _session,
      rows: [..._rows, ..._partial.values],
      busy: _busy,
      controls: ChatControls(
        ready: _ready,
        failed: _failed,
        model: _model,
        models: _models.keys.toList(),
        commands: _commands,
        dialog: _dialogs.values.firstOrNull,
        error: _error,
      ),
    );
  }

  void _fail() {
    if (_disposed || _failed) return;
    _failed = true;
    _ready = _busy = false;
    _dialogs.clear();
    _shutdown();
    _publish();
  }

  void _shutdown() {
    _startup?.cancel();
    _frame?.cancel();
    for (final t in _timeouts.values) {
      t.cancel();
    }
    final process = _process;
    _process = null;
    if (process != null) unawaited(_close(process));
  }

  Future<void> _close(Process child) async {
    try {
      await child.stdin.close().timeout(const Duration(seconds: 1));
      await child.exitCode.timeout(const Duration(seconds: 3));
    } on Object {
      child.kill();
    }
  }

  void dispose() {
    _disposed = true;
    _shutdown();
    _state.dispose();
  }
}
