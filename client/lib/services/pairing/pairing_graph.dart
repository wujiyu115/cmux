import 'dart:async';

import '../chat/agent_graph.dart';
import '../chat/agent_graph_runner.dart';
import '../chat/agent_workspace.dart';
import '../chat/chat_transcript_registry.dart';
import '../terminal/workspace_terminal_registry.dart';
import 'pairing_workbench_files.dart';
import 'pairing_graph_templates.dart';

/// Task graph actions for the paired phone, bound to the panes already open in
/// [group]. Workers are only those panes, so the phone never names a shell,
/// runtime target, environment or path. Every reply is the whole graph snapshot
/// and the phone refreshes on demand.
Map<String, Object?> pairingGraphCall(
  WorkspaceTerminalGroup group,
  ChatTranscriptRegistry transcripts,
  Map<String, Object?> params,
) {
  final op = switch (params['op']) {
    null => 'state',
    final String value => value,
    _ => throw const FormatException(),
  };
  final workers = _workers(group, transcripts);
  final existing = transcripts.tasks.graphOf(group.workspaceId);
  Map<String, Object?> snapshot(AgentTaskGraph? graph) {
    final root = transcripts.tasks.templateStore;
    final id = group.workspaceId;
    return {
      ..._view(graph, workers),
      'assignmentVersion': 1,
      'workspaceMutation': graph?.workspaceMutation ?? false,
      if (root != null && id.trim().isNotEmpty) ...{
        'templateVersion': 1,
        'templateTicket': graphTemplateTicket(graph, root.forWorkspace(id)),
      },
    };
  }

  if (op == 'state') return snapshot(existing);
  final graph = existing ?? transcripts.tasks.graphFor(group.workspaceId);
  Map<String, Object?> reply({bool ok = true, String? error}) => {
    ...snapshot(graph),
    'ok': ok,
    if (error != null) 'error': error,
  };
  switch (op) {
    case 'add':
      final title = _text(params['title'], 120);
      final prompt = _text(params['prompt'], 8000);
      final dependsOn = _dependencies(graph, params['dependsOn'], null);
      final workerId = _worker(params['workerId'], workers);
      final includeSummaries = _flag(params['includeSummaries']);
      final requireApproval = _flag(params['requireApproval']);
      final id = graph.add(
        title: title,
        prompt: prompt,
        dependsOn: dependsOn,
        workerId: workerId,
        includeSummaries: includeSummaries,
        requireApproval: requireApproval,
      );
      return reply(ok: id != null, error: id == null ? 'rejected' : null);
    case 'approve':
      final id = _taskId(graph, params['id']);
      final task = graph.task(id)!;
      final ok =
          workers.containsKey(task.workerId) &&
          params['ticket'] == task.approvalTicket &&
          graph.approve(id);
      return reply(ok: ok, error: ok ? null : 'rejected');
    case 'start':
      if (graph.tasks.isEmpty || graph.workspaceMutation) {
        return reply(ok: false, error: 'rejected');
      }
      unawaited(graph.start());
      return reply();
    case 'pause':
      graph.pause();
      return reply();
    case 'retry':
      final id = _taskId(graph, params['id']);
      final ok = graph.retry(id);
      return reply(ok: ok, error: ok ? null : 'rejected');
    case 'cancel':
      final id = _taskId(graph, params['id']);
      if (graph.task(id)?.settled == true ||
          graph.task(id)?.workspaceBusy == true) {
        return reply(ok: false, error: 'rejected');
      }
      graph.cancel(id);
      return reply();
    case 'remove':
      final id = _taskId(graph, params['id']);
      return reply(ok: graph.remove(id), error: 'rejected');
    case 'deps':
      final id = _taskId(graph, params['id']);
      final dependsOn = _dependencies(graph, params['dependsOn'], id);
      if (_cycles(graph, id, dependsOn)) {
        return reply(ok: false, error: 'rejected');
      }
      final ok = graph.setDependencies(id, dependsOn);
      return reply(ok: ok, error: ok ? null : 'rejected');
    case 'assign':
      final id = _taskId(graph, params['id']);
      if (graph.task(id)?.running == true) {
        return reply(ok: false, error: 'rejected');
      }
      final pane = _worker(params['workerId'], workers);
      final task = graph.task(id)!;
      if (task.status == AgentNodeStatus.completed ||
          task.workspace != null ||
          !graph.canAssignWorkspace(task, pane)) {
        return reply(ok: false, error: 'rejected');
      }
      graph.assign(id, pane);
      return reply();
    case 'concurrency':
      final value = params['value'];
      if (value is! int || value < 1 || value > 8) {
        throw const FormatException();
      }
      graph.setConcurrency(value);
      return reply();
    default:
      throw const FormatException();
  }
}

