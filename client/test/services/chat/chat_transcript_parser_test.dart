import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_transcript_parser.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_sessions.dart';

List<int> _jsonl(List<Object?> records) =>
    utf8.encode('${records.map(jsonEncode).join('\n')}\n');

Map<String, Object?> _toolUse(String id, String name, Object? input) => {
  'type': 'tool_use',
  'id': id,
  'name': name,
  'input': input,
};

void main() {
  const parser = ClaudeStyleChatTranscriptParser(AgentCliFamily.claude);

  test('reads a turn as user, thought, answer, and tool rows', () {
    final bytes = _jsonl([
      // Bookkeeping the CLI writes around the conversation.
      {'type': 'mode', 'mode': 'normal'},
      {'type': 'file-history-snapshot', 'snapshot': <String, Object?>{}},
      {
        'type': 'user',
        'uuid': 'u1',
        'timestamp': '2026-11-09T10:00:00.000Z',
        'message': {'role': 'user', 'content': 'run the tests'},
      },
      {
        'type': 'assistant',
        'uuid': 'a1',
        'timestamp': '2026-11-09T10:00:01.000Z',
        'message': {
          'id': 'msg_1',
          'role': 'assistant',
          'content': [
            {'type': 'thinking', 'thinking': 'they want the suite'},
            {'type': 'text', 'text': 'Running them now.'},
            _toolUse('t1', 'Bash', {'command': 'flutter test\n--coverage'}),
          ],
        },
      },
      {
        'type': 'user',
        'uuid': 'u2',
        'message': {
          'role': 'user',
          'content': [
            {'type': 'tool_result', 'tool_use_id': 't1', 'content': 'ok\n'},
          ],
        },
      },
      // A subagent's own conversation, not this one.
      {
        'type': 'assistant',
        'uuid': 'a2',
        'isSidechain': true,
        'message': {
          'id': 'msg_2',
          'content': [
            {'type': 'text', 'text': 'sidechain noise'},
          ],
        },
      },
      // Hook bookkeeping, not conversation.
      {'type': 'system', 'subtype': 'stop_hook_summary', 'hookCount': 2},
    ]);

    final rows = parser.parse(bytes);

    expect(rows.map((row) => row.kind), [
      ChatTranscriptRowKind.user,
      ChatTranscriptRowKind.thought,
      ChatTranscriptRowKind.assistant,
      ChatTranscriptRowKind.tool,
    ]);
    expect(rows[0].text, 'run the tests');
    expect(rows[0].at, DateTime.utc(2026, 11, 9, 10));
    expect(rows[1].text, 'they want the suite');
    expect(rows[2].text, 'Running them now.');
    expect(rows[3].toolName, 'Bash');
    // First line only: a multi-line command is still one row header.
    expect(rows[3].detail, 'flutter test');
    expect(rows[3].running, isFalse);
    expect(rows[3].text, 'ok');
  });

  test('a tool call with no result yet stays running', () {
    final rows = parser.parse(
      _jsonl([
        {
          'type': 'assistant',
          'message': {
            'id': 'msg_1',
            'content': [
              _toolUse('t9', 'Read', {'file_path': 'lib/main.dart'}),
            ],
          },
        },
      ]),
    );

    expect(rows.single.kind, ChatTranscriptRowKind.tool);
    expect(rows.single.running, isTrue);
    expect(rows.single.detail, 'lib/main.dart');
  });

  test('a streaming rewrite of one message does not duplicate rows', () {
    Map<String, Object?> assistant(List<Object?> blocks) => {
      'type': 'assistant',
      'message': {'id': 'msg_1', 'content': blocks},
    };
    final bytes = _jsonl([
      assistant([
        {'type': 'text', 'text': 'Hel'},
      ]),
      // Same message id, same block run, longer text: the last write wins.
      assistant([
        {'type': 'text', 'text': 'Hello'},
      ]),
      // A second block run appends a second paragraph.
      assistant([
        {'type': 'text', 'text': 'Hello'},
        {'type': 'text', 'text': 'world'},
      ]),
    ]);

    final rows = parser.parse(bytes);

    expect(rows, hasLength(1));
    expect(rows.single.text, 'Hello\n\nworld');
  });

  test('a failing tool_result marks the row failed and it stays failed', () {
    Map<String, Object?> assistant() => {
      'type': 'assistant',
      'message': {
        'id': 'msg_1',
        'role': 'assistant',
        'content': [
          _toolUse('t1', 'Bash', {'command': 'false'}),
        ],
      },
    };
    final rows = parser.parse(
      _jsonl([
        assistant(),
        {
          'type': 'user',
          'uuid': 'u1',
          'message': {
            'role': 'user',
            'content': [
              {
                'type': 'tool_result',
                'tool_use_id': 't1',
                'is_error': true,
                'content': 'exit 1',
              },
            ],
          },
        },
        // The same assistant message is rewritten while the turn streams.
        assistant(),
      ]),
    );

    final tool = rows.single;
    expect(tool.kind, ChatTranscriptRowKind.tool);
    expect(tool.failed, isTrue);
    expect(tool.running, isFalse);
    expect(tool.text, 'exit 1');
  });

  test('a successful tool_result leaves failed off', () {
    final rows = parser.parse(
      _jsonl([
        {
          'type': 'assistant',
          'message': {
            'id': 'msg_1',
            'content': [
              _toolUse('t1', 'Bash', {'command': 'true'}),
            ],
          },
        },
        {
          'type': 'user',
          'message': {
            'role': 'user',
            'content': [
              {'type': 'tool_result', 'tool_use_id': 't1', 'content': 'ok'},
            ],
          },
        },
      ]),
    );

    expect(rows.single.failed, isFalse);
    expect(rows.single.durationMs, isNull);
  });

  test(
    'consecutive text blocks read as one paragraph run, tools split them',
    () {
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'assistant',
            'message': {
              'id': 'msg_1',
              'content': [
                {'type': 'text', 'text': 'first'},
                {'type': 'text', 'text': 'second'},
                _toolUse('t1', 'Grep', {'pattern': 'TODO'}),
                {'type': 'text', 'text': 'third'},
              ],
            },
          },
        ]),
      );

      expect(rows.map((row) => row.kind), [
        ChatTranscriptRowKind.assistant,
        ChatTranscriptRowKind.tool,
        ChatTranscriptRowKind.assistant,
      ]);
      expect(rows[0].text, 'first\n\nsecond');
      expect(rows[2].text, 'third');
      expect(rows[1].detail, 'TODO');
    },
  );

  test('meta and empty prompts are dropped', () {
    final rows = parser.parse(
      _jsonl([
        {
          'type': 'user',
          'isMeta': true,
          'message': {'content': 'caveat: system injected'},
        },
        {
          'type': 'user',
          'message': {'content': '   '},
        },
        {
          'type': 'user',
          'message': {
            'content': [
              {'type': 'tool_result', 'tool_use_id': 'gone', 'content': 'x'},
            ],
          },
        },
      ]),
    );

    expect(rows, isEmpty);
  });

  test('compaction becomes a notice row', () {
    final rows = parser.parse(
      _jsonl([
        {'type': 'system', 'subtype': 'compact_boundary', 'uuid': 's1'},
      ]),
    );

    expect(rows.single.kind, ChatTranscriptRowKind.notice);
    expect(rows.single.text, 'compacted');
  });

  test('long tool output is clipped instead of dominating the transcript', () {
    final rows = parser.parse(
      _jsonl([
        {
          'type': 'assistant',
          'message': {
            'id': 'msg_1',
            'content': [
              _toolUse('t1', 'Bash', {'command': 'cat big.log'}),
            ],
          },
        },
        {
          'type': 'user',
          'message': {
            'content': [
              {
                'type': 'tool_result',
                'tool_use_id': 't1',
                'content': 'x' * 9000,
              },
            ],
          },
        },
      ]),
    );

    expect(rows.single.text.length, lessThanOrEqualTo(4001));
  });

  group('Codex rollouts', () {
    final parser = chatTranscriptParserFor(AgentCliFamily.codex);
    List<ChatTranscriptRow> fixture(String name) => parser!.parse(
      File('test/fixtures/session_history/codex/$name.jsonl').readAsBytesSync(),
    );

    test('skips environment, developer and completion echoes', () {
      final rows = fixture('basic');
      expect(rows.map((r) => r.text), [
        'list files',
        'a.txt\nb.txt',
        'Here are the files.',
      ]);
      expect(rows[1].detail, 'ls');
      expect(rows[1].running, isFalse);
    });

    test('pairs tool calls and renders public reasoning summaries', () {
      final rows = fixture('reasoning_and_tools');
      expect(rows.map((r) => r.kind), [
        ChatTranscriptRowKind.user,
        ChatTranscriptRowKind.thought,
        ChatTranscriptRowKind.tool,
        ChatTranscriptRowKind.assistant,
      ]);
      expect(rows[2].toolName, 'shell_command');
      expect(rows[2].text, contains('/tmp/demo'));
    });

    test(
      'keeps repeated turns but collapses duplicate event and item records',
      () {
        final turn = [
          {
            'type': 'response_item',
            'payload': {
              'type': 'message',
              'role': 'user',
              'content': [
                {'type': 'input_text', 'text': 'hi'},
              ],
            },
          },
          {
            'type': 'event_msg',
            'payload': {'type': 'user_message', 'message': 'hi'},
          },
          {
            'type': 'event_msg',
            'payload': {'type': 'agent_message', 'message': 'ok'},
          },
          {
            'type': 'response_item',
            'payload': {
              'type': 'message',
              'role': 'assistant',
              'content': [
                {'type': 'output_text', 'text': 'ok'},
              ],
            },
          },
        ];
        final rows = parser!.parse(
          _jsonl([
            ...turn,
            ...turn,
            {
              'type': 'response_item',
              'payload': {
                'type': 'custom_tool_call',
                'name': 'apply_patch',
                'call_id': 'c',
              },
            },
          ]),
        );
        expect(rows.map((r) => r.text), ['hi', 'ok', 'hi', 'ok', '']);
        expect(rows.map((r) => r.id).toSet(), hasLength(5));
        expect(rows.last.running, isTrue);
      },
    );

    test(
      'a tool result record flags failures and durations only when given',
      () {
        final rows = parser!.parse(
          _jsonl([
            {
              'type': 'response_item',
              'timestamp': '2026-11-09T10:00:00.000Z',
              'payload': {
                'type': 'function_call',
                'name': 'shell_command',
                'call_id': 'c1',
                'arguments': '{"command":"false"}',
              },
            },
            {
              'type': 'response_item',
              'payload': {
                'type': 'function_call_output',
                'call_id': 'c1',
                'status': 'failed',
                'durationMs': 1800,
                'output': 'exit 1',
              },
            },
            {
              'type': 'response_item',
              'payload': {
                'type': 'custom_tool_call',
                'name': 'apply_patch',
                'call_id': 'c2',
              },
            },
            {
              'type': 'response_item',
              'payload': {
                'type': 'custom_tool_call_output',
                'call_id': 'c2',
                'output': 'done',
              },
            },
          ]),
        );

        expect(rows[0].failed, isTrue);
        expect(rows[0].durationMs, 1800);
        expect(rows[0].running, isFalse);
        // No failure marker in the payload: stay optimistic, no invented timing.
        expect(rows[1].failed, isFalse);
        expect(rows[1].durationMs, isNull);
      },
    );
  });

  test('every supported store has a reader', () {
    expect(chatTranscriptParserFor(AgentCliFamily.opencode), isNotNull);
    expect(chatTranscriptParserFor(AgentCliFamily.claude), isNotNull);
    expect(chatTranscriptParserFor(AgentCliFamily.qoder), isNotNull);
    expect(chatTranscriptParserFor(AgentCliFamily.pi), isNotNull);
    expect(chatTranscriptParserFor(AgentCliFamily.ohMyPi), isNotNull);
  });

  group('pi store', () {
    const pi = PiChatTranscriptParser();

    test('reads a turn as prompt, thought, answer, and tool rows', () {
      final rows = pi.parse(
        _jsonl([
          {
            'type': 'session',
            'version': 3,
            'id': '01a1c072-1d3c-73e6-b7c7-f72c319f58d1',
            'timestamp': '2026-11-09T13:14:26.493Z',
            'cwd': r'D:\git\teampilot',
          },
          {'type': 'model_change', 'id': 'm0', 'provider': 'magpie'},
          {
            'type': 'message',
            'id': 'c1',
            'timestamp': '2026-11-09T13:14:41.482Z',
            'message': {
              'role': 'system',
              'content': 'You are a coding assistant',
            },
          },
          {
            'type': 'message',
            'id': 'c2',
            'timestamp': '2026-11-09T13:14:50.000Z',
            'message': {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': 'run the tests'},
              ],
            },
          },
          {
            'type': 'message',
            'id': 'c3',
            'timestamp': '2026-11-09T13:14:51.000Z',
            'message': {
              'role': 'assistant',
              'content': [
                {'type': 'thinking', 'thinking': 'they want the suite'},
                {'type': 'text', 'text': 'Running them now.'},
                {
                  'type': 'toolCall',
                  'id': 'call_1',
                  'name': 'bash',
                  'arguments': {'command': 'flutter test'},
                },
              ],
            },
          },
          {
            'type': 'message',
            'id': 'c4',
            'timestamp': '2026-11-09T13:14:53.000Z',
            'message': {
              'role': 'toolResult',
              'toolCallId': 'call_1',
              'toolName': 'bash',
              'isError': false,
              'content': [
                {'type': 'text', 'text': 'All tests passed!'},
              ],
            },
          },
        ]),
      );

      expect(rows.map((r) => r.kind), [
        ChatTranscriptRowKind.user,
        ChatTranscriptRowKind.thought,
        ChatTranscriptRowKind.assistant,
        ChatTranscriptRowKind.tool,
      ]);
      expect(rows.first.text, 'run the tests');
      expect(rows[1].text, 'they want the suite');
      expect(rows[2].text, 'Running them now.');
      expect(rows.last.toolName, 'bash');
      expect(rows.last.detail, 'flutter test');
      expect(rows.last.text, 'All tests passed!');
      expect(rows.last.running, isFalse);
      expect(rows.first.at, DateTime.utc(2026, 11, 9, 13, 14, 50));
    });

    test('a tool call with no result is still running', () {
      final rows = pi.parse(
        _jsonl([
          {
            'type': 'message',
            'id': 'c1',
            'message': {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': 'list files'},
              ],
            },
          },
          {
            'type': 'message',
            'id': 'c2',
            'message': {
              'role': 'assistant',
              'content': [
                {
                  'type': 'toolCall',
                  'id': 'call_9',
                  'name': 'bash',
                  'arguments': {'command': 'ls'},
                },
              ],
            },
          },
        ]),
      );

      expect(rows.last.kind, ChatTranscriptRowKind.tool);
      expect(rows.last.running, isTrue);
    });

    test('compaction shows as a notice, not as conversation', () {
      final rows = pi.parse(
        _jsonl([
          {'type': 'compaction', 'id': 'k1', 'summary': 'earlier work'},
        ]),
      );

      expect(rows.single.kind, ChatTranscriptRowKind.notice);
      expect(rows.single.text, 'compacted');
    });

    test('very long tool output is clipped', () {
      final rows = pi.parse(
        _jsonl([
          {
            'type': 'message',
            'id': 'c2',
            'message': {
              'role': 'assistant',
              'content': [
                {
                  'type': 'toolCall',
                  'id': 'call_1',
                  'name': 'bash',
                  'arguments': {'command': 'cat huge'},
                },
              ],
            },
          },
          {
            'type': 'message',
            'id': 'c3',
            'message': {
              'role': 'toolResult',
              'toolCallId': 'call_1',
              'content': [
                {'type': 'text', 'text': 'x' * 9000},
              ],
            },
          },
        ]),
      );

      expect(rows.single.text.length, lessThanOrEqualTo(4001));
    });

    test('a failing toolResult marks the row failed', () {
      final rows = pi.parse(
        _jsonl([
          {
            'type': 'message',
            'id': 'c1',
            // epoch seconds, as pi writes them
            'timestamp': 1763000001,
            'message': {
              'role': 'assistant',
              'content': [
                {
                  'type': 'toolCall',
                  'id': 'call_1',
                  'name': 'bash',
                  'arguments': {'command': 'false'},
                },
              ],
            },
          },
          {
            'type': 'message',
            'id': 'c2',
            // epoch milliseconds
            'timestamp': 1763000002000,
            'message': {
              'role': 'toolResult',
              'toolCallId': 'call_1',
              'isError': true,
              'content': [
                {'type': 'text', 'text': 'exit 1'},
              ],
            },
          },
        ]),
      );

      final tool = rows.single;
      expect(tool.failed, isTrue);
      expect(tool.running, isFalse);
      expect(tool.text, 'exit 1');
      expect(
        tool.at,
        DateTime.fromMillisecondsSinceEpoch(1763000001000, isUtc: true),
      );
    });

    test('an empty failing toolResult still marks the row failed', () {
      final rows = pi.parse(
        _jsonl([
          {
            'type': 'message',
            'id': 'c1',
            'message': {
              'role': 'assistant',
              'content': [
                {'type': 'toolCall', 'id': 'call_1', 'name': 'bash'},
              ],
            },
          },
          {
            'type': 'message',
            'id': 'c2',
            'message': {
              'role': 'toolResult',
              'toolCallId': 'call_1',
              'isError': true,
              'content': <Object?>[],
            },
          },
        ]),
      );

      expect(rows.single.failed, isTrue);
      expect(rows.single.running, isFalse);
    });

    test('parseMessage takes its timestamp from the message itself', () {
      final rows = pi.parseMessage({
        'role': 'assistant',
        'timestamp': 1763000001500,
        'content': [
          {'type': 'text', 'text': 'hi'},
        ],
      }, 'rpc-1');

      expect(
        rows.single.at,
        DateTime.fromMillisecondsSinceEpoch(1763000001500, isUtc: true),
      );
    });

    test('parseHistory keeps a failing toolResult failed', () {
      final rows = pi.parseHistory([
        {
          'role': 'assistant',
          'timestamp': 1763000001000,
          'content': [
            {'type': 'toolCall', 'id': 't', 'name': 'bash', 'arguments': {}},
          ],
        },
        {
          'role': 'toolResult',
          'toolCallId': 't',
          'isError': true,
          'content': 'boom',
        },
      ]);

      expect(rows.single.failed, isTrue);
      expect(rows.single.running, isFalse);
      expect(rows.single.text, 'boom');
    });
  });

  group('structured interruption', () {
    const pi = PiChatTranscriptParser();

    test(
      'Claude explicit tool_result interruption is distinct from failure',
      () {
        final rows = parser.parse(
          _jsonl([
            {
              'type': 'assistant',
              'message': {
                'id': 'msg_1',
                'content': [
                  _toolUse('t1', 'Bash', {'command': 'sleep 60'}),
                ],
              },
            },
            {
              'type': 'user',
              'uuid': 'u1',
              'toolUseResult': {'interrupted': true, 'durationMs': 2400},
              'message': {
                'role': 'user',
                'content': [
                  {
                    'type': 'tool_result',
                    'tool_use_id': 't1',
                    'interrupted': true,
                    'content': 'Command aborted',
                  },
                ],
              },
            },
          ]),
        );

        final tool = rows.single;
        expect(tool.failed, isFalse);
        expect(tool.interrupted, isTrue);
        expect(tool.running, isFalse);
        expect(tool.durationMs, 2400);
        expect(tool.text, 'Command aborted');
      },
    );

    test('Claude failure wins over an interruption marker', () {
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'assistant',
            'message': {
              'id': 'msg_1',
              'content': [
                _toolUse('t1', 'Bash', {'command': 'false'}),
              ],
            },
          },
          {
            'type': 'user',
            'message': {
              'content': [
                {
                  'type': 'tool_result',
                  'tool_use_id': 't1',
                  'is_error': true,
                  'status': 'aborted',
                  'durationMs': 1800,
                  'content': 'exit 1',
                },
              ],
            },
          },
        ]),
      );

      expect(rows.single.failed, isTrue);
      expect(rows.single.interrupted, isFalse);
      expect(rows.single.running, isFalse);
      expect(rows.single.durationMs, 1800);
    });

    test('Claude output text mentioning abort is not an interruption', () {
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'assistant',
            'message': {
              'id': 'msg_1',
              'content': [
                _toolUse('t1', 'Bash', {'command': 'echo aborted'}),
              ],
            },
          },
          {
            'type': 'user',
            'message': {
              'content': [
                {
                  'type': 'tool_result',
                  'tool_use_id': 't1',
                  'content': 'Command aborted',
                },
              ],
            },
          },
        ]),
      );

      expect(rows.single.failed, isFalse);
      expect(rows.single.interrupted, isFalse);
      expect(rows.single.running, isFalse);
    });

    test('Claude reused tool ids keep distinct calls and pair in order', () {
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'assistant',
            'message': {
              'id': 'm1',
              'content': [
                _toolUse('t1', 'Bash', {'command': 'first'}),
              ],
            },
          },
          {
            'type': 'assistant',
            'message': {
              'id': 'm2',
              'content': [
                _toolUse('t1', 'Bash', {'command': 'second'}),
              ],
            },
          },
          {
            'type': 'user',
            'message': {
              'content': [
                {
                  'type': 'tool_result',
                  'tool_use_id': 't1',
                  'interrupted': true,
                  'content': 'one',
                },
              ],
            },
          },
          {
            'type': 'user',
            'message': {
              'content': [
                {'type': 'tool_result', 'tool_use_id': 't1', 'content': 'two'},
              ],
            },
          },
        ]),
      );

      expect(rows, hasLength(2));
      expect(rows.map((r) => r.id).toSet(), hasLength(2));
      expect(rows[0].text, 'one');
      expect(rows[0].interrupted, isTrue);
      expect(rows[0].running, isFalse);
      expect(rows[1].text, 'two');
      expect(rows[1].interrupted, isFalse);
      expect(rows[1].running, isFalse);
    });

    test(
      'Pi structured interruption carries duration and stays non-failed',
      () {
        final rows = pi.parse(
          _jsonl([
            {
              'type': 'message',
              'id': 'c1',
              'message': {
                'role': 'assistant',
                'content': [
                  {
                    'type': 'toolCall',
                    'id': 'call_1',
                    'name': 'bash',
                    'arguments': {'command': 'sleep 60'},
                  },
                ],
              },
            },
            {
              'type': 'message',
              'id': 'c2',
              'message': {
                'role': 'toolResult',
                'toolCallId': 'call_1',
                'status': 'aborted',
                'durationMs': 3200,
                'content': <Object?>[],
              },
            },
          ]),
        );

        expect(rows.single.failed, isFalse);
        expect(rows.single.interrupted, isTrue);
        expect(rows.single.running, isFalse);
        expect(rows.single.durationMs, 3200);
      },
    );

    test(
      'Pi isError with aborted output text stays failed and not interrupted',
      () {
        final rows = pi.parse(
          _jsonl([
            {
              'type': 'message',
              'id': 'c1',
              'message': {
                'role': 'assistant',
                'content': [
                  {'type': 'toolCall', 'id': 'call_1', 'name': 'bash'},
                ],
              },
            },
            {
              'type': 'message',
              'id': 'c2',
              'message': {
                'role': 'toolResult',
                'toolCallId': 'call_1',
                'isError': true,
                'content': [
                  {'type': 'text', 'text': 'Command aborted'},
                ],
              },
            },
          ]),
        );

        expect(rows.single.failed, isTrue);
        expect(rows.single.interrupted, isFalse);
        expect(rows.single.running, isFalse);
      },
    );

    test('Pi aborted assistant stop reason interrupts open calls', () {
      final rows = pi.parse(
        _jsonl([
          {
            'type': 'message',
            'id': 'c1',
            'message': {
              'role': 'assistant',
              'stopReason': 'toolUse',
              'content': [
                {'type': 'toolCall', 'id': 'call_1', 'name': 'bash'},
              ],
            },
          },
          {
            'type': 'message',
            'id': 'c2',
            'message': {
              'role': 'assistant',
              'stopReason': 'aborted',
              'content': <Object?>[],
            },
          },
        ]),
      );

      expect(rows.single.failed, isFalse);
      expect(rows.single.interrupted, isTrue);
      expect(rows.single.running, isFalse);
    });

    test('Pi parseHistory keeps interruption, duration and repeated ids', () {
      final rows = pi.parseHistory([
        {
          'role': 'assistant',
          'content': [
            {'type': 'toolCall', 'id': 't', 'name': 'bash', 'arguments': {}},
          ],
        },
        {
          'role': 'toolResult',
          'toolCallId': 't',
          'status': 'cancelled',
          'durationMs': 1500,
          'content': 'first cancelled',
        },
        {
          'role': 'assistant',
          'content': [
            {'type': 'toolCall', 'id': 't', 'name': 'bash', 'arguments': {}},
          ],
        },
        {'role': 'toolResult', 'toolCallId': 't', 'content': 'second ok'},
      ]);

      expect(rows, hasLength(2));
      expect(rows.map((r) => r.id).toSet(), hasLength(2));
      expect(rows[0].interrupted, isTrue);
      expect(rows[0].failed, isFalse);
      expect(rows[0].durationMs, 1500);
      expect(rows[0].text, 'first cancelled');
      expect(rows[0].running, isFalse);
      expect(rows[1].interrupted, isFalse);
      expect(rows[1].text, 'second ok');
      expect(rows[1].running, isFalse);
    });

    test('Codex explicit result status is interrupted, not failed', () {
      final parser = chatTranscriptParserFor(AgentCliFamily.codex)!;
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call',
              'name': 'shell_command',
              'call_id': 'c1',
              'arguments': '{"command":"sleep 60"}',
            },
          },
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call_output',
              'call_id': 'c1',
              'status': 'interrupted',
              'durationMs': 4100,
              'output': '',
            },
          },
        ]),
      );

      expect(rows.single.failed, isFalse);
      expect(rows.single.interrupted, isTrue);
      expect(rows.single.running, isFalse);
      expect(rows.single.durationMs, 4100);
    });

    test('Codex turn_aborted interrupts open tools and failure wins', () {
      final parser = chatTranscriptParserFor(AgentCliFamily.codex)!;
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call',
              'name': 'shell_command',
              'call_id': 'open',
              'arguments': '{"command":"sleep 60"}',
            },
          },
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call',
              'name': 'shell_command',
              'call_id': 'failed',
              'arguments': '{"command":"false"}',
            },
          },
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call_output',
              'call_id': 'failed',
              'status': 'failed',
              'output': 'exit 1',
            },
          },
          {
            'type': 'event_msg',
            'payload': {
              'type': 'turn_aborted',
              'turn_id': 'turn',
              'reason': 'interrupted',
              'duration_ms': 26497,
            },
          },
        ]),
      );

      expect(rows[0].interrupted, isTrue);
      expect(rows[0].failed, isFalse);
      expect(rows[0].running, isFalse);
      expect(rows[0].durationMs, isNull);
      expect(rows[1].failed, isTrue);
      expect(rows[1].interrupted, isFalse);
    });

    test('Codex duplicate call ids stay distinct and replay keeps state', () {
      final parser = chatTranscriptParserFor(AgentCliFamily.codex)!;
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'response_item',
            'timestamp': '2026-11-09T10:00:00.000Z',
            'payload': {
              'type': 'function_call',
              'name': 'shell_command',
              'call_id': 'same',
              'arguments': '{"command":"one"}',
            },
          },
          // Replay of the still-open call record: no duplicate row.
          {
            'type': 'response_item',
            'timestamp': '2026-11-09T10:00:00.100Z',
            'payload': {
              'type': 'function_call',
              'name': 'shell_command',
              'call_id': 'same',
              'arguments': '{"command":"one"}',
            },
          },
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call_output',
              'call_id': 'same',
              'status': 'cancelled',
              'output': 'one stopped',
            },
          },
          // The same provider id reused later is a new, distinct call.
          {
            'type': 'response_item',
            'timestamp': '2026-11-09T10:01:00.000Z',
            'payload': {
              'type': 'function_call',
              'name': 'shell_command',
              'call_id': 'same',
              'arguments': '{"command":"two"}',
            },
          },
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call_output',
              'call_id': 'same',
              'output': 'two ok',
            },
          },
        ]),
      );

      expect(rows, hasLength(2));
      expect(rows.map((r) => r.id).toSet(), hasLength(2));
      expect(rows[0].text, 'one stopped');
      expect(rows[0].interrupted, isTrue);
      expect(rows[0].failed, isFalse);
      expect(rows[0].running, isFalse);
      expect(rows[1].text, 'two ok');
      expect(rows[1].interrupted, isFalse);
      expect(rows[1].running, isFalse);
    });

    test('Codex output text mentioning abort is not an interruption', () {
      final parser = chatTranscriptParserFor(AgentCliFamily.codex)!;
      final rows = parser.parse(
        _jsonl([
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call',
              'name': 'shell_command',
              'call_id': 'c1',
              'arguments': '{"command":"echo aborted"}',
            },
          },
          {
            'type': 'response_item',
            'payload': {
              'type': 'function_call_output',
              'call_id': 'c1',
              'output': 'aborted',
            },
          },
        ]),
      );

      expect(rows.single.interrupted, isFalse);
      expect(rows.single.failed, isFalse);
      expect(rows.single.running, isFalse);
    });
  });

  test('rows round-trip through the wire form', () {
    final row = ChatTranscriptRow(
      id: 'msg_1#tool:t1',
      kind: ChatTranscriptRowKind.tool,
      toolName: 'Edit',
      detail: 'lib/main.dart',
      text: 'ok',
      running: true,
      at: DateTime.fromMillisecondsSinceEpoch(1763000000000, isUtc: true),
    );

    expect(ChatTranscriptRow.fromJson(row.toJson()), row);
  });

  test('tool failure and duration round-trip and stick', () {
    final row = ChatTranscriptRow(
      id: 'msg_1#tool:t1',
      kind: ChatTranscriptRowKind.tool,
      toolName: 'Bash',
      detail: 'flutter test',
      text: 'exit 1',
      failed: true,
      durationMs: 2500,
      at: DateTime.fromMillisecondsSinceEpoch(1763000000000, isUtc: true),
    );

    final restored = ChatTranscriptRow.fromJson(row.toJson());
    expect(restored, row);
    expect(restored.hashCode, row.hashCode);
    expect(restored.failed, isTrue);
    expect(restored.durationMs, 2500);

    // A later update cannot un-fail the row nor lose a known duration.
    final later = restored.copyWith(
      text: 'late output',
      running: false,
      failed: false,
      durationMs: 20,
    );
    expect(later.failed, isTrue);
    expect(later.durationMs, 2500);
    expect(later.text, 'late output');
    expect(later == restored, isFalse);
  });

  test('subsecond durations are unknown, not measurements', () {
    const row = ChatTranscriptRow(
      id: 'r',
      kind: ChatTranscriptRowKind.tool,
      durationMs: 999,
    );

    expect(row.toJson().containsKey('durationMs'), isFalse);
    expect(
      ChatTranscriptRow.fromJson({
        'id': 'r',
        'kind': 'tool',
        'durationMs': 999,
      }).durationMs,
      isNull,
    );
    expect(ChatTranscriptRow.normalizeDurationMs(1000), 1000);
    expect(ChatTranscriptRow.normalizeDurationMs(null), isNull);
    expect(ChatTranscriptRow.normalizeDurationMs('1000'), isNull);
  });
}
