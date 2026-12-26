import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/agent_task_board.dart';
import '../../services/chat/agent_schedule_git.dart';
import '../../services/chat/agent_usage.dart';
import '../../services/chat/chat_transcript_registry.dart';
import '../../services/chat/chat_transcript_row.dart';
import '../../services/chat/rpc_chat.dart';
import '../../services/terminal/workspace_terminal_registry.dart';
import 'agent_content.dart';
import 'agent_graph_board.dart';

class AgentBoard extends StatefulWidget {
  const AgentBoard({super.key, required this.group, required this.registry});
  final WorkspaceTerminalGroup group;
  final ChatTranscriptRegistry registry;
  @override
  State<AgentBoard> createState() => _AgentBoardState();
}

class _AgentBoardState extends State<AgentBoard> {
  final _selected = <String, RpcChat>{};
  final _prompt = TextEditingController();
  String _query = '';
  bool _failed = false, _repeat = false, _persist = false;
  int _minutes = 30;
  AgentTaskBoard get tasks => widget.registry.tasks;
  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  void _run() {
    final sent = _repeat
        ? tasks.schedule(_selected, _prompt.text, _minutes, persist: _persist)
        : tasks.dispatch(_selected, _prompt.text);
    setState(() {
      _failed = sent.length != _selected.length;
      _selected.removeWhere((id, _) => sent.contains(id));
      if (!_failed) _prompt.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return StreamBuilder<void>(
      stream: widget.registry.changes,
      builder: (context, _) {
        final chats = <String, RpcChat>{
          for (final pane in widget.group.entries)
            if (widget.registry[pane.id]?.rpc case final rpc?) pane.id: rpc,
        };
        _selected.removeWhere((id, chat) => !identical(chats[id], chat));
        if (chats.isEmpty) return Text(l.agentBoardEmpty);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TpInput(
              decoration: InputDecoration(
                labelText: l.agentLibrary,
                hintText: l.chatPaneSearch,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            ListenableBuilder(
              listenable: Listenable.merge([
                for (final rpc in chats.values) rpc.transcript,
              ]),
              builder: (context, _) {
                final totals = openChatUsage([
                  for (final e in chats.entries)
                    if (e.value.transcript.value.controls?.totalTokens != null)
                      (
                        target: e.value.target.id,
                        profile: widget.group.entryById(e.key)?.profile?.name,
                        pane: e.key,
                        snapshot: e.value.transcript.value,
                      ),
                ]);
                if (totals.isEmpty) return const SizedBox.shrink();
                return ExpansionTile(
                  title: Text(l.agentProfileUsage),
                  children: [
                    for (final e in totals.entries)
                      ListTile(
                        dense: true,
                        title: Text(
                          '${e.key.family} · ${e.key.profile ?? l.agentProfileDefault} · ${e.key.target}',
                        ),
                        trailing: Text('${e.value}'),
                      ),
                  ],
                );
              },
            ),
            for (final entry in chats.entries) _agent(entry.key, entry.value),
            if (widget.group.workspaceId.isNotEmpty)
              AgentGraphBoard(group: widget.group, registry: widget.registry),
            ListenableBuilder(
              listenable: tasks,
              builder: (context, _) => Column(
                children: [
                  if (tasks.persistenceError) Text(l.chatScheduleError),
                  for (final id in chats.keys)
                    if (tasks.scheduleFor(id) case final job?)
                      ExpansionTile(
                        title: Text(
                          '${job.chat.transcript.value.family} · ${l.agentMinutes} ${job.interval.inMinutes} · ${job.prompt}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          job.paused
                              ? l.agentPause
                              : job.savedId == null
                              ? l.agentSchedule
                              : l.chatScheduleRestore,
                        ),
                        children: [
                          Wrap(
                            children: [
                              TpButton(
                                onPressed: () => tasks.toggle(id),
                                child: Text(
                                  job.paused ? l.agentResume : l.agentPause,
                                ),
                              ),
                              TpButton(
                                onPressed: () => tasks.remove(id),
                                child: Text(l.agentRemove),
                              ),
                            ],
                          ),
                          CheckboxListTile(
                            dense: true,
                            value:
                                job.precheck == AgentPrecheck.skipWhenUnchanged,
                            title: Text(l.agentPrecheckSkip),
                            onChanged: (v) => tasks.setPrecheck(
                              id,
                              v == true
                                  ? AgentPrecheck.skipWhenUnchanged
                                  : AgentPrecheck.none,
                            ),
                          ),
                          CheckboxListTile(
                            dense: true,
                            value: job.precheck == AgentPrecheck.pauseOnFailure,
                            title: Text(l.agentPrecheckPause),
                            onChanged: (v) => tasks.setPrecheck(
                              id,
                              v == true
                                  ? AgentPrecheck.pauseOnFailure
                                  : AgentPrecheck.none,
                            ),
                          ),
                          if (AgentScheduleGit.instance.supports(
                            job.chat.target,
                          ))
                            CheckboxListTile(
                              dense: true,
                              value:
                                  job.precheck == AgentPrecheck.gitHeadChanged,
                              title: Text(l.agentScheduleGitGuard),
                              subtitle: Text(l.agentScheduleGitGuardHint),
                              onChanged: (v) => tasks.setPrecheck(
                                id,
                                v == true
                                    ? AgentPrecheck.gitHeadChanged
                                    : AgentPrecheck.none,
                              ),
                            ),
                          for (final run in job.history)
                            Text(
                              '${run.at.toLocal().toString().split('.').first} · ${switch (run.status) {
                                AgentRunStatus.running => l.agentRunning,
                                AgentRunStatus.completed => l.agentDone,
                                AgentRunStatus.skipped => l.agentSkipped,
                                AgentRunStatus.failed => l.agentFailed,
                              }}${run.detail == null ? '' : '\n${run.detail}'}',
                            ),
                        ],
                      ),
                ],
              ),
            ),
            AgentSkills(
              onInsert: (text) => _prompt.text = [
                _prompt.text,
                text,
              ].where((s) => s.isNotEmpty).join('\n\n'),
            ),
            TpTextarea(
              controller: _prompt,
              minHeight: 80,
              maxHeight: 140,
              resizable: false,
              decoration: InputDecoration(hintText: l.agentTask),
            ),
            CheckboxListTile(
              value: _repeat,
              onChanged: (v) => setState(() => _repeat = v == true),
              title: Text(l.agentSchedule),
            ),
            if (_repeat && tasks.store != null)
              CheckboxListTile(
                value: _persist,
                title: Text(l.chatScheduleRestore),
                subtitle: Text(l.chatScheduleHint),
                onChanged: (v) => setState(() => _persist = v == true),
              ),
            if (_repeat)
              TpInput(
                initialValue: _minutes.toString(),
                decoration: InputDecoration(labelText: l.agentMinutes),
                keyboardType: TextInputType.number,
                onChanged: (v) => _minutes = int.tryParse(v) ?? 0,
              ),
            if (_failed) Text(l.chatPaneSendFailed),
            TpButton(
              onPressed: _selected.isEmpty ? null : _run,
              child: Text(_repeat ? l.agentSchedule : l.agentRunSelected),
            ),
          ],
        );
      },
    );
  }

