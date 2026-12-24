import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/agent_usage.dart';
import 'package:teampilot/services/chat/chat_history_search.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_sessions.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';
import '../../support/in_memory_filesystem.dart';

void main() {
  test(
    'reported usage deduplicates thread snapshots inside one account only',
    () {
      UsageSource source(
        String? profile,
        String target,
        String id,
        int? count,
      ) => (
        target: target,
        profile: profile,
        pane: 'pane',
        snapshot: ChatTranscriptSnapshot(
          family: 'codex',
          sessionId: id,
          controls: ChatControls(totalTokens: count),
        ),
      );
      final totals = openChatUsage([
        source('work', 'local', 'one', 30),
        source('work', 'local', 'one', 20),
        source('work', 'local', 'two', 12),
        source(null, 'local', 'one', 7),
        source('work', 'wsl', 'one', 2),
        source('other', 'local', 'one', null),
      ]);
      expect(totals.values, unorderedEquals([42, 7, 2]));
    },
  );
  test(
    'search reads visible message text only and flags missing files',
    () async {
      final fs = InMemoryFilesystem();
      final target = RuntimeTarget.local();
      final service = AgentCliSessionService(
        resolveContext: (_) async => RuntimeContext(
          target: target,
          filesystem: fs,
          home: '/home',
          cwd: '/work',
          appDataRoot: '/app',
          paths: AppPaths('/app'),
        ),
      );
      const records = [
        AgentCliSessionRecord(
          family: AgentCliFamily.claude,
          sessionId: 'chat',
          filePath: '/a.jsonl',
        ),
        AgentCliSessionRecord(
          family: AgentCliFamily.claude,
          sessionId: 'missing',
          filePath: '/missing.jsonl',
        ),
      ];
      await fs.writeBytes(
        '/a.jsonl',
        utf8.encode(
          '{"type":"user","uuid":"hiddenmetadata","message":{"role":"user","content":"Needle in body"}}\n',
        ),
      );
      final result = await searchChatHistory(
        service,
        target,
        records,
        'needle',
        () => false,
      );
      expect(result.matches, {records.first});
      expect(result.partial, isTrue);
      expect(
        (await searchChatHistory(
          service,
          target,
          records,
          'hiddenmetadata',
          () => false,
        )).matches,
        isEmpty,
      );
      expect(
        (await searchChatHistory(
          service,
          target,
          records,
          'needle',
          () => true,
        )).matches,
        isEmpty,
      );
    },
  );
}
