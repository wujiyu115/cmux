import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:synchronized/synchronized.dart';
import 'package:uuid/uuid.dart';

import '../../models/runtime_target.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../pairing/pairing_workbench_files.dart';
import '../quick_open/quick_open_index.dart';
import '../quick_open/quick_open_prewarm.dart';

/// The host owns the workspace and target. The remote caller only supplies
/// a literal filter and template content, never an index root or storage key.
class ChatComposerServices {
  const ChatComposerServices(this.workspaceId);
  final String workspaceId;
  static const _prefix = 'chat.templates.v1.';
  static const _recentPrefix = 'chat.templates.recent.v1.';
  static const _maxRecent = 50;
  static const _maxRecentIdLength = 128;
  static const _maxRecentBytes = 16384;
  static final _lock = Lock();
  String _key(String scope) =>
      scope == 'global' ? '${_prefix}global' : '${_prefix}ws.$workspaceId';
  String get _recentKey => '${_recentPrefix}ws.$workspaceId';

  List<Map<String, String>> _read(SharedPreferences prefs, String scope) {
    final value = prefs.getString(_key(scope));
    if (value == null) return [];
    return [
      for (final row in (jsonDecode(value) as List).whereType<Map>())
        {...row.cast<String, String>(), 'scope': scope},
    ];
  }

