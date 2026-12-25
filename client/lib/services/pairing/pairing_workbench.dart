import '../../models/pane_mode.dart';
import '../chat/agent_task_board.dart';
import '../chat/chat_history_search.dart';
import '../chat/chat_transcript_row.dart';
import '../chat/rpc_chat.dart';
import '../chat/workspace_chat_transcript.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../git/git_service.dart';
import '../terminal/workspace_shell_connector.dart';
import '../terminal/workspace_terminal_registry.dart';
import '../workbench/workbench_shell_launcher.dart';
import 'pairing_workbench_files.dart';
import 'pairing_workspace_index.dart';
import 'session_catalog.dart';

/// Desktop actions scoped to the subscribed pane. Never accept a shell command,
/// absolute file path, account environment or runtime target from the phone.
class PairingWorkbench {
  const PairingWorkbench({
    required this.registry,
    required this.connector,
    required this.launcher,
    required this.sessions,
  });
  final WorkspaceTerminalRegistry registry;
  final WorkspaceShellConnector connector;
  final WorkbenchShellLauncher launcher;
  final AgentCliSessionService sessions;

  Future<Map<String, Object?>> call(
    String paneId,
    String action,
    Map<String, Object?> params,
    bool Function() active,
  ) async {
    final (group, entry) = registry.locatePane(paneId)!;
    final target = connector.runtimeTargetFor(entry.spec);
    final cwd = pairingLaunchDirectory(target, entry.cwd);
    final transcripts = registry.chatTranscripts;
    final tasks = transcripts.tasks;
    bool valid() =>
        active() &&
        identical(group.entryById(paneId), entry) &&
        connector.runtimeTargetFor(entry.spec).id == target.id &&
        cwd == pairingLaunchDirectory(target, entry.cwd);
    void check() {
      if (!valid()) throw StateError('Inactive pane');
    }

    check();
    switch (action) {
      case 'view':
        final mode = PaneMode.values.byName(params['mode'] as String);
        if (mode != entry.view) {
          group.togglePaneView(paneId);
          if (mode == PaneMode.terminal && entry.mode == PaneMode.terminal) {
            transcripts.unregister(paneId);
          }
        }
        return {'mode': entry.view.wire};
      case 'rename':
        final name = (params['name'] as String).trim();
        if (name.length > 80 || name.contains(RegExp(r'[\x00-\x1f]'))) {
          throw const FormatException();
        }
        group.renamePane(paneId, name);
        return {};
      case 'board':
        return {
          'items': [
            for (final pane in group.entries)
              if (transcripts[pane.id]?.rpc case final agent?)
                _agent(group, pane, agent, tasks.scheduleFor(pane.id)),
          ],
        };
      case 'dispatch':
      case 'schedule':
        final prompt = (params['prompt'] as String).trim();
        final ids = (params['ids'] as List).cast<String>().toSet();
        if (ids.isEmpty ||
            ids.length > 32 ||
            prompt.isEmpty ||
            prompt.length > 32000) {
          throw const FormatException();
        }
        final selected = <String, RpcChat>{};
        for (final id in ids) {
          if (group.entryById(id) == null) throw const FormatException();
          selected[id] = transcripts[id]!.rpc!;
        }
        final sent = action == 'dispatch'
            ? tasks.dispatch(selected, prompt)
            : tasks.schedule(
                selected,
                prompt,
                params['minutes'] as int,
                persist: params['persist'] == true,
              );
        return {'sent': sent.toList()};
      case 'job':
        final id = params['id'] as String;
        final job = tasks.scheduleFor(id);
        if (group.entryById(id) == null ||
            job == null ||
            job.anchor.microsecondsSinceEpoch != params['anchor']) {
          throw const FormatException();
        }
        if (params['remove'] == true) {
          tasks.remove(id);
        } else if (params['paused'] is bool && job.paused != params['paused']) {
          tasks.toggle(id);
        }
        return {};
      case 'files':
      case 'save':
        final context = await sessions.resolveContextFor(target);
        check();
        final files = PairingWorkbenchFiles(context.fs, cwd);
        final parts = (params['parts'] as List).cast<String>();
        final scope = '${target.id}\x00$cwd';
        if (action == 'save') {
          if (scope != params['scope']) throw StateError('Changed root');
          await files.save(
            parts,
            params['original'] as String,
            params['text'] as String,
            check,
          );
          return {'saved': true};
        }
        final value = await files.read(parts);
        return {...value, if (value['text'] != null) 'scope': scope};
      case 'stage':
      case 'unstage':
      case 'git':
        final git = GitService.forContext(
          await sessions.resolveContextFor(target),
        );
        final root = await git.repoRoot(cwd);
        if (root == null) return {'repo': false};
        final status = await git.status(root);
        if (action == 'git') {
          return {
            'repo': status.isRepository,
            'branch': status.branch,
            'ahead': status.ahead,
            'behind': status.behind,
            'more': status.staged.length + status.unstaged.length > 500,
            'items': [
              for (final change in [
                ...status.staged,
                ...status.unstaged,
              ].take(500))
                {
                  'path': change.path,
                  'badge': change.badge,
                  'staged': change.staged,
                },
            ],
          };
        }
        final path = params['path'] as String;
        final stage = action == 'stage';
        final candidates = stage ? status.unstaged : status.staged;
        if (!candidates.any((file) => file.path == path)) {
          throw const FormatException();
        }
        check();
        final paths = [':(literal)$path'];
        if (stage) {
          await git.stage(root, paths);
        } else {
          await git.unstage(root, paths);
        }
        return {};
      case 'history':
      case 'resume':
      case 'launch':
        final directory = paneSessionDirectory(entry, target);
        final service = sessions.forProfile(entry.profile?.environment);
        AgentCliSessionRecord? resume;
        String? launch;
        if (action == 'launch') {
          launch = params['launch'] as String;
          if (!pairingLaunchOptions.contains(launch)) {
            throw const FormatException();
          }
        } else {
          final records = (await service.listSessions(
            target: target,
            directory: directory,
          )).where((r) => r.canResume && r.filePath != null).toList();
          check();
          if (action == 'history') {
            final q = (params['query'] as String? ?? '').trim();
            final snippets = <AgentCliSessionRecord, String>{};
            final result = await searchChatHistory(
              service,
              target,
              records,
              q,
              () => !valid(),
              onMatch: (r, text) => snippets[r] = text,
            );
            return {
              'partial': result.partial,
              'items': [
                for (final r in records)
                  if (q.isEmpty || r.matches(q) || snippets.containsKey(r))
                    {
                      'id': r.sessionId,
                      'family': r.family.name,
                      'title': r.title,
                      'excerpt': snippets[r],
                    },
              ],
            };
          }
          resume = records.singleWhere(
            (r) =>
                r.sessionId == params['id'] &&
                r.family.name == params['family'],
          );
          if (resume.family == AgentCliFamily.codex) launch = 'codex';
        }
        check();
        if (directory != paneSessionDirectory(entry, target)) {
          throw StateError('Changed directory');
        }
        final created = await launcher.openAndSelect(
          workspaceId: group.workspaceId,
          tabScopeId: group.workspaceId,
          cwd: directory,
          spec: entry.spec,
          followWorkspace: false,
          launch: launch,
          resume: resume,
          profile:
              resume != null ||
                  NativeChatCommand.parse(entry.chatAgentCommand)?.name ==
                      launch
              ? entry.profile
              : null,
        );
        if (created == null) throw StateError('Launch failed');
        return {'catalogId': PairedSessionRef.paneCatalogId(created.id)};
      default:
        throw const FormatException();
    }
  }

