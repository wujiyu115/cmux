import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

import '../../../models/runtime_target.dart';
import '../../host/host_wsl_argv.dart';
import '../../io/local_filesystem.dart';
import '../../storage/runtime_context.dart';
import 'agent_cli_sessions.dart';

/// OpenCode stores message parts separately. Read the live database (including
/// WAL commits) on its own machine. Never copy or migrate an active database.
abstract final class OpencodeStore {
  static const _sessions = r'''
SELECT id, title, time_created, time_updated FROM session
WHERE parent_id IS NULL AND lower(rtrim(replace(directory, '\', '/'), '/'))=lower(?)
ORDER BY time_updated DESC LIMIT 20''';
  static const _parts = '''
SELECT p.id, json_extract(m.data, '\$.role') AS role, p.data, p.time_created
FROM part p JOIN message m ON p.message_id=m.id
WHERE m.session_id=? ORDER BY m.time_created DESC, m.id DESC, p.id DESC LIMIT 500''';

  static Future<List<Map<String, Object?>>> _query(
    RuntimeContext context,
    String path,
    String sql,
    String argument,
  ) async {
    if (context.target.kind == RuntimeKind.wsl) {
      // The distro's sqlite library can see the live WAL. Opening via a UNC
      // path from Windows can miss recent writes or fail on locking.
      const script = '''import json, pathlib, sqlite3, sys
conn=sqlite3.connect(pathlib.Path(sys.argv[1]).as_uri()+"?mode=ro",uri=True,timeout=0.3)
conn.row_factory=sqlite3.Row
print(json.dumps([dict(r) for r in conn.execute(sys.argv[2], (sys.argv[3],))]))''';
      final result = await Process.run(
        'wsl.exe',
        HostWslArgv.processInvocation(
          distro: context.target.wslDistro,
          executable: 'python3',
          arguments: ['-c', script, path, sql, argument],
        ),
        stdoutEncoding: utf8,
      );
      if (result.exitCode != 0) {
        throw StateError('OpenCode database unavailable');
      }
      return (jsonDecode(result.stdout as String) as List)
          .cast<Map<String, Object?>>();
    }
    if (context.target.kind != RuntimeKind.local ||
        context.filesystem is! LocalFilesystem) {
      return const [];
    }
    return Isolate.run(() => _local(path, sql, argument));
  }

  static List<Map<String, Object?>> _local(
    String path,
    String sql,
    String argument,
  ) {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      return [
        for (final row in db.select(sql, [argument]))
          Map<String, Object?>.of(row),
      ];
    } finally {
      db.close();
    }
  }

  static Future<List<AgentCliSessionRecord>> sessions(
    RuntimeContext context,
    String directory, {
    bool indexing = false,
  }) async {
    final fs = context.filesystem;
    final db = fs.pathContext.join(
      context.home,
      '.local',
      'share',
      'opencode',
      'opencode.db',
    );
    if (!(await fs.stat(db)).isFile) return const [];
    final rows = await _query(
      context,
      db,
      indexing ? _sessions.replaceFirst('LIMIT 20', 'LIMIT 256') : _sessions,
      directory.replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), ''),
    );
    return [
      for (final row in rows)
        AgentCliSessionRecord(
          family: AgentCliFamily.opencode,
          sessionId: row['id'] as String,
          title: row['title'] as String?,
          createdAt: _time(row['time_created']),
          updatedAt: _time(row['time_updated']),
          filePath: db,
        ),
    ];
  }

  static DateTime? _time(Object? ms) =>
      ms is int ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true) : null;

  static Future<List<int>> read(
    RuntimeContext context,
    String path,
    String sessionId,
    int maxBytes,
  ) async {
    final fs = context.filesystem;
    final p = fs.pathContext;
    final lines = <List<int>>[];
    var total = 0;
    bool add(String id, String role, String data, Object? created) {
      final line = utf8.encode(
        '${jsonEncode({'id': id, 'role': role, 'at': created, 'part': jsonDecode(data)})}\n',
      );
      if (total + line.length > maxBytes) return false;
      total += line.length;
      lines.add(line);
      return true;
    }

    if (path.endsWith('.db')) {
      for (final part in await _query(context, path, _parts, sessionId)) {
        if (!add(
          part['id'] as String,
          part['role'] as String,
          part['data'] as String,
          part['time_created'],
        )) {
          break;
        }
      }
    } else {
      // Legacy storage/{session,message,part}/... trees on any filesystem.
      final root = p.dirname(p.dirname(p.dirname(path)));
      if (!RegExp(r'^ses_[a-zA-Z0-9_-]+$').hasMatch(sessionId)) return const [];
      Future<List<String>> files(String dir) async {
        final names = [
          for (final e in await fs.listDir(dir))
            if (!e.isDirectory &&
                RegExp(r'^[a-zA-Z0-9_-]+\.json$').hasMatch(e.name))
              e.name,
        ];
        names.sort((a, b) => b.compareTo(a));
        return names;
      }

      final messages = p.join(root, 'message', sessionId);
      outer:
      for (final name in (await files(messages)).take(100)) {
        final raw = await fs.readString(p.join(messages, name));
        if (raw == null) continue;
        final message = jsonDecode(raw) as Map;
        final parts = p.join(root, 'part', p.basenameWithoutExtension(name));
        for (final file in await files(parts)) {
          final part = await fs.readString(p.join(parts, file));
          if (part == null) continue;
          if (!add(
            file,
            message['role'] as String,
            part,
            (message['time'] as Map?)?['created'],
          )) {
            break outer;
          }
        }
      }
    }
    return [for (final line in lines.reversed) ...line];
  }
}
