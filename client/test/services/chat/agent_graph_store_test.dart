import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_store.dart';
import 'package:teampilot/services/chat/agent_graph_summary.dart';
import 'package:teampilot/services/chat/agent_task_board.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';

class _Worker extends Mock implements RpcChat {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late _Worker worker;
  late ValueNotifier<ChatTranscriptSnapshot> state;
  late List<String> prompts;
  AgentTaskBoard board([String home = 'local']) {
    final result = AgentTaskBoard((id) => id == 'pane' ? worker : null)
      ..bindGraphStore(AgentGraphStore(prefs, home));
    addTearDown(result.dispose);
    return result;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    state = ValueNotifier(
      const ChatTranscriptSnapshot(controls: ChatControls(ready: true)),
    );
    addTearDown(state.dispose);
    prompts = [];
    worker = _Worker();
    when(() => worker.transcript).thenReturn(state);
    when(() => worker.directory).thenReturn('/private-dir');
    when(
      () => worker.dispatchConfirmed(
        any(),
        any(),
        requestId: any(named: 'requestId'),
      ),
    ).thenAnswer((call) {
      prompts.add(call.positionalArguments[1] as String);
      state.value = const ChatTranscriptSnapshot(
        busy: true,
        controls: ChatControls(ready: true),
      );
      return true;
    });
  });
  test(
    'storage is opt-in, isolated by home and workspace and removable',
    () async {
      final b = board();
      final g = b.graphFor('a/b');
      g.add(title: 'local', prompt: 'do something', workerId: 'pane');
      await b.flushGraphs();
      expect(prefs.getKeys(), isEmpty);
      g.setPersistent(true);
      g.setConcurrency(6);
      await b.flushGraphs();
      expect(board('other').graphOf('a/b'), isNull);
      expect(board().graphOf('b'), isNull);
      final saved = board().graphOf('a/b')!;
      expect(saved.restored, isTrue);
      expect(saved.maxConcurrency, 6);
      expect(saved.tasks.single.prompt, 'do something');
      expect(saved.tasks.single.workerId, isNull);
      g.add(title: 'unsaved', prompt: 'queued write');
      g.setPersistent(false);
      await b.flushGraphs();
      expect(prefs.getKeys(), isEmpty);
    },
  );
  test(
    'an interrupted attempt is not replayed and requires reassign, retry and approval',
    () async {
      final b = board();
      final g = b.graphFor('w')..setPersistent(true);
      final id = g.add(
        title: 'gate',
        prompt: 'approval',
        workerId: 'pane',
        requireApproval: true,
      )!;
      await g.start();
      expect(prompts, isEmpty);
      expect(g.approve(id), isTrue);
      expect(prompts, ['approval']);
      await b.flushGraphs();
      final raw = prefs.getString(prefs.getKeys().single)!;
      expect(raw, isNot(contains('pane')));
      expect(raw, isNot(contains('/private-dir')));
      final restored = board().graphOf('w')!;
      final task = restored.task(id)!;
      expect(restored.stopped, isTrue);
      expect(task.status, AgentNodeStatus.failed);
      expect(task.lastAttempt!.outcome, AgentAttemptOutcome.unconfirmed);
      expect(task.workerId, isNull);
      state.value = const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true),
      );
      restored.assign(id, 'pane');
      await restored.start();
      expect(restored.restored, isFalse);
      expect(prompts, hasLength(1));
      expect(restored.retry(id), isTrue);
      expect(task.awaitingApproval, isTrue);
      expect(prompts, hasLength(1));
      expect(restored.approve(id), isTrue);
      expect(task.attempts.last.number, 2);
      expect(prompts, hasLength(2));
      expect(restored.add(title: 'new', prompt: 'prompt'), isNot(id));
    },
  );
  test(
    'only explicitly requested visible results survive, no tools, errors or old replies',
    () async {
      final b = board();
      final g = b.graphFor('w')..setPersistent(true);
      final id = g.add(title: 'parent', prompt: 'start', workerId: 'pane')!;
      await g.start();
      state.value = const ChatTranscriptSnapshot(
        controls: ChatControls(
          ready: true,
          turnOutcome: 'completed',
          error: 'privateNotice',
        ),
        rows: [
          ChatTranscriptRow(
            id: 'internal',
            kind: ChatTranscriptRowKind.thought,
            text: 'privateThought',
          ),
          ChatTranscriptRow(
            id: 'raw',
            kind: ChatTranscriptRowKind.tool,
            text: 'privateTool',
          ),
          ChatTranscriptRow(
            id: 'answer',
            kind: ChatTranscriptRowKind.assistant,
            text: 'visible result',
          ),
        ],
      );
      await b.flushGraphs();
      String data() => prefs.getString(prefs.getKeys().single)!;
      expect(data(), isNot(contains('visible result')));
      g.pause();
      final child = g.add(
        title: 'child',
        prompt: 'check',
        dependsOn: [id],
        includeSummaries: true,
      )!;
      await b.flushGraphs();
      expect(data(), contains('visible result'));
      expect(data(), isNot(contains('private')));
      final recovered = board().graphOf('w')!;
      recovered.assign(child, 'pane');
      await recovered.start();
      expect(prompts.last, startsWith('check'));
      expect(prompts.last, contains('visible result'));
      expect(prompts.last, isNot(contains('private')));
    },
  );
  test(
    'reject malformed graph as a unit without dispatch or silently overwriting it',
    () async {
      final b = board();
      final g = b.graphFor('w')..setPersistent(true);
      final id = g.add(title: 'one', prompt: 'one')!;
      final id2 = g.add(title: 'two', prompt: 'two', dependsOn: [id])!;
      await b.flushGraphs();
      final key = prefs.getKeys().single;
      final data = jsonDecode(prefs.getString(key)!) as Map;
      data['tasks'][0]['dependsOn'] = [id2];
      final corrupt = jsonEncode(data);
      await prefs.setString(key, corrupt);
      final other = board();
      final invalid = other.graphOf('w')!;
      expect(invalid.saveFailed, isTrue);
      expect(invalid.tasks, isEmpty);
      expect(invalid.persistent, isFalse);
      await other.flushGraphs();
      expect(prefs.getString(key), corrupt);
      expect(prompts, isEmpty);
    },
  );
  test(
    'summary truncation preserves surrogate pairs and excludes the previous reply',
    () {
      final after = ChatTranscriptSnapshot(
        rows: [
          ChatTranscriptRow(
            id: 'a',
            kind: ChatTranscriptRowKind.assistant,
            text: '${'a' * 1198}🚀tail',
          ),
        ],
      );
      expect(graphResultSummary(after, after), isNull);
      final value = graphResultSummary(const ChatTranscriptSnapshot(), after)!;
      expect(value, '${'a' * 1198}…');
      expect(utf8.decode(utf8.encode(value)), value);
    },
  );
}
