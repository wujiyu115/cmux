import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_history_index.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_adapter.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';

import '../../support/in_memory_filesystem.dart';

void main() {
  test(
    'offline snapshot includes older days, isolates profiles and survives cancellation',
    () async {
      final root = await Directory.systemTemp.createTemp('tp-history');
      addTearDown(() => root.delete(recursive: true));
      final index = ChatHistoryIndex('${root.path}/index.db');
      final fs = InMemoryFilesystem();
      final target = RuntimeTarget.local();
      var offline = false;
      final service = AgentCliSessionService(
        adapters: [const CodexAgentCliSessionAdapter()],
        resolveContext: (_) async {
          if (offline) fail('offline search touched the CLI store');
          return RuntimeContext(
            target: target,
            filesystem: fs,
            home: '/home',
            cwd: '/a',
            appDataRoot: '/app',
            paths: AppPaths('/app'),
          );
        },
      );
      for (var day = 10; day < 16; day++) {
        await fs.writeBytes(
          '/home/.codex/sessions/2026/12/$day/$day.jsonl',
          utf8.encode(
            '{"type":"session_meta","payload":{"session_id":"day$day","cwd":"/a"}}\n'
            '{"type":"response_item","payload":{"type":"function_call","name":"tool","arguments":"private"}}\n'
            '{"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Hello 中文 %_$day"}]}}\n',
          ),
        );
      }
      expect(
        await service.listSessions(target: target, directory: '/a'),
        hasLength(3),
      );
      final progress = <int>[];
      await index.rebuild(service, target, ['/a'], () => false, progress.add);
      expect(progress.last, 6);
      var cancelled = false;
      await index.rebuild(
        service,
        target,
        ['/a'],
        () => cancelled,
        (_) => cancelled = true,
      );
      offline = true;
      const folder = (directory: '/a', workspaces: ['one']);
      final key = ChatHistoryIndex.scope(target, service, '/a');
      final reopened = ChatHistoryIndex(index.path);
      final data = await reopened.search({key: folder}, 'hello 中文 %_10');
      expect(data.entries, hasLength(6));
      expect(data.snippets.keys.single.sessionId, 'day10');
      expect(data.snippets.values.single, 'Hello 中文 %_10');
      expect(
        (await reopened.search({key: folder}, 'private')).snippets,
        isEmpty,
      );
      for (final isolated in [
        ChatHistoryIndex.scope(
          target,
          service.forProfile({'CODEX_HOME': '/custom'}),
          '/a',
        ),
        ChatHistoryIndex.scope(RuntimeTarget.wsl('dev'), service, '/a'),
        ChatHistoryIndex.scope(target, service, '/b'),
      ]) {
        expect(
          (await reopened.search({isolated: folder}, 'hello')).entries,
          isEmpty,
        );
      }
      reopened.clear([key]);
      expect((await reopened.search({key: folder}, '')).entries, isEmpty);
    },
  );
}
