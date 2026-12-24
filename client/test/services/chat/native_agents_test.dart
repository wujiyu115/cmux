import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/codex_rpc_chat.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/services/chat/agent_skill_store.dart';
import 'package:teampilot/services/chat/agent_profile.dart';
import 'package:teampilot/services/chat/agent_task_board.dart';
import 'package:teampilot/services/chat/acp_chat.dart';
import 'package:teampilot/services/chat/claude_rpc_chat.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';

class _Ssh extends Mock implements SSHSession {}

class _Child extends Mock implements Process {}

class _Input extends Mock implements IOSink {}

class AgentPipe {
  final events = StreamController<List<int>>(sync: true);
  final calls = <Map<String, dynamic>>[];
  void emit(Map<String, Object?> event) =>
      events.add(utf8.encode('${jsonEncode(event)}\n'));
  Future<Process> spawn(RuntimeTarget target, String path) async {
    final child = _Child();
    final input = _Input();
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
    return child;
  }
}

void main() {
  late AgentPipe pipe;
  late ClaudeRpcChat chat;
  setUp(() async {
    pipe = AgentPipe();
    chat = ClaudeRpcChat(
      target: RuntimeTarget.local(),
      directory: '/work',
      spawn: pipe.spawn,
    );
    await chat.start();
    expect(chat.act('send', 'not ready'), isFalse);
    pipe.emit({
      'type': 'control_response',
      'response': {
        'request_id': pipe.calls.single['request_id'],
        'subtype': 'success',
        'response': {
          'models': [
            {'value': 'sonnet'},
          ],
          'commands': [
            {'name': 'review'},
          ],
        },
      },
    });
  });
  tearDown(() async {
    chat.dispose();
    await pipe.events.close();
  });
  test('Claude startup, partial replacement and interruption', () async {
    expect(NativeChatCommand.parse('claude'), isNull);
    expect(
      NativeChatCommand.parse(NativeChatCommand.claude.setting),
      NativeChatCommand.claude,
    );
    expect(chat.transcript.value.controls!.commands, ['/review']);
    expect(chat.act('model', 'invalid'), isFalse);
    expect(chat.act('model', 'sonnet'), isTrue);
    expect(chat.act('send', 'hi'), isTrue);
    expect(pipe.calls.last['message']['content'], 'hi');
    pipe.emit({
      'type': 'stream_event',
      'session_id': 's',
      'event': {
        'type': 'content_block_delta',
        'index': 0,
        'delta': {'type': 'text_delta', 'text': 'hel'},
      },
    });
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(chat.transcript.value.rows.last.text, 'hel');
    pipe.emit({
      'type': 'assistant',
      'session_id': 's',
      'message': {
        'content': [
          {'type': 'text', 'text': 'hello'},
          {'type': 'tool_use', 'name': 'read', 'id': 't', 'input': {}},
        ],
      },
    });
    pipe.emit({
      'type': 'user',
      'message': {
        'content': [
          {'type': 'tool_result', 'tool_use_id': 't', 'content': 'done'},
        ],
      },
    });
    expect(chat.transcript.value.rows.map((r) => r.text), [
      'hi',
      'hello',
      'done',
    ]);
    expect(chat.act('stop', ''), isTrue);
    expect(pipe.calls.last['request']['subtype'], 'interrupt');
    pipe.emit({'type': 'result', 'subtype': 'success'});
    expect(chat.transcript.value.busy, isFalse);
  });
  for (final agent in [NativeChatCommand.omp, NativeChatCommand.opencode]) {
    test('${agent.name} ACP session, permission, update, cancel', () async {
      final io = AgentPipe();
      final acp = AcpChat(
        command: agent,
        target: RuntimeTarget.local(),
        directory: '/work',
        spawn: io.spawn,
      );
      addTearDown(() async {
        acp.dispose();
        await io.events.close();
      });
      await acp.start();
      expect(io.calls.single['method'], 'initialize');
      io.emit({
        'id': io.calls.last['id'],
        'result': {'protocolVersion': 1},
      });
      expect(io.calls.last['params']['cwd'], '/work');
      io.emit({
        'id': io.calls.last['id'],
        'result': {
          'sessionId': 's',
          'configOptions': [
            {
              'id': 'model',
              'category': 'model',
              'options': [
                {'value': 'm'},
              ],
            },
          ],
        },
      });
      expect(acp.transcript.value.controls!.models, ['m']);
      final before = io.calls.length;
      expect(
        acp.dispatch(
          'attach',
          ChatAttachment.encodeAll('hi', [
            ChatAttachment.parse('text', utf8.encode('abc')),
            ChatAttachment.parse('photo', ascii.encode('GIF89a')),
          ]),
        ),
        isFalse,
      );
      expect(io.calls.length, before);
      expect(acp.act('send', 'hi'), isTrue);
      final prompt = io.calls.last['id'];
      for (final sid in ['other', 's']) {
        io.emit({
          'method': 'session/update',
          'params': {
            'sessionId': sid,
            'update': {
              'sessionUpdate': 'agent_message_chunk',
              'content': {'type': 'text', 'text': 'ok'},
            },
          },
        });
      }
      io.emit({
        'id': 88,
        'method': 'session/request_permission',
        'params': {
          'sessionId': 's',
          'toolCall': {
            'title': 'Read',
            'rawInput': {'path': 'a'},
          },
          'options': [
            {'kind': 'allow_always', 'optionId': 'forever'},
            {'kind': 'allow_once', 'optionId': 'once'},
          ],
        },
      });
      final token = acp.transcript.value.controls!.dialog!['id'] as String;
      expect(acp.act('answer', 'true', requestId: token), isTrue);
      expect(io.calls.last['result']['outcome']['optionId'], 'once');
      expect(acp.act('stop', ''), isTrue);
      expect(io.calls.last['method'], 'session/cancel');
      io.emit({
        'id': prompt,
        'result': {'stopReason': 'cancelled'},
      });
      expect(acp.transcript.value.busy, isFalse);
      expect(acp.transcript.value.rows.map((r) => r.text), ['hi', 'ok']);
    });
  }
  test('ACP forwards both images when the handshake enables them', () async {
    final io = AgentPipe();
    final acp = AcpChat(
      command: NativeChatCommand.opencode,
      target: RuntimeTarget.local(),
      directory: '/work',
      spawn: io.spawn,
    );
    addTearDown(() async {
      acp.dispose();
      await io.events.close();
    });
    await acp.start();
    io.emit({
      'id': io.calls.last['id'],
      'result': {
        'protocolVersion': 1,
        'agentCapabilities': {
          'promptCapabilities': {'image': true},
        },
      },
    });
    io.emit({
      'id': io.calls.last['id'],
      'result': {'sessionId': 's'},
    });
    final files = [
      for (final name in ['a', 'b'])
        ChatAttachment.parse(name, ascii.encode('GIF89a$name')),
    ];
    expect(
      acp.dispatch('attach', ChatAttachment.encodeAll('hi', files)),
      isTrue,
    );
    expect(io.calls.last['method'], 'session/prompt');
    expect(io.calls.last['params']['prompt'], [
      for (final file in files)
        {'type': 'image', 'data': file.data, 'mimeType': 'image/gif'},
      {'type': 'text', 'text': 'hi'},
    ]);
  });
  test(
    'bounded attachments cross JSON as content and never open client paths',
    () {
      final file = ChatAttachment.parse('a.txt', utf8.encode('hello'));
      expect(chat.dispatch('attach', file.encode('read')), isTrue);
      expect(pipe.calls.last['message']['content'], contains('hello'));
      expect(
        () => ChatAttachment.parse('a.bin', Uint8List(5)),
        throwsFormatException,
      );
      expect(
        () => ChatAttachment.parse('../file', utf8.encode('a')),
        throwsFormatException,
      );
      expect(
        () =>
            ChatAttachment.parse('big', Uint8List(ChatAttachment.maxBytes + 1)),
        throwsFormatException,
      );
      expect(chat.dispatch('attach', '{}'), isFalse);
    },
  );
  test(
    'a mixed selection makes one request with ordered images and named text',
    () {
      final files = [
        ChatAttachment.parse('a.md', utf8.encode('测试')),
        ChatAttachment.parse('first.gif', ascii.encode('GIF89a')),
        ChatAttachment.parse('b.txt', utf8.encode('beta')),
        ChatAttachment.parse('second.jpg', Uint8List.fromList([255, 216, 255])),
      ];
      final before = pipe.calls.length;
      expect(
        chat.dispatch('attach', ChatAttachment.encodeAll('read', files)),
        isTrue,
      );
      expect(pipe.calls.length, before + 1);
      final blocks = pipe.calls.last['message']['content'] as List;
      expect(blocks, hasLength(3));
      expect(blocks[0]['source']['data'], files[1].data);
      expect(blocks[1]['source']['data'], files[3].data);
      expect(blocks.last['text'], 'read\n\n[a.md]\n测试\n\n[b.txt]\nbeta');
      pipe.emit({'type': 'result', 'subtype': 'success'});
      expect(chat.act('send', 'next'), isTrue);
      expect(pipe.calls.last['message']['content'], 'next');
    },
  );
  test(
    'paired messages reject invalid batches without sending partial content',
    () {
      final before = pipe.calls.length;
      final file = ChatAttachment.parse('a.txt', utf8.encode('ok'));
      final large = ChatAttachment.parse(
        'a.gif',
        Uint8List(ChatAttachment.maxBytes)..setAll(0, ascii.encode('GIF8')),
      );
      for (final entries in [
        [],
        [
          file,
          {'name': '../b', 'data': file.data},
        ],
        [file, null],
        [
          file,
          {'name': 'b', 'data': '!!!'},
        ],
        List.filled(ChatAttachment.maxFiles + 1, file),
        [large, file],
      ]) {
        expect(
          chat.dispatch('attach', jsonEncode({'files': entries, 'text': 'go'})),
          isFalse,
        );
      }
      expect(pipe.calls.length, before);
      expect(
        chat.dispatch(
          'attach',
          ChatAttachment.encodeAll(
            'go',
            List.filled(ChatAttachment.maxFiles, file),
          ),
        ),
        isTrue,
      );
    },
  );
  test('image content is a native block', () {
    final file = ChatAttachment.parse(
      'pic.png',
      Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
    );
    expect(chat.dispatch('attach', file.encode('look')), isTrue);
    expect(
      pipe.calls.last['message']['content'].first['source']['media_type'],
      'image/png',
    );
  });
  test(
    'Codex native resume replays the selected thread and routes slash commands',
    () async {
      final io = AgentPipe();
      final rpc = CodexRpcChat(
        target: RuntimeTarget.local(),
        directory: '/work',
        spawn: io.spawn,
        resumeId: 'old',
      );
      addTearDown(() async {
        rpc.dispose();
        await io.events.close();
      });
      await rpc.start();
      io.emit({'id': 1, 'result': {}});
      final request = io.calls.firstWhere(
        (c) => c['method'] == 'thread/resume',
      );
      expect(request['params']['threadId'], 'old');
      io.emit({
        'id': request['id'],
        'result': {
          'thread': {
            'id': 'old',
            'turns': [
              {
                'id': 't',
                'items': [
                  {'type': 'agentMessage', 'id': 'm', 'text': 'history'},
                ],
              },
            ],
          },
        },
      });
      expect(rpc.transcript.value.rows.single.text, 'history');
      expect(rpc.act('send', '/review'), isTrue);
      expect(io.calls.last['method'], 'review/start');
      io.emit({
        'id': io.calls.last['id'],
        'result': {
          'turn': {'id': 't2'},
        },
      });
      io.emit({
        'method': 'turn/completed',
        'params': {
          'threadId': 'old',
          'turn': {'id': 't2'},
        },
      });
      expect(rpc.act('send', '/compact'), isTrue);
      expect(io.calls.last['method'], 'thread/compact/start');
    },
  );
  test(
    'remote channel quotes cwd, streams JSON and closes without shell fallback',
    () async {
      expect(
        NativeChatCommand.codex.remoteCommand("/dir/it's ok"),
        "cd '/dir/it'\\''s ok' && exec codex app-server",
      );
      final channel = _Ssh();
      final stream = StreamController<Uint8List>(sync: true);
      final requests = <Map>[];
      registerFallbackValue(Uint8List(0));
      when(() => channel.stdout).thenAnswer((_) => stream.stream);
      when(() => channel.stderr).thenAnswer((_) => const Stream.empty());
      when(() => channel.done).thenAnswer((_) async {});
      when(() => channel.write(any())).thenAnswer((call) {
        requests.add(
          jsonDecode(utf8.decode(call.positionalArguments.first as Uint8List))
              as Map,
        );
      });
      final rpc = CodexRpcChat(
        target: RuntimeTarget.ssh('id', label: 'Remote'),
        directory: '/work',
        spawn: (_, _) => throw StateError('local spawn'),
      )..openRemote = (() async => channel);
      await rpc.start();
      expect(requests.single['method'], 'initialize');
      stream.add(utf8.encode('{"id":1,"result":{}}\n'));
      expect(requests[2]['params']['cwd'], '/work');
      await stream.close();
      expect(rpc.transcript.value.controls!.failed, isTrue);
      expect(rpc.act('send', 'hello'), isFalse);
      rpc.dispose();
      verify(() => channel.close()).called(1);
    },
  );
  test(
    'board dispatches independent turns only on selected live idle agents',
    () async {
      final io = AgentPipe();
      final second = ClaudeRpcChat(
        target: RuntimeTarget.local(),
        directory: '/work',
        spawn: io.spawn,
      );
      await second.start();
      addTearDown(() async {
        second.dispose();
        await io.events.close();
      });
      io.emit({
        'type': 'control_response',
        'response': {
          'request_id': io.calls.single['request_id'],
          'subtype': 'success',
        },
      });
      final current = {'a': chat, 'b': second};
      final board = AgentTaskBoard((id) => current[id]);
      expect(board.dispatch({...current, 'stale': second}, 'test'), {'a', 'b'});
      expect(chat.transcript.value.busy, isTrue);
      expect(second.transcript.value.busy, isTrue);
      expect(board.dispatch(current, 'double'), isEmpty);
    },
  );
  test('named CLI homes are distinct and reject directory traversal', () async {
    final base = await Directory.systemTemp.createTemp('tp-profile');
    addTearDown(() => base.delete(recursive: true));
    final a = await AgentProfile.open('codex', 'work', base: base);
    final b = await AgentProfile.open('codex', 'other', base: base);
    expect(await AgentProfile.names('codex', base: base), ['other', 'work']);
    expect(await AgentProfile.names('pi', base: base), isEmpty);
    expect(a.environment.keys, ['CODEX_HOME']);
    expect(a.environment.values.single, isNot(b.environment.values.single));
    await expectLater(
      AgentProfile.open('pi', '../escape', base: base),
      throwsFormatException,
    );
  });
  testWidgets('schedules skip busy turns, pause and stop on pane disposal', (
    tester,
  ) async {
    final board = AgentTaskBoard((_) => chat);
    addTearDown(board.dispose);
    expect(board.schedule({'id': chat}, 'repeat', 0), isEmpty);
    expect(board.schedule({'id': chat}, 'repeat', 1), {'id'});
    const tick = Duration(minutes: 1);
    final job = board.scheduleFor('id')!;
    await tester.pump(tick);
    expect(job.history.first.status, AgentRunStatus.running);
    await tester.pump(tick);
    expect(job.history.first.status, AgentRunStatus.skipped);
    pipe.emit({'type': 'result', 'subtype': 'success'});
    expect(job.history.last.status, AgentRunStatus.completed);
    board.toggle('id');
    await tester.pump(tick);
    expect(job.history.length, 2);
    board.toggle('id');
    await tester.pump(tick);
    expect(job.history.length, 3);
    pipe.emit({
      'type': 'result',
      'subtype': 'error_during_execution',
      'is_error': true,
      'result': 'offline',
    });
    expect(job.history.first.status, AgentRunStatus.failed);
    expect(job.history.first.detail, 'offline');
    board.remove('id');
    await tester.pump(tick);
    expect(job.history.length, 3);
  });
  test(
    'skills persist only selected Markdown and reject invalid catalog names',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = AgentSkillStore();
      await store.save('test', '# Review');
      expect((await AgentSkillStore().installed())['test'], '# Review');
      expect(() => store.preview('../escape'), throwsFormatException);
      await expectLater(
        store.save('huge', 'x' * 140000),
        throwsFormatException,
      );
      await store.save('test', null);
      expect(await store.installed(), isEmpty);
    },
  );
  test('Claude approval is bound to the current tool input', () {
    chat.act('send', 'prompt');
    pipe.emit({
      'type': 'control_request',
      'request_id': 'p',
      'request': {
        'subtype': 'can_use_tool',
        'tool_name': 'Read',
        'input': {'path': 'a'},
      },
    });
    final token = chat.transcript.value.controls!.dialog!['id'] as String;
    expect(chat.act('answer', 'true', requestId: 'other'), isFalse);
    expect(chat.act('answer', 'true', requestId: token), isTrue);
    expect(pipe.calls.last['response']['response'], {
      'behavior': 'allow',
      'updatedInput': {'path': 'a'},
    });
    expect(chat.act('answer', 'true', requestId: token), isFalse);
  });
}
