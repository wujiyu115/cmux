import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'agent_graph.dart';

typedef StoredAgentGraph = ({
  int concurrency,
  int sequence,
  List<AgentGraphTask> tasks,
});

/// Explicit local opt-in, scoped like agent schedules. No worker identities,
/// live approval decisions, paths or error details survive a process restart.
class AgentGraphStore {
  AgentGraphStore(this._preferences, this.home);
  final SharedPreferences _preferences;
  final String home;
  static const _maxBytes = 2 * 1024 * 1024;
  static const historyLimit = 12;
  final _pending = <String, void Function()>{};
  Timer? _timer;
  Future<void> _writes = Future.value();

  String _key(String workspace) =>
      'chat.graph.v1.${base64Url.encode(utf8.encode(jsonEncode([home, workspace])))}';
  bool contains(String workspace) => _preferences.containsKey(_key(workspace));

  /// Coalesce rapid graph changes before building JSON. The timer does not
  /// slide, so a busy workspace cannot postpone another workspace's save.
  void queue(
    String workspace,
    StoredAgentGraph Function()? snapshot,
    void Function(bool) onResult,
  ) {
    final key = _key(workspace);
    _pending[key] = () {
      String? data;
      try {
        if (snapshot != null) {
          data = _encode(workspace, snapshot());
          if (utf8.encode(data).length > _maxBytes) {
            throw const FormatException();
          }
        }
      } on Object {
        onResult(false);
        return;
      }
      final value = data;
      _writes = _writes.then((_) async {
        var ok = false;
        try {
          ok = value == null
              ? await _preferences.remove(key)
              : await _preferences.setString(key, value);
        } on Object {
          ok = false;
        }
        onResult(ok);
      });
    };
    if (snapshot == null) {
      _pending.remove(key)!();
    } else {
      _timer ??= Timer(const Duration(milliseconds: 180), _drain);
    }
  }

  void _drain() {
    _timer?.cancel();
    _timer = null;
    final actions = _pending.values.toList();
    _pending.clear();
    for (final action in actions) {
      action();
    }
  }

  Future<void> flush() {
    _drain();
    return _writes;
  }

  String _encode(String workspace, StoredAgentGraph value) {
    final needed = {
      for (final task in value.tasks)
        if (task.includeSummaries) ...task.dependsOn,
    };
    return jsonEncode({
      'workspace': workspace,
      'sequence': value.sequence,
      'concurrency': value.concurrency,
      'tasks': [
        for (final task in value.tasks)
          {
            'id': task.id,
            'title': task.title,
            'prompt': task.prompt,
            'status': task.status.name,
            'dependsOn': task.dependsOn,
            'requireApproval': task.requireApproval,
            'includeSummaries': task.includeSummaries,
            if (task.status == AgentNodeStatus.completed &&
                needed.contains(task.id) &&
                task.resultSummary != null)
              'summary': task.resultSummary,
            'attempts': [
              for (final a in task.attempts.skip(
                task.attempts.length > historyLimit
                    ? task.attempts.length - historyLimit
                    : 0,
              ))
                {
                  'number': a.number,
                  'outcome': a.outcome.name,
                  'started': a.startedAt.millisecondsSinceEpoch,
                  if (a.finishedAt != null)
                    'finished': a.finishedAt!.millisecondsSinceEpoch,
                },
            ],
          },
      ],
    });
  }

  StoredAgentGraph? read(String workspace) {
    final data = _preferences.getString(_key(workspace));
    if (data == null) return null;
    void check(bool valid) {
      if (!valid) throw const FormatException('Invalid saved graph');
    }

    check(data.length <= _maxBytes);
    final value = jsonDecode(data) as Map;
    final sequence = value['sequence'] as int;
    final concurrency = value['concurrency'] as int;
    final rows = value['tasks'] as List;
    check(
      value['workspace'] == workspace &&
          sequence >= 0 &&
          sequence < 0x7fffffffffffffff &&
          concurrency >= 1 &&
          concurrency <= 8 &&
          rows.length <= 50,
    );
    final nodes = <String, AgentGraphTask>{};
    for (final row in rows.cast<Map>()) {
      final id = row['id'] as String;
      final index = int.tryParse(id.startsWith('t') ? id.substring(1) : '');
      check(
        index != null &&
            index > 0 &&
            index <= sequence &&
            id == 't$index' &&
            !nodes.containsKey(id),
      );
      final task = AgentGraphTask(
        id: id,
        title: row['title'] as String,
        prompt: row['prompt'] as String,
        dependsOn: List<String>.from(row['dependsOn'] as List),
        includeSummaries: row['includeSummaries'] as bool,
        requireApproval: row['requireApproval'] as bool,
      );
      check(
        task.title.trim().isNotEmpty &&
            task.title.length <= 120 &&
            task.prompt.trim().isNotEmpty &&
            task.prompt.length <= 8000,
      );
      check(
        task.dependsOn.length < 50 &&
            task.dependsOn.toSet().length == task.dependsOn.length,
      );
      final status = AgentNodeStatus.values.byName(row['status'] as String);
      task.status = status == AgentNodeStatus.running
          ? AgentNodeStatus.failed
          : status;
      final attempts = row['attempts'] as List;
      check(attempts.length <= historyLimit);
      for (final a in attempts.cast<Map>()) {
        final number = a['number'] as int;
        check(number > (task.lastAttempt?.number ?? 0) && number < 0x7fffffff);
        final outcome = AgentAttemptOutcome.values.byName(
          a['outcome'] as String,
        );
        final attempt =
            AgentAttempt(
                number: number,
                workerId: '',
                worktree: null,
                startedAt: DateTime.fromMillisecondsSinceEpoch(
                  a['started'] as int,
                ),
              )
              ..outcome = outcome == AgentAttemptOutcome.running
                  ? AgentAttemptOutcome.unconfirmed
                  : outcome;
        if (a['finished'] case final int ms) {
          attempt.finishedAt = DateTime.fromMillisecondsSinceEpoch(ms);
        }
        task.attempts.add(attempt);
      }
      if (status == AgentNodeStatus.completed) {
        check(task.lastAttempt?.outcome == AgentAttemptOutcome.completed);
        task.resultSummary = row['summary'] as String?;
        check((task.resultSummary?.length ?? 0) <= 1200);
      }
      if (status == AgentNodeStatus.running) {
        check(task.lastAttempt?.outcome == AgentAttemptOutcome.unconfirmed);
      }
      nodes[id] = task;
    }
    // Reject the entire snapshot if any edge is missing or cyclic.
    final seen = <String>{}, visiting = <String>{};
    void visit(String id) {
      if (seen.contains(id)) return;
      check(nodes.containsKey(id) && visiting.add(id));
      for (final parent in nodes[id]!.dependsOn) {
        visit(parent);
        if (nodes[id]!.status == AgentNodeStatus.completed) {
          check(nodes[parent]!.status == AgentNodeStatus.completed);
        }
      }
      visiting.remove(id);
      seen.add(id);
    }

    for (final id in nodes.keys) {
      visit(id);
    }
    return (
      concurrency: concurrency,
      sequence: sequence,
      tasks: nodes.values.toList(),
    );
  }
}
