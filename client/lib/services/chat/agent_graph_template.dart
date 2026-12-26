import 'agent_graph_runner.dart';

const int agentGraphTemplateMaxTemplates = 20;
const int agentGraphTemplateMaxTasks = 50;
const int agentGraphTemplateMaxNameLength = 80;
const int agentGraphTemplateMaxTitleLength = 120;
const int agentGraphTemplateMaxPromptLength = 8000;

/// One reusable node of a task orchestration template. Runtime state, worker
/// panes, worktrees and attempt history are intentionally not part of it.
class AgentGraphTemplateTask {
  const AgentGraphTemplateTask({
    required this.id,
    required this.title,
    required this.prompt,
    this.dependsOn = const [],
    this.includeSummaries = false,
    this.requireApproval = false,
  });

  final String id;
  final String title;
  final String prompt;
  final List<String> dependsOn;
  final bool includeSummaries;
  final bool requireApproval;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'prompt': prompt,
    'dependsOn': [...dependsOn],
    'includeSummaries': includeSummaries,
    'requireApproval': requireApproval,
  };

  static AgentGraphTemplateTask? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    final prompt = raw['prompt'];
    if (id is! String || title is! String || prompt is! String) return null;
    final rawDeps = raw['dependsOn'];
    final dependsOn = <String>[];
    if (rawDeps != null) {
      if (rawDeps is! List) return null;
      for (final dep in rawDeps) {
        if (dep is! String) return null;
        dependsOn.add(dep);
      }
    }
    final summaries = raw['includeSummaries'];
    final approval = raw['requireApproval'];
    if (summaries != null && summaries is! bool) return null;
    if (approval != null && approval is! bool) return null;
    return AgentGraphTemplateTask(
      id: id,
      title: title,
      prompt: prompt,
      dependsOn: List.unmodifiable(dependsOn),
      includeSummaries: summaries == true,
      requireApproval: approval == true,
    );
  }
}

/// Reusable task graph definition, isolated per home by
/// [AgentGraphTemplateStore].
class AgentGraphTemplate {
  const AgentGraphTemplate({
    required this.id,
    required this.name,
    required this.tasks,
  });

  final String id;
  final String name;
  final List<AgentGraphTemplateTask> tasks;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'tasks': [for (final task in tasks) task.toJson()],
  };

  /// Forgiving decoder: unknown extra fields are ignored, missing optional
  /// flags default to false, and any malformed or cyclic definition returns
  /// null instead of throwing.
  static AgentGraphTemplate? fromJson(Object? raw) {
    try {
      if (raw is! Map) return null;
      final id = raw['id'];
      final name = raw['name'];
      final rawTasks = raw['tasks'];
      if (id is! String || id.trim().isEmpty) return null;
      if (name is! String) return null;
      final trimmedName = name.trim();
      if (trimmedName.isEmpty ||
          trimmedName.length > agentGraphTemplateMaxNameLength) {
        return null;
      }
      if (rawTasks is! List ||
          rawTasks.isEmpty ||
          rawTasks.length > agentGraphTemplateMaxTasks) {
        return null;
      }
      final tasks = <AgentGraphTemplateTask>[];
      for (final row in rawTasks) {
        final task = AgentGraphTemplateTask.fromJson(row);
        if (task == null) return null;
        tasks.add(task);
      }
      if (sortTemplateTasks(tasks) == null) return null;
      return AgentGraphTemplate(
        id: id,
        name: trimmedName,
        tasks: List.unmodifiable(tasks),
      );
    } on Object {
      return null;
    }
  }
}

/// Validates [tasks] and returns a stable topological order (parents before
/// children, preserving declaration order where possible). Returns null when
/// the task set is empty, oversized, has invalid text, duplicate ids or
/// duplicate/missing dependencies, or contains a cycle.
List<AgentGraphTemplateTask>? sortTemplateTasks(
  List<AgentGraphTemplateTask> tasks,
) {
  if (tasks.isEmpty || tasks.length > agentGraphTemplateMaxTasks) return null;
  final byId = <String, AgentGraphTemplateTask>{};
  for (final task in tasks) {
    if (task.id.trim().isEmpty || byId.containsKey(task.id)) return null;
    if (task.title.trim().isEmpty ||
        task.title.length > agentGraphTemplateMaxTitleLength ||
        task.prompt.trim().isEmpty ||
        task.prompt.length > agentGraphTemplateMaxPromptLength) {
      return null;
    }
    if (task.dependsOn.length > tasks.length ||
        task.dependsOn.toSet().length != task.dependsOn.length) {
      return null;
    }
    byId[task.id] = task;
  }
  for (final task in tasks) {
    for (final dep in task.dependsOn) {
      if (dep == task.id || !byId.containsKey(dep)) return null;
    }
  }
  final ordered = <AgentGraphTemplateTask>[];
  final placed = <String>{};
  while (ordered.length < tasks.length) {
    var progressed = false;
    for (final task in tasks) {
      if (placed.contains(task.id)) continue;
      if (task.dependsOn.every(placed.contains)) {
        ordered.add(task);
        placed.add(task.id);
        progressed = true;
      }
    }
    if (!progressed) return null;
  }
  return ordered;
}

/// Applies [template] to a stopped [graph] without modifying existing tasks or
/// starting the graph. Template task ids are remapped to the ids generated by
/// [AgentTaskGraph.add], so applying again never reuses or duplicates edges.
/// If any add fails, every task added by this call is removed in reverse order.
bool applyAgentGraphTemplate(
  AgentTaskGraph graph,
  AgentGraphTemplate template,
) {
  if (!graph.stopped || graph.workspaceMutation) return false;
  final ordered = sortTemplateTasks(template.tasks);
  if (ordered == null) return false;
  if (graph.tasks.length + ordered.length > agentGraphTemplateMaxTasks) {
    return false;
  }
  final mapping = <String, String>{};
  final added = <String>[];
  for (final task in ordered) {
    final mappedDeps = <String>[
      for (final dep in task.dependsOn) mapping[dep]!,
    ];
    String? id;
    try {
      id = graph.add(
        title: task.title,
        prompt: task.prompt,
        dependsOn: mappedDeps,
        includeSummaries: task.includeSummaries,
        requireApproval: task.requireApproval,
      );
    } on Object {
      id = null;
    }
    if (id == null) {
      for (final addedId in added.reversed) {
        graph.remove(addedId);
      }
      return false;
    }
    mapping[task.id] = id;
    added.add(id);
  }
  return true;
}
