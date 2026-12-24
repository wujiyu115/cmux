import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/pi_rpc_chat.dart';
import 'package:teampilot/services/terminal/workspace_terminal_session_ops.dart';

class _Child extends Mock implements Process {}

class _Input extends Mock implements IOSink {}

void main() {
  late PiRpcChat chat;
  late StreamController<List<int>> events;
  late List<Map<String, dynamic>> calls;
  late _Input input;
  void emit(Map<String, Object?> event) =>
      events.add(utf8.encode('${jsonEncode(event)}\n'));
  void reply(String command, Map<String, Object?> data) => emit({
    'type': 'response',
    'id': calls.lastWhere((r) => r['type'] == command)['id'],
    'command': command,
    'success': true,
    'data': data,
  });
  setUp(() async {
    events = StreamController(sync: true);
    calls = [];
    input = _Input();
    final child = _Child();
    when(() => child.stdout).thenAnswer((_) => events.stream);
    when(() => child.stderr).thenAnswer((_) => const Stream.empty());
    when(() => child.stdin).thenReturn(input);
    when(() => child.exitCode).thenAnswer((_) async => 0);
    when(() => input.done).thenAnswer((_) async {});
    when(() => input.close()).thenAnswer((_) async {});
    when(() => input.add(any())).thenAnswer((call) {
      calls.add(
        jsonDecode(utf8.decode(call.positionalArguments.first as List<int>))
            as Map<String, dynamic>,
      );
    });
    chat = PiRpcChat(
      target: RuntimeTarget.local(),
      directory: '/app',
      spawn: (_, _) async => child,
    );
    await chat.start();
  });
  tearDown(() async {
    chat.dispose();
    await events.close();
  });
  test('only the explicit native option skips PTY launch', () {
    expect(
      chatAgentLaunchLine(mode: PaneMode.chat, command: 'pi --mode rpc'),
      isNull,
    );
    expect(chatAgentLaunchLine(mode: PaneMode.chat, command: 'pi'), 'pi\r');
    expect(chatAgentLaunchLine(mode: PaneMode.terminal, command: 'pi'), isNull);
  });
  test('image-only batch sends one Pi prompt with both images', () {
    reply('get_state', {'sessionId': 's'});
    final files = [
      for (final name in ['a', 'b'])
        ChatAttachment.parse(name, ascii.encode('GIF89a$name')),
    ];
    expect(
      chat.dispatch('attach', ChatAttachment.encodeAll('', files)),
      isTrue,
    );
    expect(calls.last['message'], '[a] [b]');
    expect(
      (calls.last['images'] as List).map((item) => item['data']),
      files.map((f) => f.data),
    );
  });
  test('startup response IDs, advertised models, commands, and abort', () {
    expect(chat.act('send', 'before ready'), isFalse);
    reply('get_commands', {
      'commands': [
        {'name': 'review'},
      ],
    });
    reply('get_available_models', {
      'models': [
        {'provider': 'local', 'id': 'a/b'},
      ],
    });
    reply('get_state', {'sessionId': 'session'});
    final controls = chat.transcript.value.controls!;
    expect(controls.commands, ['/review']);
    expect(controls.models, ['local/a/b']);
    expect(ChatControls.fromJson(controls.toJson()).models, controls.models);
    expect(chat.act('model', 'invalid'), isFalse);
    expect(chat.act('model', 'local/a/b'), isTrue);
    expect(calls.last['modelId'], 'a/b');
    reply('set_model', {'provider': 'local', 'id': 'a/b'});
    expect(chat.transcript.value.controls!.model, 'local/a/b');
    expect(chat.act('send', 'one\ntwo'), isTrue);
    expect(calls.last['message'], 'one\ntwo');
    expect(chat.act('send', 'repeat'), isFalse);
    expect(chat.act('stop', ''), isTrue);
    expect(calls.last['type'], 'abort');
    emit({'type': 'agent_settled'});
    expect(chat.transcript.value.busy, isFalse);
  });
  test('partial UTF8 JSONL streams and final messages replace deltas', () async {
    reply('get_state', {});
    emit({'type': 'agent_start'});
    emit({
      'type': 'message_end',
      'message': {'role': 'user', 'content': 'hello'},
    });
    final data = utf8.encode(
      '${jsonEncode({
        'type': 'message_update',
        'assistantMessageEvent': {'type': 'text_delta', 'contentIndex': 0, 'delta': '你'},
      })}\r\n',
    );
    events.add(data.sublist(0, data.length - 6));
    events.add(data.sublist(data.length - 6));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(chat.transcript.value.rows.last.text, '你');
    emit({
      'type': 'message_end',
      'message': {
        'role': 'assistant',
        'content': [
          {'type': 'text', 'text': '你好'},
          {'type': 'toolCall', 'name': 'read', 'id': 'x', 'arguments': {}},
        ],
      },
    });
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'x',
      'result': {
        'content': [
          {'text': 'done'},
        ],
      },
    });
    expect(chat.transcript.value.rows.map((row) => row.text), [
      'hello',
      '你好',
      'done',
    ]);
    expect(chat.transcript.value.rows.last.running, isFalse);
  });
  test(
    'decisions are tied to the current request and never default to allow',
    () {
      reply('get_state', {});
      emit({
        'type': 'extension_ui_request',
        'method': 'confirm',
        'id': 'a',
        'title': 'Proceed?',
      });
      emit({
        'type': 'extension_ui_request',
        'method': 'select',
        'id': 'b',
        'options': ['A', 'B'],
      });
      expect(chat.act('answer', 'true', requestId: 'b'), isFalse);
      expect(chat.act('answer', 'false', requestId: 'a'), isTrue);
      expect(calls.last['confirmed'], false);
      expect(chat.act('answer', 'true', requestId: 'a'), isFalse);
      expect(chat.act('answer', 'unknown', requestId: 'b'), isFalse);
      expect(chat.act('answer', 'A', requestId: 'b'), isTrue);
      expect(calls.last['value'], 'A');
      expect(chat.transcript.value.controls!.dialog, isNull);
    },
  );
  test('an exited agent cannot receive further prompts', () async {
    reply('get_state', {});
    await events.close();
    expect(chat.transcript.value.controls!.failed, isTrue);
    expect(chat.act('send', 'hello'), isFalse);
  });
}
