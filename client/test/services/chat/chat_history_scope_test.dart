import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace.dart';
import 'package:teampilot/models/workspace_folder.dart';
import 'package:teampilot/services/chat/chat_history_scope.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_adapter.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_sessions.dart';
import 'package:teampilot/services/io/filesystem.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';

import '../../support/in_memory_filesystem.dart';

class _CountingFs extends InMemoryFilesystem {
  final scans = <String>[];
  @override
  Future<List<FsDirEntry>> listDirRecursive(String path) {
    scans.add(path);
    return super.listDirRecursive(path);
  }
}

class _BrokenAdapter implements AgentCliSessionAdapter {
  @override
  AgentCliFamily get family => AgentCliFamily.pi;
  @override
  Future<List<AgentCliSessionRecord>> listSessions(
    AgentCliSessionQuery query,
  ) async => throw StateError('unavailable');
}

void main() {
  final workspaces = [
    Workspace(
      workspaceId: 'a',
      createdAt: 1,
      display: 'Alpha',
      folders: const [
        WorkspaceFolder(path: r'D:\Work'),
        WorkspaceFolder(path: '/other', targetId: 'ssh:private'),
      ],
    ),
    Workspace(
      workspaceId: 'b',
      createdAt: 2,
      display: 'Beta',
      folders: const [
        WorkspaceFolder(path: 'd:/work/'),
        WorkspaceFolder(path: r'D:\other'),
        WorkspaceFolder(path: r'D:\work', targetId: 'wsl:Dev'),
        WorkspaceFolder(path: '/repo', targetId: 'wsl:Dev'),
        WorkspaceFolder(path: '/Repo', targetId: 'wsl:Dev'),
      ],
    ),
  ];
  test(
    'current directory comes first and Windows aliases merge across workspaces',
    () {
      final folders = chatHistoryFolders(
        target: RuntimeTarget.local(),
        directory: r'D:\Work',
        workspaceId: 'a',
        workspaces: workspaces,
        openPanes: [
          (workspaceId: 'b', directory: r'D:\other\branch'),
          (workspaceId: 'removed', directory: r'D:\gone'),
        ],
      );
      expect(folders.map((f) => f.directory), [
        r'D:\Work',
        r'D:\other',
        r'D:\other\branch',
      ]);
      expect(folders.first.workspaces, ['Alpha', 'Beta']);
    },
  );
  test(
    'WSL uses runtime paths and preserves POSIX case, skips other targets',
    () {
      final folders = chatHistoryFolders(
        target: RuntimeTarget.wsl('Dev'),
        directory: '/mnt/d/work',
        workspaceId: 'b',
        workspaces: workspaces,
      );
      expect(folders.map((f) => f.directory), [
        '/mnt/d/work',
        '/repo',
        '/Repo',
      ]);
    },
  );
  test(
    'search sorts across CLIs, removes duplicates and rejects invalid resume IDs',
    () {
      const folder = (directory: '/first', workspaces: ['Alpha']);
      const second = (directory: '/second', workspaces: ['Beta']);
      final first = AgentCliSessionRecord(
        family: AgentCliFamily.claude,
        sessionId: 'same',
        filePath: '/a',
        updatedAt: DateTime(2025),
      );
      final latest = AgentCliSessionRecord(
        family: AgentCliFamily.pi,
        sessionId: 'same',
        filePath: '/a',
        updatedAt: DateTime(2026),
      );
      const invalid = AgentCliSessionRecord(
        family: AgentCliFamily.codex,
        sessionId: 'bad id',
        filePath: '/ignored',
      );
      final entries = [
        (folder: folder, record: first),
        (folder: second, record: first),
        (folder: second, record: latest),
        (folder: second, record: invalid),
      ];
      expect(visibleChatHistory(entries, '', const {}).map((e) => e.record), [
        latest,
        first,
      ]);
      expect(
        visibleChatHistory(
          entries,
          'BETA',
          const {},
        ).map((e) => e.folder.directory),
        ['/second', '/second'],
      );
      expect(
        visibleChatHistory(entries, '/first', const {}).single.record,
        first,
      );
      expect(
        visibleChatHistory(entries, 'excerpt', {
          first: 'excerpt',
        }).single.folder.directory,
        '/first',
      );
    },
  );
  test(
    'Codex shared heads are scoped to one scan, with failure and cancellation isolation',
    () async {
      final fs = _CountingFs();
      final target = RuntimeTarget.local();
      for (final name in ['a', 'b']) {
        await fs.writeBytes(
          '/home/.codex/sessions/2026/12/24/$name.jsonl',
          utf8.encode(
            '{"type":"session_meta","payload":{"session_id":"$name","cwd":"/$name"}}\n',
          ),
        );
      }
      final service = AgentCliSessionService(
        resolveContext: (_) async => RuntimeContext(
          target: target,
          filesystem: fs,
          home: '/home',
          cwd: '/a',
          appDataRoot: '/app',
          paths: AppPaths('/app'),
        ),
        adapters: [const CodexAgentCliSessionAdapter(), _BrokenAdapter()],
      );
      final batches = await service.scanHistory(target, [
        '/a',
        '/b',
      ], () => false).toList();
      expect(batches.map((e) => e.records.single.sessionId), ['a', 'b']);
      expect(batches.every((e) => e.partial), isTrue);
      expect(fs.scans, ['/home/.codex/sessions']);
      var cancelled = false;
      await for (final batch in service.scanHistory(target, [
        '/b',
        '/a',
      ], () => cancelled)) {
        expect(batch.directory, '/b');
        cancelled = true;
      }
      expect(fs.scans.length, 2);
      final named = service.forProfile({'CODEX_HOME': '/isolated'});
      final result = await named.scanHistory(target, [
        '/a',
        '/b',
      ], () => false).toList();
      expect(result.every((b) => b.records.isEmpty), isTrue);
      expect(fs.scans.last, '/isolated/sessions');
    },
  );
}
