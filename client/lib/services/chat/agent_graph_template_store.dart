import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'agent_graph.dart';
import 'agent_graph_template.dart';

export 'agent_graph_template.dart';

/// Plain-text, home-isolated storage for reusable task templates. Each template
/// is one SharedPreferences key so a corrupt row can be ignored without
/// deleting it, and writes are serialized so concurrent saves cannot race the
/// 20-template limit or lose each other.
class AgentGraphTemplateStore {
  AgentGraphTemplateStore(this._preferences, this.home);

  final SharedPreferences _preferences;
  final String home;

  static const int maxTemplates = agentGraphTemplateMaxTemplates;
  static const int maxListed = 50;

  Future<void> _tail = Future.value();
  int _lastStamp = 0;
  int _counter = 0;

  String get _prefix =>
      'chat.graph_template.v1.${base64Url.encode(utf8.encode(home))}.';

  String _key(String id) => '$_prefix${base64Url.encode(utf8.encode(id))}';

  /// Returns stored templates newest-first, capped at [maxListed]. Malformed
  /// rows are skipped (never removed), and ordering is deterministic even when
  /// timestamps collide.
  List<AgentGraphTemplate> list() {
    final prefix = _prefix;
    final rows = <({AgentGraphTemplate template, int updatedAt, String key})>[];
    for (final key in _preferences.getKeys()) {
      if (!key.startsWith(prefix)) continue;
      final raw = _preferences.get(key);
      if (raw is! String) continue;
      try {
        final decoded = jsonDecode(raw);
        final template = AgentGraphTemplate.fromJson(decoded);
        if (template == null) continue;
        var updatedAt = 0;
        if (decoded is Map && decoded['updatedAt'] is int) {
          updatedAt = decoded['updatedAt'] as int;
        }
        rows.add((template: template, updatedAt: updatedAt, key: key));
      } on Object {
        continue;
      }
    }
    rows.sort((a, b) {
      final byTime = b.updatedAt.compareTo(a.updatedAt);
      if (byTime != 0) return byTime;
      return a.key.compareTo(b.key);
    });
    final limit = rows.length > maxListed ? maxListed : rows.length;
    return [for (var i = 0; i < limit; i++) rows[i].template];
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  /// Saves a template. Returns null for invalid input, when [active] turns
  /// false before the write, when the 20-template limit would be exceeded, or
  /// when persistence fails (leaving the previous list untouched).
  Future<AgentGraphTemplate?> save({
    required String name,
    required List<AgentGraphTask> tasks,
    String? id,
    bool Function()? active,
  }) async {
    if (active != null && !active()) return null;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty ||
        trimmedName.length > agentGraphTemplateMaxNameLength) {
      return null;
    }
    if (tasks.isEmpty || tasks.length > agentGraphTemplateMaxTasks) {
      return null;
    }
    final requestedId = id?.trim();
    if (id != null && (requestedId == null || requestedId.isEmpty)) {
      return null;
    }
    final templateTasks = <AgentGraphTemplateTask>[
      for (final task in tasks)
        AgentGraphTemplateTask(
          id: task.id,
          title: task.title,
          prompt: task.prompt,
          dependsOn: List.unmodifiable(task.dependsOn),
          includeSummaries: task.includeSummaries,
          requireApproval: task.requireApproval,
        ),
    ];
    if (sortTemplateTasks(templateTasks) == null) return null;
    return _enqueue<AgentGraphTemplate?>(() async {
      if (active != null && !active()) return null;
      try {
        final prefix = _prefix;
        final keys = _preferences
            .getKeys()
            .where((key) => key.startsWith(prefix))
            .toList();
        final keySet = keys.toSet();
        final validKeys = <String>{};
        var maxStamp = 0;
        for (final key in keys) {
          final raw = _preferences.get(key);
          if (raw is! String) continue;
          try {
            final decoded = jsonDecode(raw);
            if (AgentGraphTemplate.fromJson(decoded) == null) continue;
            validKeys.add(key);
            if (decoded is Map && decoded['updatedAt'] is int) {
              final stamp = decoded['updatedAt'] as int;
              if (stamp > maxStamp) maxStamp = stamp;
            }
          } on Object {
            continue;
          }
        }
        String templateId;
        String key;
        if (requestedId != null) {
          templateId = requestedId;
          key = _key(templateId);
          if (!validKeys.contains(key) && validKeys.length >= maxTemplates) {
            return null;
          }
        } else {
          if (validKeys.length >= maxTemplates) return null;
          do {
            final suffix = _counter++;
            templateId = 'tpl_${DateTime.now().microsecondsSinceEpoch}_$suffix';
            key = _key(templateId);
          } while (keySet.contains(key));
        }
        final previous = _preferences.get(key);
        final base = _lastStamp > maxStamp ? _lastStamp : maxStamp;
        var stamp = DateTime.now().millisecondsSinceEpoch;
        if (stamp <= base) stamp = base + 1;
        final template = AgentGraphTemplate(
          id: templateId,
          name: trimmedName,
          tasks: List.unmodifiable(templateTasks),
        );
        final encoded = jsonEncode({
          ...template.toJson(),
          'updatedAt': stamp,
          'version': 1,
        });
        bool ok;
        try {
          ok = await _preferences.setString(key, encoded);
        } on Object {
          ok = false;
        }
        if (!ok) {
          await _restore(key, previous);
          return null;
        }
        _lastStamp = stamp;
        return template;
      } on Object {
        return null;
      }
    });
  }

  /// Deletes a template and persists the removal. Returns false when the id is
  /// unknown/invalid, [active] is false, or persistence fails.
  Future<bool> deleteTemplate(String id, {bool Function()? active}) async {
    final target = id.trim();
    if (target.isEmpty) return false;
    if (active != null && !active()) return false;
    return _enqueue<bool>(() async {
      if (active != null && !active()) return false;
      final key = _key(target);
      try {
        if (!_preferences.containsKey(key)) return false;
        final previous = _preferences.get(key);
        bool ok;
        try {
          ok = await _preferences.remove(key);
        } on Object {
          ok = false;
        }
        if (!ok) await _restore(key, previous);
        return ok;
      } on Object {
        return false;
      }
    });
  }

  Future<void> _restore(String key, Object? previous) async {
    try {
      if (previous == null) {
        if (_preferences.containsKey(key)) {
          await _preferences.remove(key);
        }
      } else if (previous is String) {
        await _preferences.setString(key, previous);
      }
    } on Object {
      // Best effort rollback after a failed write.
    }
  }
}