/// Chat panes of the current group, keyed to their display attribution.
Map<String, String> _workers(
  WorkspaceTerminalGroup group,
  ChatTranscriptRegistry transcripts,
) => {
  for (final pane in group.entries)
    if (transcripts[pane.id]?.rpc != null)
      pane.id: _scrub(group.paneAttribution(pane.id), 80),
};

Map<String, Object?> _view(AgentTaskGraph? graph, Map<String, String> workers) {
  final tasks = graph?.tasks ?? const <AgentGraphTask>[];
  final stopped = graph == null || graph.stopped;
  final running = graph?.runningCount ?? 0;
  return {
    'ok': true,
    'concurrency': graph?.maxConcurrency ?? 2,
    'paused': stopped,
    'running': running,
    'more': tasks.length > 50,
    'workers': [
      for (final entry in workers.entries)
        {'id': entry.key, 'label': entry.value},
    ],
    'approvalVersion': 1,
    'persistent': graph?.persistent ?? false,
    'persistenceAvailable': graph?.persistenceAvailable ?? false,
    'restored': graph?.restored ?? false,
    'saveFailed': graph?.saveFailed ?? false,
    'tasks': [for (final task in tasks.take(50)) _task(task, workers)],
  };
}

Map<String, Object?> _task(AgentGraphTask task, Map<String, String> workers) =>
    {
      if (task.workspace case final workspace?)
        'workspace': pairingWorkspacePreview(
          workspace,
          task.report,
          busy: task.workspaceBusy,
          error: task.workspaceError,
        ),
      'id': task.id,
      'title': _scrub(task.title, 120),
      'prompt': _scrub(task.prompt, 400),
      'dependsOn': task.dependsOn.take(49).toList(),
      'workerId': workers.containsKey(task.workerId) ? task.workerId : null,
      'status': task.status.name,
      'includeSummaries': task.includeSummaries,
      'requireApproval': task.requireApproval,
      'awaitingApproval': task.awaitingApproval,
      if (task.awaitingApproval && workers.containsKey(task.workerId))
        'ticket': task.approvalTicket,
      'attempts': [
        for (final attempt in task.attempts.reversed.take(5).toList().reversed)
          {
            'number': attempt.number,
            'workerId': attempt.workerId,
            'outcome': attempt.outcome.name,
            'startedAt': attempt.startedAt.toUtc().toIso8601String(),
            if (attempt.finishedAt != null)
              'finishedAt': attempt.finishedAt!.toUtc().toIso8601String(),
            if (attempt.detail != null) 'detail': _scrub(attempt.detail!, 240),
          },
      ],
    };

/// Read-only snapshot of the worktree a task runs in, as cached on this
/// computer. Only the branch short names, the merge state, counts and a few
/// validated relative file names travel: never the checkout directory, the base
/// commit or any raw Git output. The phone cannot create, merge or refresh it.
Map<String, Object?> pairingWorkspacePreview(
  AgentWorkspace workspace,
  AgentWorkspaceReport? report, {
  bool busy = false,
  bool error = false,
}) {
  final committed = _relativeNames(report?.committed);
  final pending = _relativeNames(report?.pending);
  final conflicts = _relativeNames(report?.conflicts);
  return {
    'branch': _branchName(workspace.branch),
    'targetBranch': _branchName(workspace.targetBranch),
    'merge': (report?.merge ?? AgentMergeState.unavailable).name,
    'busy': busy,
    'error': error,
    'committedCount': report?.committed.length ?? 0,
    'pendingCount': report?.pending.length ?? 0,
    'conflictsCount': report?.conflicts.length ?? 0,
    'committed': committed,
    'pending': pending,
    'conflicts': conflicts,
    'truncated': report?.truncated ?? false,
    'sourceDirty': report?.sourceDirty ?? false,
  };
}

