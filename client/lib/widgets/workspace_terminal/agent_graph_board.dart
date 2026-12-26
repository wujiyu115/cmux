import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/agent_graph.dart';
import '../../services/chat/agent_graph_runner.dart';
import '../../services/chat/agent_graph_template_store.dart';
import '../../services/chat/chat_transcript_registry.dart';
import '../../services/chat/rpc_chat.dart';
import '../../services/terminal/workspace_terminal_registry.dart';
import 'agent_graph_templates_section.dart';
import 'agent_graph_timeline.dart';
import 'agent_graph_assignment_section.dart';
import 'agent_workspace_card.dart';

/// Desktop board section: build a dependency graph of agent tasks and run it
/// on the panes that are already open in this workspace.
class AgentGraphBoard extends StatefulWidget {
  const AgentGraphBoard({
    super.key,
    required this.group,
    required this.registry,
    this.graph,
    this.templateStore,
  });
  final WorkspaceTerminalGroup group;
  final ChatTranscriptRegistry registry;

  /// Optional graph override; defaults to this workspace's graph in [registry].
  final AgentTaskGraph? graph;
  final AgentGraphTemplateStore? templateStore;

  @override
  State<AgentGraphBoard> createState() => _AgentGraphBoardState();
}

class _AgentGraphBoardState extends State<AgentGraphBoard> {
  final _title = TextEditingController();
  final _prompt = TextEditingController();
  final _dependsOn = <String>{};
  String? _workerId;
  bool _includeSummaries = false;
  bool _requireApproval = false;
  bool _invalid = false;

  AgentTaskGraph get _graph =>
      widget.graph ?? widget.registry.tasks.graphFor(widget.group.workspaceId);

  @override
  void dispose() {
    _title.dispose();
    _prompt.dispose();
    super.dispose();
  }

