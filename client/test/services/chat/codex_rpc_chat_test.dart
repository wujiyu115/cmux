import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/codex_rpc_chat.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/terminal/workspace_terminal_session_ops.dart';

class _Child extends Mock implements Process {}

class _Input extends Mock implements IOSink {}

void main() {
  late CodexRpcChat chat;
  late StreamController<List<int>> events;
  late List<Map<String, dynamic>> calls;
  void emit(Map<String, Object?> event) =>
      events.add(utf8.encode('${jsonEncode(event)}\n'));
  Map<String, dynamic> last(String method) =>
      calls.lastWhere((r) => r['method'] == method);
  void reply(String method, Map<String, Object?> result) =>
      emit({'id': last(method)['id'], 'result': result});
  void notify(String method, Map<String, Object?> data, {Object? id}) => emit({
    if (id != null) 'id': id,
    'method': method,
    'params': {'threadId': 'thread', 'turnId': 'turn', ...data},
  });
  void ready() {
    reply('initialize', {});
    reply('thread/start', {
      'thread': {'id': 'thread'},
      'model': 'a',
    });
  }

  void begin() {
    ready();
    expect(chat.act('send', 'hello'), isTrue);
    reply('turn/start', {
      'turn': {'id': 'turn'},
    });
  }

  ChatTranscriptSnapshot state() => chat.transcript.value;
  Map<String, Object?>? dialog() => state().controls!.dialog;

  setUp(() async {
    events = StreamController(sync: true);
    calls = [];
    final input = _Input();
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
    chat = CodexRpcChat(
      target: RuntimeTarget.wsl('Ubuntu'),
      directory: '/work space',
      spawn: (_, _) async => child,
    );
    await chat.start();
  });
  tearDown(() async {
    chat.dispose();
    await events.close();
  });

  test('multiple images bypass slash command handling and share one turn', () {
    ready();
    final files = [
      for (final name in ['a', 'b'])
        ChatAttachment.parse(name, ascii.encode('GIF89a$name')),
    ];
    expect(
      chat.dispatch('attach', ChatAttachment.encodeAll('/review', files)),
      isTrue,
    );
    expect(calls.last['method'], 'turn/start');
    final input = calls.last['params']['input'] as List;
    expect(input, hasLength(3));
    for (var i = 0; i < files.length; i++) {
      expect(input[i]['url'], 'data:image/gif;base64,${files[i].data}');
    }
    expect(input.last['text'], '/review');
  });
  test('native commands use clean pipes, ordinary commands keep the PTY', () {
    expect(
      NativeChatCommand.parse(' codex app-server '),
      NativeChatCommand.codex,
    );
    expect(
      chatAgentLaunchLine(mode: PaneMode.chat, command: 'codex app-server'),
      isNull,
    );
    expect(
      chatAgentLaunchLine(mode: PaneMode.chat, command: 'codex'),
      'codex\r',
    );
    expect(NativeChatCommand.parse('codex app-server --help'), isNull);
  });
  test(
    'orders the handshake and starts an independent thread in the native cwd',
    () {
      expect(calls.single['method'], 'initialize');
      expect(chat.act('send', 'no shell fallback'), isFalse);
      emit({'id': 99, 'result': {}});
      expect(calls.length, 1);
      ready();
      expect(calls.map((c) => c['method']), [
        'initialize',
        'initialized',
        'thread/start',
        'model/list',
      ]);
      expect(last('thread/start')['params'], {'cwd': '/work space'});
      expect(state().sessionId, 'thread');
      expect(state().rows, isEmpty);
      expect(state().controls!.ready, isTrue);
    },
  );
  test('only listed visible models can be selected for the next turn', () {
    ready();
    reply('model/list', {
      'data': [
        {'model': 'a'},
        {'model': 'secret', 'hidden': true},
      ],
      'nextCursor': 'p',
    });
    expect(last('model/list')['params']['cursor'], 'p');
    reply('model/list', {
      'data': [
        {'model': 'b'},
        {'model': 'a'},
      ],
    });
    expect(state().controls!.models, ['a', 'b']);
    expect(chat.act('model', 'secret'), isFalse);
    expect(chat.act('model', 'b'), isTrue);
    expect(chat.act('send', 'one\ntwo'), isTrue);
    final params = last('turn/start')['params'];
    expect(params['threadId'], 'thread');
    expect(params['model'], 'b');
    expect(params['input'].single['text'], 'one\ntwo');
    expect(chat.act('model', 'a'), isFalse);
    expect(chat.act('send', 'again'), isFalse);
  });
  test(
    'stream is scoped to a turn and completed items replace deltas',
    () async {
      begin();
      void item(Map<String, Object?> item) =>
          notify('item/completed', {'item': item});
      item({
        'type': 'userMessage',
        'id': 'u',
        'content': [
          {'type': 'text', 'text': 'hello'},
        ],
      });
      notify('item/agentMessage/delta', {
        'threadId': 'other',
        'itemId': 'a',
        'delta': 'wrong',
      });
      notify('item/agentMessage/delta', {
        'turnId': 'other',
        'itemId': 'a',
        'delta': 'wrong',
      });
      notify('item/reasoning/textDelta', {'itemId': 'r', 'delta': 'private'});
      notify('item/reasoning/summaryTextDelta', {
        'itemId': 'r',
        'delta': 'summary',
      });
      notify('item/agentMessage/delta', {'itemId': 'a', 'delta': '你'});
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(state().rows.map((r) => r.text), ['hello', 'summary', '你']);
      final id = state().rows.last.id;
      item({'type': 'agentMessage', 'id': 'a', 'text': '你好'});
      expect(state().rows.last.id, id);
      expect(state().rows.map((r) => r.text), ['hello', 'summary', '你好']);
      notify('turn/completed', {
        'turn': {'id': 'old'},
      });
      expect(state().busy, isTrue);
      notify('turn/completed', {
        'turn': {'id': 'turn'},
      });
      expect(state().busy, isFalse);
    },
  );
  test('early stop waits for an id, ignores duplicate and late responses', () {
    ready();
    chat.act('send', 'input');
    final id = last('turn/start')['id'];
    expect(chat.act('stop', ''), isTrue);
    expect(calls.last['method'], 'turn/start');
    notify('turn/started', {
      'turn': {'id': 'turn'},
    });
    expect(last('turn/interrupt')['params'], {
      'threadId': 'thread',
      'turnId': 'turn',
    });
    expect(chat.act('stop', ''), isFalse);
    notify('turn/completed', {
      'turn': {'id': 'turn', 'status': 'interrupted'},
    });
    expect(chat.act('send', 'new'), isTrue);
    emit({
      'id': id,
      'error': {'message': 'old'},
    });
    expect(state().busy, isTrue);
    expect(state().controls!.error, isNull);
  });
  test(
    'queued approvals require an explicit answer tied to the active dialog',
    () {
      begin();
      const approval = 'item/commandExecution/requestApproval';
      notify(approval, {'command': 'echo one', 'itemId': 'x'}, id: 1);
      notify(approval, {'command': 'echo two', 'itemId': 'y'}, id: '1');
      final first = ChatControls.fromJson(state().controls!.toJson()).dialog!;
      expect(first['title'], 'echo one');
      expect(chat.act('answer', 'true', requestId: 'wrong'), isFalse);
      expect(
        chat.act('answer', 'yes', requestId: first['id'] as String),
        isFalse,
      );
      expect(
        chat.act('answer', 'false', requestId: first['id'] as String),
        isTrue,
      );
      expect(calls.last, {
        'id': 1,
        'result': {'decision': 'decline'},
      });
      expect(
        chat.act('answer', 'true', requestId: first['id'] as String),
        isFalse,
      );
      expect(
        chat.act('answer', 'true', requestId: dialog()!['id'] as String),
        isTrue,
      );
      expect(calls.last, {
        'id': '1',
        'result': {'decision': 'accept'},
      });
      expect(dialog(), isNull);
    },
  );
  test(
    'unknown, foreign and expanded permission requests never grant access',
    () {
      begin();
      notify('item/permissions/requestApproval', {}, id: 10);
      expect(calls.last['error']['code'], -32601);
      notify('item/commandExecution/requestApproval', {
        'command': 'echo',
        'threadId': 'other',
      }, id: 11);
      expect(calls.last['result']['decision'], 'decline');
      notify('item/fileChange/requestApproval', {'grantRoot': '/tmp'}, id: 12);
      expect(calls.last['result']['decision'], 'decline');
      expect(dialog(), isNull);
    },
  );
  test(
    'file approvals include affected paths and disappear on server resolution',
    () {
      begin();
      notify('item/started', {
        'item': {
          'id': 'i',
          'type': 'fileChange',
          'changes': [
            {'path': 'a.dart', 'diff': '+new'},
          ],
        },
      });
      notify('item/fileChange/requestApproval', {'itemId': 'i'}, id: 42);
      expect(dialog()!['title'], 'a.dart');
      expect(dialog()!['message'], contains('+new'));
      notify('serverRequest/resolved', {'requestId': 42});
      expect(dialog(), isNull);
      notify('turn/completed', {
        'turn': {'id': 'turn'},
      });
      expect(state().rows.single.running, isFalse);
    },
  );
  test(
    'command output is bounded for the phone and replaced on completion',
    () {
      begin();
      const command = {
        'type': 'commandExecution',
        'command': 'echo',
        'id': 'x',
      };
      notify('item/started', {'item': command});
      expect(state().rows.single.running, isTrue);
      notify('item/completed', {
        'item': {...command, 'aggregatedOutput': 'a' * 5000},
      });
      expect(state().rows.single.running, isFalse);
      expect(state().rows.single.text.length, 4001);
    },
  );
  test('a failed tool item is flagged, a clean one is left alone', () {
    begin();
    const command = {'type': 'commandExecution', 'command': 'false', 'id': 'x'};
    notify('item/started', {'item': command});
    expect(state().rows.single.failed, isFalse);
    notify('item/completed', {
      'item': {
        ...command,
        'aggregatedOutput': 'exit 1',
        'exitCode': 1,
        'status': 'failed',
      },
    });
    expect(state().rows.single.failed, isTrue);
    expect(state().rows.single.running, isFalse);
    // No timing in the item metadata: no invented duration.
    expect(state().rows.single.durationMs, isNull);

    notify('item/completed', {
      'item': {
        'type': 'commandExecution',
        'command': 'echo ok',
        'id': 'y',
        'aggregatedOutput': 'ok',
        'exitCode': 0,
        'status': 'completed',
        'durationMs': 2200,
      },
    });
    final ok = state().rows.last;
    expect(ok.failed, isFalse);
    expect(ok.durationMs, 2200);
    // A later clean frame for the same item cannot clear the failure.
    notify('item/completed', {
      'item': {...command, 'id': 'x', 'status': 'completed', 'exitCode': 0},
    });
    final first = state().rows.firstWhere((r) => r.detail == 'false');
    expect(first.failed, isTrue);
  });
  test(
    'turn rejection leaves the next turn available, process exit blocks input',
    () async {
      ready();
      chat.act('send', 'first');
      emit({
        'id': last('turn/start')['id'],
        'error': {'message': 'rejected'},
      });
      expect(state().controls!.error, 'rejected');
      expect(chat.act('send', 'second'), isTrue);
      await events.close();
      expect(state().controls!.failed, isTrue);
      expect(state().busy, isFalse);
      expect(chat.act('send', 'no'), isFalse);
    },
  );
  test('multiple questions collect answers once and ignore stale choices', () {
    begin();
    notify('item/tool/requestUserInput', {
      'questions': [
        {
          'id': 'a',
          'question': 'Choose',
          'options': [
            {'label': 'red', 'description': 'Red'},
          ],
        },
        {'id': 'b', 'question': 'Explain'},
      ],
    }, id: 'q');
    final token = dialog()!['id'] as String;
    final before = calls.length;
    expect(chat.act('answer', 'blue', requestId: token), isFalse);
    expect(chat.act('answer', 'red', requestId: token), isTrue);
    expect(calls.length, before);
    expect(dialog()!['method'], 'input');
    expect(chat.act('answer', 'red', requestId: token), isFalse);
    expect(
      chat.act('answer', 'example', requestId: dialog()!['id'] as String),
      isTrue,
    );
    expect(calls.last, {
      'id': 'q',
      'result': {
        'answers': {
          'a': {
            'answers': ['red'],
          },
          'b': {
            'answers': ['example'],
          },
        },
      },
    });
    expect(dialog(), isNull);
  });

  test(
    'secret questions are kept off the mirror and cancel sends no answers',
    () {
      begin();
      for (final secret in [true, false]) {
        notify('item/tool/requestUserInput', {
          'questions': [
            {'id': 'q', 'question': 'input', 'isSecret': secret},
          ],
        }, id: 18);
        if (!secret) {
          expect(
            chat.act('cancel', '', requestId: dialog()!['id'] as String),
            isTrue,
          );
        }
        expect(calls.last, {
          'id': 18,
          'result': {'answers': {}},
        });
        expect(dialog(), isNull);
      }
    },
  );

  test(
    'effort is scoped to model and context uses last turn rather than lifetime',
    () {
      ready();
      reply('model/list', {
        'data': [
          {
            'model': 'a',
            'supportedReasoningEfforts': [
              {'reasoningEffort': 'high'},
            ],
          },
          {'model': 'b'},
        ],
      });
      expect(chat.act('effort', 'low'), isFalse);
      expect(chat.act('effort', 'high'), isTrue);
      chat.act('send', 'question');
      expect(last('turn/start')['params']['effort'], 'high');
      reply('turn/start', {
        'turn': {'id': 'turn'},
      });
      notify('thread/tokenUsage/updated', {
        'tokenUsage': {
          'total': {'totalTokens': 5000},
          'last': {'totalTokens': 200},
          'modelContextWindow': 1000,
        },
      });
      final controls = ChatControls.fromJson(state().controls!.toJson());
      expect(controls.totalTokens, 5000);
      expect(controls.contextPercent, 20);
      notify('turn/completed', {
        'turn': {'id': 'turn'},
      });
      chat.act('model', 'b');
      expect(state().controls!.efforts, isEmpty);
    },
  );
  test('a failed handshake never writes a prompt', () {
    emit({
      'id': calls.single['id'],
      'error': {'message': 'incompatible'},
    });
    expect(state().controls!.failed, isTrue);
    expect(chat.act('send', 'no'), isFalse);
    expect(calls.length, 1);
  });

  ChatTranscriptRow toolRow(String command) =>
      state().rows.singleWhere((r) => r.detail == command);

  test(
    'explicit cancelled items are interrupted and failures win conflicts',
    () {
      begin();
      void complete(Map<String, Object?> item) =>
          notify('item/completed', {'item': item});
      complete({
        'type': 'commandExecution',
        'id': 'a',
        'command': 'stop me',
        'status': 'cancelled',
      });
      complete({
        'type': 'commandExecution',
        'id': 'b',
        'command': 'declined',
        'status': 'failed',
        'interrupted': true,
      });
      complete({
        'type': 'commandExecution',
        'id': 'c',
        'command': 'ok',
        'status': 'completed',
        'exitCode': 0,
      });
      expect(toolRow('stop me').running, isFalse);
      expect(toolRow('stop me').interrupted, isTrue);
      expect(toolRow('stop me').failed, isFalse);
      expect(toolRow('declined').running, isFalse);
      expect(toolRow('declined').failed, isTrue);
      expect(toolRow('declined').interrupted, isFalse);
      expect(toolRow('ok').running, isFalse);
      expect(toolRow('ok').interrupted, isFalse);
      expect(toolRow('ok').failed, isFalse);
    },
  );

  test('turn outcome interrupts dangling tools and keeps finished ones', () {
    begin();
    const open = {'type': 'commandExecution', 'id': 'x', 'command': 'sleep'};
    notify('item/started', {'item': open});
    notify('item/completed', {
      'item': {
        'type': 'commandExecution',
        'id': 'y',
        'command': 'ok',
        'status': 'completed',
        'exitCode': 0,
      },
    });
    notify('item/completed', {
      'item': {
        'type': 'commandExecution',
        'id': 'z',
        'command': 'bad',
        'status': 'failed',
        'exitCode': 1,
      },
    });
    expect(toolRow('sleep').running, isTrue);
    expect(toolRow('sleep').interrupted, isFalse);
    notify('turn/completed', {
      'turn': {'id': 'turn', 'status': 'interrupted'},
    });
    expect(state().busy, isFalse);
    expect(toolRow('sleep').running, isFalse);
    expect(toolRow('sleep').interrupted, isTrue);
    expect(toolRow('sleep').failed, isFalse);
    expect(toolRow('ok').running, isFalse);
    expect(toolRow('ok').interrupted, isFalse);
    expect(toolRow('ok').failed, isFalse);
    expect(toolRow('bad').running, isFalse);
    expect(toolRow('bad').failed, isTrue);
    expect(toolRow('bad').interrupted, isFalse);
  });

  test(
    'disconnect interrupts dangling tools and keeps finished ones',
    () async {
      begin();
      notify('item/started', {
        'item': {'type': 'commandExecution', 'id': 'x', 'command': 'sleep'},
      });
      notify('item/completed', {
        'item': {
          'type': 'commandExecution',
          'id': 'y',
          'command': 'bad',
          'status': 'failed',
        },
      });
      await events.close();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(state().controls!.failed, isTrue);
      expect(toolRow('sleep').running, isFalse);
      expect(toolRow('sleep').interrupted, isTrue);
      expect(toolRow('sleep').failed, isFalse);
      expect(toolRow('bad').running, isFalse);
      expect(toolRow('bad').failed, isTrue);
      expect(toolRow('bad').interrupted, isFalse);
    },
  );
}
