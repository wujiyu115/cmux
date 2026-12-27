import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/pi_rpc_chat.dart';
import 'package:teampilot/services/chat/pi_side_question.dart';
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
  Future<void> openChat({String? resumeId}) async {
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
      resumeId: resumeId,
      spawn: (_, _) async => child,
    );
    await chat.start();
  }

  setUp(() => openChat());
  tearDown(() async {
    chat.dispose();
    if (!events.isClosed) await events.close();
  });
  test(
    'settled without an assistant reply fails and never advances drafts',
    () {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      emit({'type': 'agent_start'});
      emit({'type': 'agent_settled'});
      expect(chat.transcript.value.controls!.turnOutcome, 'failed');
    },
  );
  test(
    'a clear response after another turn starts cannot abort that turn',
    () async {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      emit({'type': 'agent_start'});
      final stopping = chat.dispatchConfirmed('stopRecover', '');
      emit({'type': 'agent_settled'});
      emit({'type': 'agent_start'});
      reply('clear_queue', {
        'steering': ['queued'],
        'followUp': [],
      });
      await stopping;
      expect(calls.where((r) => r['type'] == 'abort'), isEmpty);
      expect(chat.transcript.value.controls!.outbox, ['queued']);
      expect(chat.transcript.value.busy, isTrue);
    },
  );
  group('side question', () {
    void begin() {
      reply('get_state', {
        'sessionId': 's',
        'messageCount': 0,
        'model': {'provider': 'test', 'id': 'local'},
      });
      emit({'type': 'agent_start'});
    }

    String ticket() => chat.transcript.value.controls!.sideTicket!;
    test(
      'only the last completed reply is shared and the ticket expires',
      () async {
        begin();
        emit({
          'type': 'message_end',
          'message': {
            'role': 'assistant',
            'stopReason': 'stop',
            'content': [
              {'type': 'thinking', 'thinking': 'hidden'},
              {'type': 'text', 'text': '${'a' * 1198}😀example'},
            ],
          },
        });
        emit({'type': 'agent_settled'});
        expect(chat.transcript.value.controls!.sideTicket, isNull);
        emit({'type': 'agent_start'});
        emit({
          'type': 'message_end',
          'message': {
            'role': 'assistant',
            'content': [
              {'type': 'text', 'text': 'in progress'},
            ],
          },
        });
        final original = ticket();
        expect(
          ChatControls.fromJson(
            chat.transcript.value.controls!.toJson(),
          ).sideTicket,
          original,
        );
        await chat.withSideQuestion<bool>(original, (text, valid) async {
          expect(text, '${'a' * 1198}…');
          expect(valid(), isTrue);
          emit({'type': 'agent_settled'});
          emit({'type': 'agent_start'});
          expect(valid(), isFalse);
          return false;
        });
        expect(ticket(), isNot(original));
        expect(
          await chat.withSideQuestion<bool>(original, (_, _) async => true),
          isNull,
        );
      },
    );
    test(
      'rejects stale identity, commands and long input before opening',
      () async {
        begin();
        final token = ticket();
        Future<String?> ask(
          String text, {
          String sid = 's',
          String? stamp,
          bool active = true,
        }) => dispatchPiSideQuestion(
          source: chat,
          sessionId: sid,
          ticket: stamp ?? token,
          question: text,
          active: () => active,
          open: (_) async => fail('unexpected open'),
        );
        for (final text in [
          '',
          '  ',
          ' /compact',
          '!pwd',
          '\u0000',
          'x' * 8001,
        ]) {
          expect(await ask(text), isNull);
        }
        expect(await ask('ok', sid: 'other'), isNull);
        expect(await ask('ok', stamp: 'old'), isNull);
        expect(await ask('ok', active: false), isNull);
        expect(ticket(), token);
      },
    );
    test(
      'losing the subscription while opening never sends to the original',
      () async {
        begin();
        var active = true;
        final original = ticket();
        final result = await dispatchPiSideQuestion(
          source: chat,
          sessionId: 's',
          ticket: original,
          question: 'side',
          active: () => active,
          open: (current) async {
            expect(current(), isTrue);
            active = false;
            expect(current(), isFalse);
            return (id: 'replaced', chat: chat, valid: () => true);
          },
        );
        expect(result, isNull);
        expect(ticket(), isNot(original));
        expect(calls.where((e) => e['type'] == 'prompt'), isEmpty);
      },
    );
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
    reply('get_messages', {'messages': []});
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
    reply('get_messages', {'messages': []});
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
    reply('get_state', {'sessionId': 's'});
    reply('get_messages', {'messages': []});
    reply('get_messages', {'messages': []});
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
      reply('get_state', {'sessionId': 's'});
      reply('get_messages', {'messages': []});
      reply('get_messages', {'messages': []});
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
  test('agent_end keeps busy through retry or queued work until settled', () {
    reply('get_state', {'sessionId': 's'});
    reply('get_messages', {'messages': []});
    expect(chat.act('send', 'first'), isTrue);
    emit({'type': 'agent_start'});
    emit({'type': 'agent_end'});
    expect(chat.transcript.value.busy, isTrue);
    emit({
      'type': 'auto_retry_start',
      'attempt': 1,
      'maxAttempts': 3,
      'errorMessage': '429',
    });
    expect(chat.transcript.value.controls!.piPhase, 'retry');
    expect(chat.transcript.value.controls!.error, '429');
    emit({'type': 'auto_retry_end', 'success': true});
    expect(chat.transcript.value.controls!.error, isNull);
    expect(chat.transcript.value.busy, isTrue);
    expect(chat.act('steer', 'change direction'), isTrue);
    expect(calls.last['type'], 'steer');
    expect(calls.last['message'], 'change direction');
    reply('steer', {'disposition': 'queued'});
    emit({
      'type': 'queue_update',
      'steering': ['change direction'],
      'followUp': [],
    });
    expect(chat.transcript.value.controls!.pendingSteers, 1);
    emit({'type': 'queue_update', 'steering': [], 'followUp': []});
    expect(chat.transcript.value.busy, isTrue);
    emit({'type': 'agent_settled', 'aborted': false});
    expect(chat.transcript.value.busy, isFalse);
  });

  test('a rejected prompt clears busy and keeps a readable error', () {
    reply('get_state', {'sessionId': 's'});
    reply('get_messages', {'messages': []});
    expect(chat.act('send', 'rejected'), isTrue);
    emit({
      'type': 'response',
      'id': calls.lastWhere((r) => r['type'] == 'prompt')['id'],
      'command': 'prompt',
      'success': false,
      'error': 'model unavailable',
    });
    expect(chat.transcript.value.busy, isFalse);
    expect(chat.transcript.value.controls!.error, 'model unavailable');
    expect(chat.act('send', 'retry'), isTrue);
  });

  test(
    'history restores rows and a requested session cannot be replaced',
    () async {
      chat.dispose();
      await events.close();
      await openChat(resumeId: 'exact');
      expect(calls.where((c) => c['type'] == 'get_messages'), isEmpty);
      reply('get_state', {'sessionId': 'exact', 'messageCount': 3});
      expect(chat.transcript.value.controls!.ready, isFalse);
      reply('get_messages', {
        'messages': [
          {'role': 'user', 'content': 'old'},
          {
            'role': 'assistant',
            'content': [
              {
                'type': 'toolCall',
                'id': 'c1',
                'name': 'read',
                'arguments': {'path': 'a'},
              },
            ],
          },
          {
            'role': 'toolResult',
            'toolCallId': 'c1',
            'content': [
              {'type': 'text', 'text': 'contents'},
            ],
          },
        ],
      });
      expect(chat.transcript.value.rows.map((r) => r.text), [
        'old',
        'contents',
      ]);
      expect(chat.transcript.value.rows.last.running, isFalse);
      expect(chat.transcript.value.controls!.ready, isTrue);
      // Force another state read through a model change.
      reply('get_available_models', {
        'models': [
          {'provider': 'p', 'id': 'm'},
        ],
      });
      expect(chat.act('model', 'p/m'), isTrue);
      reply('set_model', {'provider': 'p', 'id': 'm'});
      reply('get_state', {'sessionId': 'wrong'});
      expect(chat.transcript.value.controls!.failed, isTrue);
    },
  );

  test(
    'empty startup skips history and interactive input waits for a matching receipt',
    () async {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      expect(calls.any((c) => c['type'] == 'get_messages'), isFalse);
      final sent = chat.dispatchConfirmed('send', 'probe');
      expect(sent, isA<Future<bool>>());
      final id = calls.last['id'];
      emit({'type': 'response', 'command': 'steer', 'id': id, 'success': true});
      expect(chat.transcript.value.busy, isTrue);
      emit({
        'type': 'response',
        'command': 'prompt',
        'id': id,
        'success': false,
        'error': 'rejected',
      });
      expect(await sent, isFalse);
      expect(chat.transcript.value.busy, isFalse);
      final retry = chat.dispatchConfirmed('send', 'retry');
      reply('prompt', {'disposition': 'started'});
      expect(await retry, isTrue);
      expect(chat.transcript.value.busy, isTrue);
    },
  );

  test(
    'handled inputs cannot stop an independent run or undo authoritative queue counts',
    () async {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      final command = chat.dispatchConfirmed('send', '/extension');
      emit({'type': 'agent_start'});
      reply('prompt', {'disposition': 'handled'});
      expect(await command, isTrue);
      expect(chat.transcript.value.busy, isTrue);
      final queued = chat.dispatchConfirmed('steer', 'direction');
      emit({
        'type': 'queue_update',
        'steering': ['prior'],
        'followUp': [],
      });
      reply('steer', {'disposition': 'handled'});
      expect(await queued, isTrue);
      expect(chat.transcript.value.controls!.pendingSteers, 1);
      final follow = chat.dispatchConfirmed('followUp', 'later');
      emit({
        'type': 'response',
        'id': calls.last['id'],
        'command': 'follow_up',
        'success': false,
        'error': 'denied',
      });
      expect(await follow, isFalse);
      expect(chat.transcript.value.controls!.pendingFollowUps, 0);
      expect(chat.transcript.value.busy, isTrue);
      emit({'type': 'agent_settled'});
      final idleCommand = chat.dispatchConfirmed('send', '/no-op');
      reply('prompt', {'disposition': 'handled'});
      expect(await idleCommand, isTrue);
      expect(chat.transcript.value.busy, isFalse);
    },
  );

  test(
    'late receipt cannot start a settled turn and disconnect releases drafts',
    () async {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      final first = chat.dispatchConfirmed('send', 'alpha');
      emit({'type': 'agent_start'});
      emit({'type': 'agent_settled'});
      reply('prompt', {'disposition': 'started'});
      expect(await first, isTrue);
      expect(chat.transcript.value.busy, isFalse);
      final second = chat.dispatchConfirmed(
        'attach',
        ChatAttachment.encodeAll('image', [
          ChatAttachment.parse('i', ascii.encode('GIF89a1')),
        ]),
      );
      expect(second, isA<Future<bool>>());
      await events.close();
      expect(await second, isFalse);
    },
  );

  test(
    'large history keeps 160 rows, binds tool results and preserves subsequent event order',
    () async {
      reply('get_state', {'sessionId': 's', 'messageCount': 10002});
      final live = Completer<void>();
      chat.transcript.addListener(() {
        if (chat.transcript.value.rows.lastOrNull?.text == 'live' &&
            !live.isCompleted) {
          live.complete();
        }
      });
      reply('get_messages', {
        'messages': [
          for (var i = 0; i < 10000; i++)
            {'role': 'user', 'content': 'message $i'},
          {
            'role': 'assistant',
            'content': [
              {'type': 'toolCall', 'name': 'read', 'id': 't'},
            ],
          },
          {'role': 'toolResult', 'toolCallId': 't', 'content': 'result'},
        ],
      });
      emit({
        'type': 'message_end',
        'message': {'role': 'user', 'content': 'live'},
      });
      await live.future.timeout(const Duration(seconds: 10));
      final rows = chat.transcript.value.rows;
      expect(rows.length, 161);
      expect(rows.first.text, 'message 9841');
      expect(rows[159].text, 'result');
      expect(rows[159].running, isFalse);
      expect(chat.transcript.value.controls!.ready, isTrue);
    },
  );

  test(
    'one idle probe after acceptance, no replay on timeout or late response',
    () async {
      chat.dispose();
      await events.close();
      fakeAsync((clock) {
        unawaited(openChat());
        clock.flushMicrotasks();
        reply('get_state', {'sessionId': 's', 'messageCount': 0});
        expect(chat.act('send', 'a'), isTrue);
        reply('prompt', {'disposition': 'started'});
        expect(chat.transcript.value.controls!.piPhase, 'starting');
        clock.elapse(const Duration(seconds: 5));
        expect(calls.last['type'], 'get_state');
        reply('get_state', {'sessionId': 's', 'isStreaming': false});
        expect(chat.transcript.value.controls!.piPhase, 'unconfirmed');
        expect(chat.transcript.value.busy, isFalse);
        expect(chat.act('send', 'b'), isTrue);
        reply('prompt', {'disposition': 'started'});
        clock.elapse(const Duration(seconds: 5));
        emit({'type': 'agent_start'});
        reply('get_state', {'sessionId': 's', 'isStreaming': false});
        expect(chat.transcript.value.busy, isTrue);
        expect(chat.transcript.value.controls!.piPhase, isNull);
        emit({'type': 'agent_settled'});
        bool? accepted;
        final send = chat.dispatchConfirmed('send', 'c') as Future<bool>;
        unawaited(
          send.then((value) {
            accepted = value;
          }),
        );
        clock.elapse(const Duration(seconds: 9));
        expect(accepted, isFalse);
        reply('prompt', {'disposition': 'started'});
        clock.elapse(const Duration(seconds: 20));
        expect(chat.transcript.value.busy, isFalse);
        expect(calls.where((c) => c['type'] == 'get_state'), hasLength(3));
        expect(calls.where((c) => c['type'] == 'prompt'), hasLength(3));
        unawaited(events.close());
        clock.flushMicrotasks();
      });
    },
  );

  test(
    'stop recovers only confirmed Pi texts and waits for the abort receipt',
    () async {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      emit({'type': 'agent_start'});
      emit({
        'type': 'queue_update',
        'steering': ['already consumed', 'x'],
        'followUp': ['y'],
      });
      final stop = chat.dispatchConfirmed('stopRecover', '');
      expect(calls.last['type'], 'clear_queue');
      expect(await chat.dispatchConfirmed('stopRecover', ''), isFalse);
      reply('clear_queue', {
        'steering': ['x'],
        'followUp': ['y'],
      });
      await Future<void>.delayed(Duration.zero);
      expect(calls.last['type'], 'abort');
      reply('abort', {});
      expect(await stop, isTrue);
      emit({'type': 'agent_settled', 'aborted': true});
      final c = chat.transcript.value.controls!;
      expect(c.outbox, ['x', 'y']);
      expect(c.outboxPaused, isTrue);
      expect(c.turnOutcome, 'cancelled');
      expect(calls.where((c) => c['type'] == 'prompt'), isEmpty);
    },
  );
  test('a rejected clear never aborts the turn', () async {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({'type': 'agent_start'});
    final stop = chat.dispatchConfirmed('stopRecover', '');
    emit({
      'type': 'response',
      'command': 'clear_queue',
      'id': calls.last['id'],
      'success': false,
    });
    expect(await stop, isFalse);
    expect(chat.transcript.value.busy, isTrue);
    expect(calls.any((v) => v['type'] == 'abort'), isFalse);
  });
  test(
    'an error pauses editable drafts and a normal settlement releases exactly one',
    () async {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      emit({'type': 'agent_start'});
      FutureOr<bool> op(String name, [String? text]) => chat.dispatchConfirmed(
        'outbox',
        jsonEncode({
          'op': name,
          'version': chat.transcript.value.controls!.outboxRevision,
          'text': text,
        }),
      );
      expect(await op('add', 'a'), isTrue);
      expect(await op('add', 'b'), isTrue);
      emit({
        'type': 'message_end',
        'message': {
          'role': 'assistant',
          'content': [],
          'stopReason': 'error',
          'errorMessage': '401',
        },
      });
      emit({'type': 'agent_settled'});
      await Future<void>.delayed(Duration.zero);
      expect(chat.transcript.value.controls!.turnOutcome, 'failed');
      expect(chat.transcript.value.controls!.outboxPaused, isTrue);
      expect(calls.any((c) => c['type'] == 'prompt'), isFalse);
      expect(await op('resume'), isTrue);
      expect(calls.last['message'], 'a');
      reply('prompt', {'disposition': 'started'});
      emit({'type': 'agent_start'});
      emit({
        'type': 'extension_ui_request',
        'method': 'notify',
        'message': 'finished a step',
      });
      await Future<void>.delayed(Duration.zero);
      expect(chat.transcript.value.controls!.outbox, ['b']);
      emit({
        'type': 'message_end',
        'message': {
          'role': 'assistant',
          'stopReason': 'stop',
          'content': [
            {'type': 'text', 'text': 'done'},
          ],
        },
      });
      emit({'type': 'agent_end'});
      expect(calls.where((c) => c['type'] == 'prompt'), hasLength(1));
      emit({'type': 'agent_settled'});
      await Future<void>.delayed(Duration.zero);
      expect(calls.last['message'], 'b');
      expect(calls.where((c) => c['type'] == 'prompt'), hasLength(2));
    },
  );

  test('an exited agent cannot receive further prompts', () async {
    reply('get_state', {'sessionId': 's'});
    reply('get_messages', {'messages': []});
    reply('get_messages', {'messages': []});
    await events.close();
    expect(chat.transcript.value.controls!.failed, isTrue);
    expect(chat.act('send', 'hello'), isFalse);
  });

  ChatTranscriptRow toolRow() => chat.transcript.value.rows.singleWhere(
    (r) => r.kind == ChatTranscriptRowKind.tool,
  );

  test('a failing tool_execution_end flags the row and its duration', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({
      'type': 'message_end',
      'message': {
        'role': 'assistant',
        'timestamp': 1763000000000,
        'content': [
          {
            'type': 'toolCall',
            'id': 'x',
            'name': 'bash',
            'arguments': {'command': 'false'},
          },
        ],
      },
    });
    emit({
      'type': 'tool_execution_start',
      'toolCallId': 'x',
      'timestamp': 1763000000000,
    });
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'x',
      'isError': true,
      'timestamp': 1763000002500,
      'result': {
        'content': [
          {'type': 'text', 'text': 'exit 1'},
        ],
      },
    });
    expect(toolRow().failed, isTrue);
    expect(toolRow().running, isFalse);
    expect(toolRow().durationMs, 2500);
    expect(toolRow().text, 'exit 1');
    // A later toolResult cannot clear the failure nor the timing.
    emit({
      'type': 'message_end',
      'message': {
        'role': 'toolResult',
        'toolCallId': 'x',
        'isError': false,
        'timestamp': 1763000005000,
        'content': [
          {'type': 'text', 'text': 'late'},
        ],
      },
    });
    expect(toolRow().failed, isTrue);
    expect(toolRow().durationMs, 2500);
    expect(toolRow().text, 'exit 1');
  });

  test('a toolResult message reports its failure and elapsed time', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({
      'type': 'message_end',
      'message': {
        'role': 'assistant',
        'timestamp': 1763000001000,
        'content': [
          {'type': 'toolCall', 'id': 'y', 'name': 'read', 'arguments': {}},
        ],
      },
    });
    emit({
      'type': 'message_end',
      'message': {
        'role': 'toolResult',
        'toolCallId': 'y',
        'isError': true,
        'timestamp': 1763000004000,
        'content': [
          {'type': 'text', 'text': 'denied'},
        ],
      },
    });
    expect(toolRow().failed, isTrue);
    expect(toolRow().durationMs, 3000);
    expect(toolRow().text, 'denied');
  });

  test('a successful, instant tool stays unflagged with no duration', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({
      'type': 'message_end',
      'message': {
        'role': 'assistant',
        'content': [
          {'type': 'toolCall', 'id': 'z', 'name': 'read', 'arguments': {}},
        ],
      },
    });
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'z',
      'isError': false,
      'result': {
        'content': [
          {'type': 'text', 'text': 'ok'},
        ],
      },
    });
    expect(toolRow().failed, isFalse);
    expect(toolRow().durationMs, isNull);
    expect(toolRow().toJson().containsKey('durationMs'), isFalse);
  });

  void toolCall(String id, {String name = 'bash'}) => emit({
    'type': 'message_end',
    'message': {
      'role': 'assistant',
      'timestamp': 1763000001000,
      'content': [
        {
          'type': 'toolCall',
          'id': id,
          'name': name,
          'arguments': {'command': 'sleep 60'},
        },
      ],
    },
  });

  test('agent_end interrupts a tool whose result never arrived', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({'type': 'agent_start'});
    toolCall('x');
    emit({
      'type': 'tool_execution_start',
      'toolCallId': 'x',
      'toolName': 'bash',
      'timestamp': 1763000001000,
    });
    expect(toolRow().running, isTrue);

    emit({'type': 'agent_end'});
    expect(toolRow().running, isFalse);
    expect(toolRow().interrupted, isTrue);
    expect(toolRow().failed, isFalse);

    // A late result cannot reactivate or relabel the row.
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'x',
      'isError': false,
      'result': {
        'content': [
          {'type': 'text', 'text': 'late'},
        ],
      },
    });
    expect(toolRow().running, isFalse);
    expect(toolRow().interrupted, isTrue);
    expect(toolRow().failed, isFalse);
    expect(toolRow().text, isEmpty);
  });

  test('disconnect leaves no stale running tool row', () async {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({'type': 'agent_start'});
    toolCall('x');
    emit({
      'type': 'tool_execution_start',
      'toolCallId': 'x',
      'toolName': 'bash',
      'timestamp': 1763000001000,
    });
    expect(toolRow().running, isTrue);

    await events.close();
    expect(toolRow().running, isFalse);
    expect(toolRow().interrupted, isTrue);
    expect(toolRow().failed, isFalse);
  });

  test('an explicit abort status in a tool result is an interruption', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({'type': 'agent_start'});
    toolCall('x', name: 'read');
    emit({
      'type': 'message_end',
      'message': {
        'role': 'toolResult',
        'toolCallId': 'x',
        'toolName': 'read',
        'isError': false,
        'details': {'status': 'aborted'},
        'timestamp': 1763000002000,
        'content': [
          {'type': 'text', 'text': 'aborted by user'},
        ],
      },
    });
    expect(toolRow().running, isFalse);
    expect(toolRow().interrupted, isTrue);
    expect(toolRow().failed, isFalse);
    expect(toolRow().durationMs, 1000);

    // The duplicate channel is a no-op.
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'x',
      'isError': false,
      'result': {
        'content': [
          {'type': 'text', 'text': 'ok'},
        ],
      },
    });
    expect(toolRow().interrupted, isTrue);
    expect(toolRow().text, 'aborted by user');
  });

  test('an aborted tool row still fails when the other channel errors', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({'type': 'agent_start'});
    toolCall('x');
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'x',
      'isError': false,
      'result': {
        'details': {'status': 'interrupted'},
        'content': [
          {'type': 'text', 'text': 'stopped'},
        ],
      },
    });
    expect(toolRow().interrupted, isTrue);

    emit({
      'type': 'message_end',
      'message': {
        'role': 'toolResult',
        'toolCallId': 'x',
        'isError': true,
        'content': [],
      },
    });
    expect(toolRow().failed, isTrue);
    expect(toolRow().interrupted, isFalse);
    expect(toolRow().running, isFalse);
    // The first channel's text and timing are kept.
    expect(toolRow().text, 'stopped');
  });

  test('agent_end never relabels a completed or failed tool', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({'type': 'agent_start'});
    toolCall('ok');
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'ok',
      'isError': false,
      'result': {
        'content': [
          {'type': 'text', 'text': 'done'},
        ],
      },
      'timestamp': 1763000002000,
    });
    toolCall('bad');
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'bad',
      'isError': true,
      'result': {
        'content': [
          {'type': 'text', 'text': 'exit 1'},
        ],
      },
      'timestamp': 1763000003000,
    });
    emit({'type': 'agent_end'});

    final rows = chat.transcript.value.rows
        .where((r) => r.kind == ChatTranscriptRowKind.tool)
        .toList();
    expect(rows, hasLength(2));
    expect(rows.first.running, isFalse);
    expect(rows.first.interrupted, isFalse);
    expect(rows.first.failed, isFalse);
    expect(rows.last.running, isFalse);
    expect(rows.last.interrupted, isFalse);
    expect(rows.last.failed, isTrue);
  });

  test(
    'a later channel preserves an explicit interruption after a plain success',
    () {
      reply('get_state', {'sessionId': 's', 'messageCount': 0});
      emit({'type': 'agent_start'});
      toolCall('x', name: 'read');
      emit({
        'type': 'tool_execution_end',
        'toolCallId': 'x',
        'isError': false,
        'result': {
          'content': [
            {'type': 'text', 'text': 'ok'},
          ],
        },
        'timestamp': 1763000002000,
      });
      expect(toolRow().running, isFalse);
      expect(toolRow().interrupted, isFalse);
      expect(toolRow().durationMs, 1000);

      emit({
        'type': 'message_end',
        'message': {
          'role': 'toolResult',
          'toolCallId': 'x',
          'isError': false,
          'details': {'status': 'aborted'},
          'content': [],
        },
      });
      expect(toolRow().interrupted, isTrue);
      expect(toolRow().failed, isFalse);
      expect(toolRow().running, isFalse);
      // The first channel's text and timing still stand.
      expect(toolRow().text, 'ok');
      expect(toolRow().durationMs, 1000);
    },
  );

  test('a failed tool stays failed over a later interruption claim', () {
    reply('get_state', {'sessionId': 's', 'messageCount': 0});
    emit({'type': 'agent_start'});
    toolCall('y');
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'y',
      'isError': true,
      'result': {
        'content': [
          {'type': 'text', 'text': 'exit 1'},
        ],
      },
    });
    expect(toolRow().failed, isTrue);
    emit({
      'type': 'message_end',
      'message': {
        'role': 'toolResult',
        'toolCallId': 'y',
        'isError': false,
        'details': {'status': 'aborted'},
        'content': [],
      },
    });
    expect(toolRow().failed, isTrue);
    expect(toolRow().interrupted, isFalse);

    toolCall('z');
    emit({
      'type': 'tool_execution_end',
      'toolCallId': 'z',
      'isError': false,
      'result': {
        'content': [
          {'type': 'text', 'text': 'done'},
        ],
      },
    });
    // The message's own `aborted` flag is the later channel's evidence too.
    emit({
      'type': 'message_end',
      'message': {
        'role': 'toolResult',
        'toolCallId': 'z',
        'isError': false,
        'aborted': true,
        'content': [],
      },
    });
    final rows = chat.transcript.value.rows
        .where((r) => r.kind == ChatTranscriptRowKind.tool)
        .toList();
    expect(rows.last.failed, isFalse);
    expect(rows.last.interrupted, isTrue);
  });

  group('native subagent history', () {
    void handshake() =>
        reply('get_state', {'sessionId': 's', 'messageCount': 0});

    Map<String, Object?> delegationStart(
      String callId, {
      Map<String, Object?>? args,
    }) => {
      'type': 'tool_execution_start',
      'toolCallId': callId,
      'toolName': 'subagent',
      if (args != null) 'args': args,
      'timestamp': 1763000001000,
    };

    Map<String, Object?> delegationEnd(
      String callId, {
      String agent = 'code-reviewer',
      String description = 'review the diff',
    }) => {
      'type': 'tool_execution_end',
      'toolCallId': callId,
      'toolName': 'subagent',
      'timestamp': 1763000003000,
      'result': {
        'content': [],
        'details': {
          'results': [
            {
              'id': 'a1',
              'agent': agent,
              'description': description,
              'status': 'completed',
              'usage': {'totalTokens': 120},
            },
            {
              'id': 'a2',
              'agent': 'tester',
              'description': 'run the suite',
              'status': 'failed',
              'error': 'suite crashed',
            },
          ],
        },
      },
    };

    /// One delegated call plus an ordinary tool in the same turn.
    void delegatedTurn(String callId) {
      emit({'type': 'agent_start'});
      toolCall(callId, name: 'subagent');
      emit(delegationStart(callId));
      emit(delegationEnd(callId));
      toolCall('plain_$callId');
      emit({
        'type': 'tool_execution_end',
        'toolCallId': 'plain_$callId',
        'isError': false,
        'result': {
          'content': [
            {'type': 'text', 'text': 'plain output'},
          ],
        },
        'timestamp': 1763000004000,
      });
      emit({'type': 'agent_end'});
      emit({'type': 'agent_settled'});
    }

    List<ChatTranscriptRow> archived() => chat.transcript.value.rows
        .where((r) => r.workflowAfter != null)
        .toList();

    void userTurn(String text) => emit({
      'type': 'message_end',
      'message': {'role': 'user', 'content': text},
    });

    test(
      'a new prompt freezes the previous roster on the row that ended it',
      () {
        handshake();
        delegatedTurn('call_s');

        // The latest turn stays in the live controls, never in a row.
        final live = chat.transcript.value.controls!.workflow!;
        expect(live.agents.where((a) => a.type.isNotEmpty), hasLength(2));
        expect(archived(), isEmpty);
        final lastTurnRow = chat.transcript.value.rows.last.id;

        expect(chat.act('send', 'next question'), isTrue);

        // No duplication: the controls start empty and the frozen roster holds
        // only the agent-typed entries, never the ordinary tool.
        expect(chat.transcript.value.controls!.workflow, isNull);
        expect(archived(), hasLength(1));
        expect(archived().single.id, lastTurnRow);
        expect(archived().single.kind, ChatTranscriptRowKind.tool);
        final frozen = archived().single.workflowAfter!;
        expect(frozen.agents.map((a) => a.id), ['call_s#a1', 'call_s#a2']);
        expect(frozen.agents.map((a) => a.type), ['code-reviewer', 'tester']);
        expect(frozen.agents.first.phase, ChatWorkflowPhase.completed);
        expect(frozen.agents.last.phase, ChatWorkflowPhase.failed);
        expect(frozen.agents.first.usage?.totalTokens, 120);
        expect(frozen.running, 0);
        expect(frozen.agents.any((a) => a.id.contains('plain_')), isFalse);

        // The later user row joins after the anchor and inherits nothing.
        userTurn('next question');
        final rows = chat.transcript.value.rows;
        final prompt = rows.indexWhere(
          (r) =>
              r.kind == ChatTranscriptRowKind.user && r.text == 'next question',
        );
        expect(rows[prompt].workflowAfter, isNull);
        expect(
          rows.indexWhere((r) => r.workflowAfter != null),
          lessThan(prompt),
        );
      },
    );

    test(
      'a queued follow-up turn archives before its user row without a prompt',
      () {
        handshake();
        userTurn('first');
        emit({'type': 'agent_start'});
        toolCall('call_q', name: 'subagent');
        emit(delegationStart('call_q'));
        emit(delegationEnd('call_q'));
        // Pi continues automatically with queued work: no prompt is sent and
        // no settlement closes the run before the next user message.
        emit({'type': 'agent_end'});
        expect(chat.transcript.value.busy, isTrue);
        final lastTurnRow = chat.transcript.value.rows.last.id;

        userTurn('queued follow-up');

        final rows = chat.transcript.value.rows;
        final prompt = rows.indexWhere(
          (r) =>
              r.kind == ChatTranscriptRowKind.user &&
              r.text == 'queued follow-up',
        );
        expect(rows[prompt].workflowAfter, isNull);
        final anchor = rows.indexWhere((r) => r.workflowAfter != null);
        expect(anchor, lessThan(prompt));
        expect(rows[anchor].id, lastTurnRow);
        expect(rows[anchor].workflowAfter!.agents, hasLength(2));
        // The roster moved to the row; the controls no longer repeat it.
        expect(chat.transcript.value.controls!.workflow, isNull);
      },
    );

    test('ordinary tools are never archived as subagents', () {
      handshake();
      emit({'type': 'agent_start'});
      toolCall('bash_only');
      emit({
        'type': 'tool_execution_start',
        'toolCallId': 'bash_only',
        'toolName': 'bash',
        'timestamp': 1763000001000,
      });
      emit({
        'type': 'tool_execution_end',
        'toolCallId': 'bash_only',
        'isError': false,
        'result': {
          'content': [
            {'type': 'text', 'text': 'ok'},
          ],
        },
      });
      emit({'type': 'agent_end'});
      emit({'type': 'agent_settled'});
      // The latest roster is still visible in the controls.
      expect(chat.transcript.value.controls!.workflow, isNotNull);

      expect(chat.act('send', 'next'), isTrue);
      userTurn('next');
      expect(chat.transcript.value.controls!.workflow, isNull);
      expect(archived(), isEmpty);
    });

    test('each turn keeps its own frozen roster and never mixes them', () {
      handshake();
      delegatedTurn('first');
      expect(chat.act('send', 'second'), isTrue);
      userTurn('second');

      emit({'type': 'agent_start'});
      toolCall('second_call', name: 'subagent');
      emit(delegationStart('second_call'));
      emit(
        delegationEnd('second_call', agent: 'tester', description: 'run it'),
      );
      emit({'type': 'agent_end'});
      emit({'type': 'agent_settled'});
      expect(chat.act('send', 'third'), isTrue);
      userTurn('third');

      final groups = [for (final row in archived()) row.workflowAfter!.agents];
      expect(groups, hasLength(2));
      expect(groups.first.map((a) => a.id), ['first#a1', 'first#a2']);
      expect(groups.last.map((a) => a.id), [
        'second_call#a1',
        'second_call#a2',
      ]);
      expect(groups.last.first.type, 'tester');
      expect(chat.transcript.value.controls!.workflow, isNull);
    });

    test('a disconnect freezes completed subagents and keeps them', () async {
      handshake();
      userTurn('first');
      emit({'type': 'agent_start'});
      toolCall('call_d', name: 'subagent');
      emit(delegationStart('call_d'));
      emit(delegationEnd('call_d'));
      // A second delegated call never reports an end.
      toolCall('call_open', name: 'subagent');
      emit(
        delegationStart(
          'call_open',
          args: {'agent': 'tester', 'description': 'still working'},
        ),
      );

      await events.close();

      final frozen = archived().single.workflowAfter!;
      expect(frozen.agents.map((a) => a.id), [
        'call_d#a1',
        'call_d#a2',
        'call_open',
      ]);
      expect(frozen.agents.first.phase, ChatWorkflowPhase.completed);
      expect(frozen.agents.last.phase, ChatWorkflowPhase.stopped);
      expect(chat.transcript.value.controls!.workflow, isNull);
    });

    test(
      'history rows of a resumed session never inherit a live roster',
      () async {
        chat.dispose();
        await events.close();
        await openChat(resumeId: 'exact');
        reply('get_state', {'sessionId': 'exact', 'messageCount': 2});
        reply('get_messages', {
          'messages': [
            {'role': 'user', 'content': 'old'},
            {
              'role': 'assistant',
              'content': [
                {
                  'type': 'toolCall',
                  'id': 'c1',
                  'name': 'read',
                  'arguments': {'path': 'a'},
                },
              ],
            },
          ],
        });
        final history = chat.transcript.value.rows.map((r) => r.id).toList();
        expect(history, hasLength(2));

        delegatedTurn('call_live');
        final lastTurnRow = chat.transcript.value.rows.last.id;
        expect(chat.act('send', 'next'), isTrue);

        expect(archived(), hasLength(1));
        expect(archived().single.id, lastTurnRow);
        expect(history, isNot(contains(archived().single.id)));
        for (final id in history) {
          expect(
            chat.transcript.value.rows.where(
              (r) => r.id == id && r.workflowAfter != null,
            ),
            isEmpty,
          );
        }
      },
    );
  });
}