  void _add() {
    final id = _graph.add(
      title: _title.text,
      prompt: _prompt.text,
      dependsOn: _dependsOn.toList(),
      workerId: _workerId,
      includeSummaries: _includeSummaries,
      requireApproval: _requireApproval,
    );
    setState(() {
      _invalid = id == null;
      if (id != null) {
        _title.clear();
        _prompt.clear();
        _dependsOn.clear();
        _includeSummaries = false;
        _requireApproval = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: widget.registry.changes,
    builder: (context, _) {
      final chats = <String, RpcChat>{
        for (final pane in widget.group.entries)
          if (widget.registry[pane.id]?.rpc case final rpc?) pane.id: rpc,
      };
      final graph = _graph;
      return ListenableBuilder(
        listenable: graph,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.agentGraphTitle),
            TpInput(
              controller: _title,
              decoration: InputDecoration(
                labelText: context.l10n.agentGraphTaskTitle,
              ),
            ),
            TpTextarea(
              controller: _prompt,
              minHeight: 60,
              maxHeight: 120,
              resizable: false,
              decoration: InputDecoration(
                hintText: context.l10n.agentGraphTaskPrompt,
              ),
            ),
            _workers(context, chats),
            _dependencies(context),
            _options(context),
            TpInput(
              initialValue: '${graph.maxConcurrency}',
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.l10n.agentGraphConcurrency,
              ),
              onChanged: (value) {
                if (int.tryParse(value) case final n?) graph.setConcurrency(n);
              },
            ),
            if (_invalid) Text(context.l10n.agentGraphInvalid),
            Wrap(
              children: [
                TpButton(
                  onPressed: _add,
                  child: Text(context.l10n.agentGraphAdd),
                ),
                if (graph.stopped)
                  TpButton(
                    onPressed: graph.tasks.isEmpty || graph.workspaceMutation
                        ? null
                        : graph.start,
                    child: Text(context.l10n.agentGraphStart),
                  )
                else
                  TpButton(
                    onPressed: graph.pause,
                    child: Text(context.l10n.agentGraphPause),
                  ),
                TpButton(
                  onPressed: graph.release,
                  child: Text(context.l10n.agentGraphRelease),
                ),
              ],
            ),
            _persistence(context, graph),
            AgentGraphTimelineSection(tasks: graph.tasks),
            AgentGraphAssignmentSection(
              graph: graph,
              chats: chats,
              label: (id) {
                final label = widget.group.paneAttribution(id).trim();
                return label.isEmpty
                    ? '${context.l10n.agentGraphWorker} ${chats.keys.toList().indexOf(id) + 1}'
                    : label;
              },
            ),
            if (widget.templateStore ?? widget.registry.tasks.templateStore
                case final templates?)
              AgentGraphTemplatesSection(graph: graph, store: templates),
            if (graph.tasks.isEmpty) Text(context.l10n.agentGraphEmpty),
            for (final task in graph.tasks) _task(context, task, chats),
          ],
        ),
      );
    },
  );

  Widget _workers(BuildContext context, Map<String, RpcChat> chats) => Wrap(
    children: [
      for (final entry in chats.entries)
        ChoiceChip(
          selected: _workerId == entry.key,
          label: Text(
            [
              entry.key.substring(0, entry.key.length.clamp(0, 6)),
              entry.value.directory,
            ].join(' · '),
          ),
          onSelected: (selected) =>
              setState(() => _workerId = selected ? entry.key : null),
        ),
    ],
  );

  Widget _dependencies(BuildContext context) => Wrap(
    children: [
      for (final task in _graph.tasks)
        FilterChip(
          selected: _dependsOn.contains(task.id),
          label: Text(task.title, overflow: TextOverflow.ellipsis),
          onSelected: (selected) => setState(
            () =>
                selected ? _dependsOn.add(task.id) : _dependsOn.remove(task.id),
          ),
        ),
    ],
  );

  Widget _options(BuildContext context) {
    final l = context.l10n;
    return Wrap(
      children: [
        FilterChip(
          selected: _includeSummaries,
          label: Text(l.agentGraphIncludeSummaries),
          onSelected: (selected) =>
              setState(() => _includeSummaries = selected),
        ),
        FilterChip(
          selected: _requireApproval,
          label: Text(l.agentGraphRequireApproval),
          onSelected: (selected) => setState(() => _requireApproval = selected),
        ),
      ],
    );
  }

  /// Persistence switch plus the plaintext notice and every storage state the
  /// graph reports (unavailable, save failure, restored-and-paused banner).
  Widget _persistence(BuildContext context, AgentTaskGraph graph) {
    final l = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Switch(
              value: graph.persistent,
              onChanged: graph.persistenceAvailable
                  ? (value) => graph.setPersistent(value)
                  : null,
            ),
            Expanded(
              child: Text(
                l.agentGraphPersist,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (!graph.persistenceAvailable) Text(l.agentGraphPersistUnavailable),
        if (graph.persistent) Text(l.agentGraphPersistNotice),
        if (graph.saveFailed)
          Text(
            l.agentGraphSaveFailed,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (graph.restored) Text(l.agentGraphRestored),
      ],
    );
  }

  Widget _task(
    BuildContext context,
    AgentGraphTask task,
    Map<String, RpcChat> chats,
  ) {
    final l = context.l10n;
    final status = task.awaitingApproval
        ? l.agentGraphAwaitingApproval
        : switch (task.status) {
            AgentNodeStatus.blocked => l.agentGraphBlocked,
            AgentNodeStatus.ready => l.agentGraphReady,
            AgentNodeStatus.running => l.agentGraphRunning,
            AgentNodeStatus.completed => l.agentGraphCompleted,
            AgentNodeStatus.failed => l.agentGraphFailed,
            AgentNodeStatus.cancelled => l.agentGraphCancelled,
          };
    return ExpansionTile(
      title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              status,
              if (task.workerId case final worker?)
                worker.substring(0, worker.length.clamp(0, 6)),
              if (task.dependsOn.isNotEmpty)
                '${l.agentGraphDependsOn}: ${task.dependsOn.join(', ')}',
              if (task.includeSummaries) l.agentGraphSummariesTag,
              if (task.workspace case final workspace?) workspace.branch,
              if (task.requireApproval &&
                  (task.awaitingApproval ||
                      task.status == AgentNodeStatus.blocked))
                l.agentGraphApprovalTag,
            ].join(' · '),
          ),
          if (task.awaitingApproval && chats.containsKey(task.workerId))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TpButton(
                onPressed: () => _graph.approve(task.id),
                child: Text(l.agentGraphApprove),
              ),
            ),
        ],
      ),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SelectableText(task.prompt),
        ),
        Wrap(
          children: [
            if (task.status == AgentNodeStatus.failed ||
                task.status == AgentNodeStatus.cancelled)
              TpButton(
                onPressed: task.workspaceBusy
                    ? null
                    : () => _graph.retry(task.id),
                child: Text(l.agentGraphRetry),
              ),
            if (!task.settled)
              TpButton(
                onPressed: task.workspaceBusy
                    ? null
                    : () => _graph.cancel(task.id),
                child: Text(l.agentGraphCancel),
              ),
            if (!task.running)
              TpButton(
                onPressed: task.workspaceBusy
                    ? null
                    : () => _graph.remove(task.id),
                child: Text(l.agentGraphRemove),
              ),
          ],
        ),
        Wrap(
          children: [
            for (final entry in chats.entries)
              if (entry.key != task.workerId &&
                  task.status != AgentNodeStatus.completed &&
                  _graph.canAssignWorkspace(task, entry.key))
                ActionChip(
                  label: Text(
                    '${context.l10n.agentGraphWorker} · '
                    '${entry.key.substring(0, entry.key.length.clamp(0, 6))} · '
                    '${entry.value.directory}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: task.running
                      ? null
                      : () => _graph.assign(task.id, entry.key),
                ),
          ],
        ),
        for (final attempt in task.attempts)
          Text(
            '${l.agentGraphAttempt(attempt.number)} · '
            '${_outcome(context, attempt.outcome)}'
            '${attempt.worktree == null ? '' : ' · ${attempt.worktree}'}'
            '${attempt.detail == null ? '' : '\n${attempt.detail}'}',
          ),
        AgentWorkspaceCard(graph: _graph, task: task),
      ],
    );
  }

  String _outcome(BuildContext context, AgentAttemptOutcome outcome) {
    final l = context.l10n;
    return switch (outcome) {
      AgentAttemptOutcome.running => l.agentGraphRunning,
      AgentAttemptOutcome.completed => l.agentGraphCompleted,
      AgentAttemptOutcome.failed => l.agentGraphFailed,
      AgentAttemptOutcome.cancelled => l.agentGraphCancelled,
      AgentAttemptOutcome.unconfirmed => l.agentGraphUnconfirmed,
    };
  }
}
