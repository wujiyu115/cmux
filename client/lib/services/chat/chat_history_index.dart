import 'dart:convert';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../models/runtime_target.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import 'chat_history_scope.dart';
import 'chat_history_search.dart';

typedef IndexedHistory = ({
  List<ChatHistoryChoice> entries,
  Map<AgentCliSessionRecord, String> snippets,
});

/// Opt-in local snapshot. The key includes the actual CLI configuration roots,
/// so two CLI profiles with the same display name never share messages.
class ChatHistoryIndex {
  ChatHistoryIndex(this.path);
  final String path;
  static Future<ChatHistoryIndex> local() async => ChatHistoryIndex(
    p.join(
      (await getApplicationSupportDirectory()).path,
      'chat-history-v1.sqlite',
    ),
  );

  static String scope(
    RuntimeTarget target,
    AgentCliSessionService service,
    String directory,
  ) => jsonEncode([target.id, service.historyScope(target), directory]);

  Database _open() {
    final db = sqlite3.open(path);
    db.execute('PRAGMA secure_delete=ON');
    db.execute('''CREATE TABLE IF NOT EXISTS history(
      scope TEXT NOT NULL, family TEXT NOT NULL, sid TEXT NOT NULL, path TEXT NOT NULL,
      title TEXT, updated INTEGER, body TEXT NOT NULL, folded TEXT NOT NULL,
      PRIMARY KEY(scope,family,sid,path))''');
    return db;
  }

  Future<IndexedHistory> search(
    Map<String, ChatHistoryFolder> scopes,
    String query,
  ) => Isolate.run(() => _read(scopes, query.trim().toLowerCase()));

  IndexedHistory _read(Map<String, ChatHistoryFolder> scopes, String needle) {
    final db = _open();
    final entries = <ChatHistoryChoice>[];
    final snippets = <AgentCliSessionRecord, String>{};
    try {
      for (final e in scopes.entries) {
        // Only materialize the body of a matching session. instr treats CJK,
        // punctuation, SQL wildcards and single characters literally.
        for (final row in db.select(
          '''SELECT family,sid,path,title,updated,
          CASE WHEN ? != '' AND instr(folded, ?) > 0 THEN body END AS hit
          FROM history WHERE scope=?''',
          [needle, needle, e.key],
        )) {
          final updated = row['updated'] as int?;
          final record = AgentCliSessionRecord(
            family: AgentCliFamily.values.byName(row['family'] as String),
            sessionId: row['sid'] as String,
            title: row['title'] as String?,
            filePath: row['path'] as String,
            updatedAt: updated == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(updated),
          );
          if (!record.canResume) continue;
          entries.add((folder: e.value, record: record));
          if (row['hit'] case final String hit) {
            for (final text in (jsonDecode(hit) as List).cast<String>()) {
              final excerpt = historyExcerpt(text, needle);
              if (excerpt == null) continue;
              snippets[record] = excerpt;
              break;
            }
          }
        }
      }
      return (entries: entries, snippets: snippets);
    } finally {
      db.close();
    }
  }

  void clear(Iterable<String> scopes) {
    final db = _open();
    try {
      for (final scope in scopes) {
        db.execute('DELETE FROM history WHERE scope=?', [scope]);
      }
    } finally {
      db.close();
    }
  }

  /// Stage on this connection only. Cancellation, lost connectivity or a
  /// failed write must not publish a half-built replacement for an index.
  Future<bool> rebuild(
    AgentCliSessionService service,
    RuntimeTarget target,
    Iterable<String> directories,
    bool Function() cancelled,
    void Function(int) progress,
  ) async {
    final context = await service
        .resolveContextFor(target)
        .timeout(const Duration(seconds: 20));
    if (cancelled()) return true;
    final db = _open();
    var partial = false, count = 0;
    final completed = <String>[];
    try {
      db.execute('CREATE TEMP TABLE stage AS SELECT * FROM history WHERE 0');
      await for (final batch in service.scanHistory(
        target,
        directories,
        cancelled,
        indexing: true,
      )) {
        if (cancelled()) return true;
        final key = scope(target, service, batch.directory);
        var remaining = 64 << 20;
        var failed = batch.partial;
        for (final record in batch.records) {
          if (cancelled()) return true;
          if (!record.canResume || record.filePath == null) continue;
          HistoryMessages content;
          try {
            content = await visibleHistoryMessages(
              context,
              record,
              cancelled,
            ).timeout(const Duration(seconds: 20));
          } on Object {
            failed = true;
            continue;
          }
          if (cancelled()) return true;
          partial |= content.partial;
          final body = jsonEncode(content.messages);
          remaining -= utf8.encode(body).length;
          if (remaining < 0) {
            partial = true;
            break;
          }
          db.execute('INSERT INTO stage VALUES(?,?,?,?,?,?,?,?)', [
            key,
            record.family.name,
            record.sessionId,
            record.filePath,
            record.title,
            (record.updatedAt ?? record.createdAt)?.millisecondsSinceEpoch,
            body,
            content.messages.join('\n').toLowerCase(),
          ]);
          progress(++count);
          await Future<void>.delayed(Duration.zero);
        }
        partial |= failed;
        if (!failed) completed.add(key);
      }
      if (cancelled()) return true;
      db.execute('BEGIN IMMEDIATE');
      for (final key in completed) {
        db.execute('DELETE FROM history WHERE scope=?', [key]);
      }
      db.execute('INSERT OR REPLACE INTO history SELECT * FROM stage');
      db.execute('COMMIT');
      return partial;
    } finally {
      db.close();
    }
  }
}