/// Branch short name only; any path-shaped text is dropped before it leaves.
String _branchName(String value) {
  var name = value.trim();
  const prefix = 'refs/heads/';
  if (name.startsWith(prefix)) name = name.substring(prefix.length);
  if (RegExp(r'[\x00-\x20\x7f:~^?*\[\\]').hasMatch(name) ||
      _relativeName(name) == null) {
    return '';
  }
  return String.fromCharCodes(name.runes.take(80));
}

const _workspaceNameLimit = 5;

/// At most [_workspaceNameLimit] repository-relative names per list. Anything
/// absolute, escaping the root or looking like a secret is dropped, not echoed.
List<String> _relativeNames(List<String>? names) {
  final result = <String>[];
  if (names == null) return result;
  for (final name in names) {
    final safe = _relativeName(name);
    if (safe == null || result.contains(safe)) continue;
    result.add(safe);
    if (result.length == _workspaceNameLimit) break;
  }
  return result;
}

String? _relativeName(String name) {
  if (name.isEmpty ||
      name.length > 400 ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(name)) {
    return null;
  }
  if (name.startsWith('/') ||
      name.contains('\\') ||
      name.contains('\x00') ||
      RegExp(r'^[A-Za-z]:').hasMatch(name)) {
    return null;
  }
  final parts = name.split('/');
  if (parts.length > 40 || !parts.every(PairingWorkbenchFiles.allowed)) {
    return null;
  }
  return parts.join('/');
}

String _text(Object? value, int max) {
  if (value is! String) throw const FormatException();
  final text = value.trim();
  if (text.isEmpty || text.length > max || text.contains('\x00')) {
    throw const FormatException();
  }
  return text;
}

String _taskId(AgentTaskGraph graph, Object? value) {
  if (value is! String) throw const FormatException();
  final entry = graph.task(value);
  if (entry == null) throw const FormatException();
  return entry.id;
}

/// Optional booleans stay absent for older hosts, so `null` means `false`.
bool _flag(Object? value) => value == null
    ? false
    : value is bool
    ? value
    : throw const FormatException();

String? _worker(Object? value, Map<String, String> workers) {
  if (value == null || value == '') return null;
  if (value is! String || !workers.containsKey(value)) {
    throw const FormatException();
  }
  return value;
}

List<String> _dependencies(AgentTaskGraph graph, Object? value, String? self) {
  if (value == null) return const [];
  if (value is! List || value.length > 32) throw const FormatException();
  final ids = <String>[];
  for (final item in value) {
    if (item is! String || item == self || ids.contains(item)) {
      throw const FormatException();
    }
    if (graph.task(item) == null) throw const FormatException();
    ids.add(item);
  }
  return ids;
}

/// A dependency set that would close a loop would stall both nodes forever.
bool _cycles(AgentTaskGraph graph, String id, List<String> dependsOn) {
  final seen = <String>{};
  final pending = [...dependsOn];
  while (pending.isNotEmpty) {
    final next = pending.removeLast();
    if (next == id) return true;
    if (!seen.add(next)) continue;
    pending.addAll(graph.task(next)?.dependsOn ?? const []);
  }
  return false;
}

/// Absolute paths never reach the phone, and long text stays short.
final _absPath = RegExp(r'''(?:[A-Za-z]:[\\/]|/)[^\s"'`]+''');

String _scrub(String? value, int max) {
  if (value == null) return '';
  final cleaned = value.replaceAll(_absPath, '<path>');
  return cleaned.length > max ? '${cleaned.substring(0, max)}…' : cleaned;
}