  /// Bounded recent-use references for this workspace: only `{scope, id}`.
  List<Map<String, String>> _readRecent(SharedPreferences prefs) {
    final raw = prefs.getString(_recentKey);
    if (raw == null || raw.length > _maxRecentBytes) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <Map<String, String>>[];
      for (final row in decoded) {
        if (out.length >= _maxRecent) break;
        if (row is! Map) continue;
        final scope = row['scope'];
        final id = row['id'];
        if (scope is! String || id is! String) continue;
        if (scope != 'global' && scope != 'workspace') continue;
        if (id.isEmpty || id.length > _maxRecentIdLength || id.trim() != id) {
          continue;
        }
        if (out.any((r) => r['scope'] == scope && r['id'] == id)) continue;
        out.add({'scope': scope, 'id': id});
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeRecent(
    SharedPreferences prefs,
    List<Map<String, String>> rows, {
    bool Function()? active,
  }) async {
    try {
      if (active?.call() == false) return;
      final encoded = jsonEncode(rows);
      if (utf8.encode(encoded).length > _maxRecentBytes) return;
      await prefs.setString(_recentKey, encoded);
    } catch (_) {
      // Recency is best-effort; never fail template operations over it.
    }
  }

  Future<void> _forgetRecent(
    SharedPreferences prefs,
    String scope,
    String id, {
    bool Function()? active,
  }) async {
    final before = _readRecent(prefs);
    final next = [
      for (final row in before)
        if (!(row['scope'] == scope && row['id'] == id)) row,
    ];
    if (next.length == before.length) return;
    await _writeRecent(prefs, next, active: active);
  }

  Future<List<Map<String, String>>> templates() async {
    final prefs = await SharedPreferences.getInstance();
    final all = [..._read(prefs, 'workspace'), ..._read(prefs, 'global')];
    final ranks = <String, int>{};
    for (final (rank, row) in _readRecent(prefs).indexed) {
      ranks.putIfAbsent('${row['scope']}\u0000${row['id']}', () => rank);
    }
    return [
      for (final row in all)
        if (ranks['${row['scope']}\u0000${row['id']}'] case final rank?)
          {...row, 'lastUsed': '$rank'}
        else
          row,
    ];
  }

  /// Records that this workspace just used an existing template.
  ///
  /// Recency is stored as bounded `{scope, id}` references, isolated per
  /// workspace; unknown ids, inactive callers and write failures are ignored.
  Future<void> markUsed(
    String scope,
    String id, {
    required bool Function() active,
  }) async {
    if (scope != 'global' && scope != 'workspace') return;
    final cleanId = id.trim();
    if (cleanId.isEmpty ||
        cleanId.length > _maxRecentIdLength ||
        cleanId != id) {
      return;
    }
    try {
      await _lock.synchronized(() async {
        if (!active()) return;
        final prefs = await SharedPreferences.getInstance();
        if (!active()) return;
        final existing = <String, Set<String>>{
          'workspace': {for (final r in _read(prefs, 'workspace')) r['id']!},
          'global': {for (final r in _read(prefs, 'global')) r['id']!},
        };
        if (!existing[scope]!.contains(cleanId)) {
          await _writeRecent(prefs, [
            for (final row in _readRecent(prefs))
              if (existing[row['scope']]?.contains(row['id']) == true) row,
          ], active: active);
          return;
        }
        final next = <Map<String, String>>[
          {'scope': scope, 'id': cleanId},
          for (final row in _readRecent(prefs))
            if (!(row['scope'] == scope && row['id'] == cleanId) &&
                existing[row['scope']]?.contains(row['id']) == true)
              row,
        ];
        if (!active()) return;
        await _writeRecent(
          prefs,
          next.take(_maxRecent).toList(),
          active: active,
        );
      });
    } catch (_) {
      // Best-effort: a failed markUsed must never break sending/inserting.
    }
  }

  Future<bool> save(Map<String, String> item, {bool Function()? active}) =>
      _lock.synchronized(() async {
        final id = item['id'] ?? '';
        final title = item['title']?.trim() ?? '';
        final body = item['body'];
        final scope = item['scope'];
        if (body == null ||
            scope == null ||
            !const {'global', 'workspace'}.contains(scope) ||
            title.length > 80 ||
            body.length > 8192 ||
            (body.isNotEmpty && (title.isEmpty || body.trim().isEmpty))) {
          return false;
        }
        final prefs = await SharedPreferences.getInstance();
        final list = _read(prefs, scope);
        final index = list.indexWhere((r) => r['id'] == id);
        if (id.isNotEmpty && index < 0) return false;
        if (index >= 0) list.removeAt(index);
        if (body.isNotEmpty) {
          list.insert(0, {
            'id': id.isEmpty ? const Uuid().v4() : id,
            'title': title,
            'body': body,
          });
        } else if (id.isEmpty) {
          return false;
        }
        final encoded = jsonEncode(list);
        if (list.length > 50 ||
            utf8.encode(encoded).length > 65536 ||
            active?.call() == false) {
          return false;
        }
        final saved = await prefs.setString(_key(scope), encoded);
        if (saved && id.isNotEmpty && body.isEmpty) {
          await _forgetRecent(prefs, scope, id, active: active);
        }
        return saved;
      });

  static Future<List<String>> search(
    AgentCliSessionService sessions,
    RuntimeTarget target,
    String cwd,
    String query, {
    QuickOpenIndexRegistry? registry,
    bool Function()? active,
  }) async {
    if (query.length > 256 || cwd.isEmpty || cwd.contains('\x00')) return [];
    final fs = (await sessions.resolveContextFor(target)).fs;
    final root = pairingLaunchDirectory(target, cwd);
    final path = fs.pathContext;
    if (!path.isAbsolute(root) ||
        path.dirname(root) == root ||
        active?.call() == false) {
      return [];
    }
    final cache = registry ?? sharedQuickOpenIndexRegistry;
    final index =
        await cache.latestIndex(fs, root) ?? await cache.load(fs, root);
    if (active?.call() == false) return [];
    final needle = normalizeQuickOpenSeparators(query.trim().toLowerCase());
    final candidates = <String>{};
    for (final file in index.files) {
      if (!file.lowerRelativePath.contains(needle)) continue;
      final relative = normalizeQuickOpenSeparators(file.relativePath);
      final parts = relative.split('/');
      if (parts.length > 40 || !parts.every(PairingWorkbenchFiles.allowed)) {
        continue;
      }
      if (parts.length > 1 && needle.isNotEmpty) {
        final folder = parts.take(parts.length - 1).join('/');
        if (folder.toLowerCase().contains(needle)) candidates.add('$folder/');
      }
      candidates.add(relative);
      if (candidates.length >= 32) break;
    }
    final guard = PairingWorkbenchFiles(fs, root);
    final result = <String>[];
    final list = candidates.toList();
    for (var start = 0; start < list.length && result.length < 20; start += 4) {
      if (active?.call() == false) return [];
      final group = list.skip(start).take(4);
      final allowed = await Future.wait(
        group.map(
          (s) => guard.canMention(
            s.split('/').where((p) => p.isNotEmpty).toList(),
          ),
        ),
      );
      for (final (i, s) in group.indexed) {
        if (allowed[i] && result.length < 20) result.add(s);
      }
    }
    return active?.call() == false ? [] : result;
  }
}