  Map<String, Object?> _agent(
    WorkspaceTerminalGroup group,
    WorkspaceTerminalEntry entry,
    RpcChat rpc,
    AgentSchedule? job,
  ) {
    final state = rpc.transcript.value;
    final reply =
        state.rows
            .where((r) => r.kind == ChatTranscriptRowKind.assistant)
            .lastOrNull
            ?.text ??
        '';
    return {
      'id': entry.id,
      'title': group.paneAttribution(entry.id),
      'family': state.family,
      'model': state.controls?.model,
      'tokens': state.controls?.totalTokens,
      'ready': AgentTaskBoard.available(state),
      'busy': state.busy,
      'waiting': state.controls?.dialog != null,
      'failed': state.controls?.failed == true,
      'reply': reply.length > 600 ? '${reply.substring(0, 600)}…' : reply,
      if (job != null)
        'job': {
          'anchor': job.anchor.microsecondsSinceEpoch,
          'prompt': job.prompt,
          'minutes': job.interval.inMinutes,
          'paused': job.paused,
          'persist': job.savedId != null,
          'runs': [
            for (final run in job.history.take(5))
              {
                'at': run.at.millisecondsSinceEpoch,
                'status': run.status.name,
                'detail': run.detail,
              },
          ],
        },
    };
  }
}
