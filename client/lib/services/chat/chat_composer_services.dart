import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:synchronized/synchronized.dart';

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
  static final _lock = Lock();
  String _key(String scope) =>
      scope == 'global' ? '${_prefix}global' : '${_prefix}ws.$workspaceId';

  List<Map<String, String>> _read(SharedPreferences prefs, String scope) {
    final value = prefs.getString(_key(scope));
    if (value == null) return [];
    return [
      for (final row in (jsonDecode(value) as List).whereType<Map>())
        {...row.cast<String, String>(), 'scope': scope},
    ];
  }

  Future<List<Map<String, String>>> templates() async {
    final prefs = await SharedPreferences.getInstance();
    return [..._read(prefs, 'workspace'), ..._read(prefs, 'global')];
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
            'id': id.isEmpty
                ? DateTime.now().microsecondsSinceEpoch.toString()
                : id,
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
        return prefs.setString(_key(scope), encoded);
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