  Widget _agent(String id, RpcChat rpc) =>
      ValueListenableBuilder<ChatTranscriptSnapshot>(
        valueListenable: rpc.transcript,
        builder: (context, state, _) {
          final l = context.l10n;
          final profile = widget.group.entryById(id)?.profile?.name;
          final label = [
            state.family,
            profile,
            rpc.directory,
            state.sessionId,
            state.controls?.model,
          ].whereType<String>().join(' · ');
          if (_query.isNotEmpty &&
              !label.toLowerCase().contains(_query) &&
              !state.rows.any((r) => r.text.toLowerCase().contains(_query)) &&
              !_selected.containsKey(id)) {
            return const SizedBox.shrink();
          }
          final selected = identical(_selected[id], rpc);
          final canRun = AgentTaskBoard.available(state);
          final status = state.controls!.failed
              ? l.chatPaneRpcFailed
              : state.controls!.dialog != null
              ? l.agentWaiting
              : state.busy
              ? l.agentRunning
              : canRun
              ? l.agentReady
              : l.chatPaneStartingRpc;
          final answer = state.rows
              .where((row) => row.kind == ChatTranscriptRowKind.assistant)
              .lastOrNull
              ?.text;
          return Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: selected || canRun
                    ? (v) => setState(() {
                        if (v == true) {
                          _selected[id] = rpc;
                        } else {
                          _selected.remove(id);
                        }
                      })
                    : null,
              ),
              Expanded(
                child: ListTile(
                  dense: true,
                  title: Text(
                    [
                      state.family,
                      profile,
                      id.substring(0, id.length.clamp(0, 6)),
                      status,
                      if (state.controls?.totalTokens != null)
                        '${l.chatUsage} ${state.controls!.totalTokens}',
                    ].whereType<String>().join(' · '),
                  ),
                  subtitle: Text(
                    state.controls!.error ?? answer ?? rpc.directory,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    widget.group.activeId = id;
                    Navigator.of(context).pop();
                  },
                ),
              ),
              if (answer != null)
                TpIconButton(
                  icon: Icons.article_outlined,
                  tooltip: l.agentArtifact,
                  onTap: () => showAgentArtifact(context, answer),
                ),
              if (state.busy)
                TpIconButton(
                  icon: Icons.stop_circle_outlined,
                  tooltip: l.chatPaneStop,
                  onTap: () => rpc.act('stop', ''),
                ),
            ],
          );
        },
      );
}
