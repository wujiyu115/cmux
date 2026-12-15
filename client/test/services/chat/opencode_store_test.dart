import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_sessions.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';

void main() {
  test(
    'OpenCode database reads live WAL updates for the matching root session',
    () async {
      final temp = await Directory.systemTemp.createTemp('opencode_chat_');
      addTearDown(() => temp.delete(recursive: true));
      final root = await Directory(
        '${temp.path}/.local/share/opencode',
      ).create(recursive: true);
      final db = sqlite3.open('${root.path}/opencode.db');
      addTearDown(db.close);
      db.execute('''
      PRAGMA journal_mode=WAL;
      CREATE TABLE session(id TEXT, parent_id TEXT,directory TEXT,title TEXT,time_created INTEGER,time_updated INTEGER);
      CREATE TABLE message(id TEXT,session_id TEXT,time_created INTEGER,data TEXT);
      CREATE TABLE part(id TEXT,message_id TEXT,time_created INTEGER,data TEXT);
      INSERT INTO session VALUES('ses_a',NULL,'D:/work','title',1000,2000),('ses_b','ses_a','D:/work','child',2000,3000);
      INSERT INTO message VALUES('m','ses_a',1000,'{"role":"assistant"}');
      INSERT INTO part VALUES('p','m',1001,'{"type":"text","text":"partial"}');
    ''');
      final ctx = RuntimeContext(
        target: RuntimeTarget.local(),
        filesystem: LocalFilesystem(),
        home: temp.path,
        cwd: r'D:\work',
        appDataRoot: temp.path,
        paths: AppPaths(temp.path),
      );
      final reader = ChatTranscriptSession(
        paneId: '1',
        resolveContext: (_) async => ctx,
        target: () => ctx.target,
        directory: () => ctx.cwd,
        startedAt: DateTime.fromMillisecondsSinceEpoch(0),
        expectedFamily: AgentCliFamily.opencode,
        expectOwnSession: true,
      );
      addTearDown(reader.dispose);
      await reader.refreshNow();
      expect(reader.transcript.value.sessionId, 'ses_a');
      expect(reader.transcript.value.rows.single.text, 'partial');
      db.execute('UPDATE part SET data=?', [
        '{"type":"text","text":"complete"}',
      ]);
      await reader.refreshNow();
      expect(reader.transcript.value.rows.single.text, 'complete');
    },
  );
}
