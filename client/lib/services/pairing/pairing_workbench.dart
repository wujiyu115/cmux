import '../../models/pane_mode.dart';
import '../../models/runtime_target.dart';
import '../chat/pi_branch.dart';
import '../chat/pi_side_question.dart';
import '../chat/pi_rpc_chat.dart';
import '../chat/chat_composer_services.dart';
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
import 'pairing_git_actions.dart';
import 'pairing_git_actions_backend.dart';
import 'pairing_git_actions_tickets.dart';
import 'pairing_workbench_files.dart';
import 'pairing_graph.dart';
import 'pairing_graph_assignment.dart';
import 'pairing_graph_templates.dart';
import 'pairing_workspace_index.dart';
import 'session_catalog.dart';

/// Pi session entry ids are opaque and non-blank; anything else is refused
/// instead of being forwarded to the host's Pi child (the child itself only
/// forks an id its own `get_fork_messages` listed).
final RegExp _piForkEntryPattern = RegExp(r'^\S{1,256}$');

/// Ceiling on how much of one transcript message the phone can pull back.
const int _maxForkMessages = 200;
const int _maxForkTextLength = 600;

/// Desktop actions scoped to the subscribed pane. Never accept a shell command,
/// absolute file path, account environment or runtime target from the phone.
class PairingWorkbench {
  const PairingWorkbench({
    required this.registry,
    required this.connector,
    required this.launcher,
    required this.sessions,
    this.openPiBranch,
  });
  final WorkspaceTerminalRegistry registry;
  final WorkspaceShellConnector connector;
  final WorkbenchShellLauncher launcher;
  final AgentCliSessionService sessions;

  /// Replaces Pi child spawning. Only tests set it.
  final PiBranchOpener? openPiBranch;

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
      case 'mentions':
        final items = await ChatComposerServices.search(
          sessions,
          target,
          transcripts[paneId]?.rpc?.directory ?? cwd,
          params['query'] as String,
          active: valid,
        );
        check();
        return {'items': items};
      case 'templates':
        final items = await ChatComposerServices(group.workspaceId).templates();
        check();
        return {'items': items};
      case 'templateUsed':
        await ChatComposerServices(group.workspaceId).markUsed(
          params['scope'] as String,
          params['id'] as String,
          active: valid,
        );
        check();
        return {};
      case 'sideQuestion':
        final sideId = await openPiSideQuestion(
          registry: registry,
          launcher: launcher,
          connector: connector,
          sessions: sessions,
          paneId: paneId,
          ticket: params['ticket'] as String,
          sessionId: params['sessionId'] as String,
          question: params['question'] as String,
          active: valid,
        );
        check();
        if (sideId == null) throw StateError('Side question unavailable');
        return {'catalogId': PairedSessionRef.paneCatalogId(sideId)};
      case 'saveTemplate':
        final ok = await ChatComposerServices(
          group.workspaceId,
        ).save((params['item'] as Map).cast<String, String>(), active: valid);
        check();
        return {'ok': ok};
      case 'view':
        final mode = PaneMode.values.byName(params['mode'] as String);
        group.setPaneView(paneId, mode);
        return {'mode': entry.view.wire};
      case 'rename':
        final name = (params['name'] as String).trim();
        if (name.length > 80 || name.contains(RegExp(r'[\x00-\x1f]'))) {
          throw const FormatException();
        }
        group.renamePane(paneId, name);
        return {};
      case 'graphAssignment':
        return pairingGraphAssignment(
          group,
          transcripts,
          params,
          valid,
          owner: active,
        );
      case 'graphTemplates':
        final response = await pairingGraphTemplates(
          tasks,
          group.workspaceId,
          params,
          valid,
        );
        check();
        return response;
      case 'graph':
        return pairingGraphCall(group, transcripts, params);
      case 'agentOptions':
        final directory = paneSessionDirectory(entry, target);
        final current = transcripts[paneId]?.rpc;
        if (current is PiRpcChat) current.refreshCatalog();
        return {
          'launch': pairingLaunchOptions
              .where((name) => name != 'terminal')
              .toList(),
          'open': [
            for (final pane in group.entries)
              if (pane.id != paneId &&
                  connector.runtimeTargetFor(pane.spec).id == target.id &&
                  paneSessionDirectory(pane, target) == directory &&
                  pane.view == PaneMode.chat &&
                  transcripts[pane.id]?.rpc != null)
                {
                  'catalogId': PairedSessionRef.paneCatalogId(pane.id),
                  'title': group.paneAttribution(pane.id),
                  'family': transcripts[pane.id]!.transcript.value.family,
                  'model':
                      transcripts[pane.id]!.transcript.value.controls?.model,
                },
          ],
        };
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
      case 'download':
      case 'save':
        final context = await sessions.resolveContextFor(target);
        check();
        final files = PairingWorkbenchFiles(context.fs, cwd);
        final parts = (params['parts'] as List).cast<String>();
        final scope = '${target.id}\x00$cwd';
        if (action == 'download') {
          return files.download(
            parts,
            offset: params['offset'] as int,
            version: params['version'] as String?,
            check: check,
          );
        }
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
      case 'scmPatch':
      case 'scmApplyPatch':
      case 'scmDiff':
      case 'scmHistory':
      case 'scmCommitFiles':
      case 'scmCommitDiff':
      case 'scmWrite':
        final git = GitService.forContext(
          await sessions.resolveContextFor(target),
        );
        final root = await git.repoRoot(cwd);
        final scm = PairingGitActions(
          backend: GitServicePairingGitBackend(git),
          tickets: pairingScmTicketStore(active),
          targetId: target.id,
          paneId: paneId,
          valid: valid,
        );
        if (root == null) {
          // Legacy shape first: an unknown work tree is not an error there.
          if (action == 'git' || action == 'stage' || action == 'unstage') {
            return {'repo': false};
          }
          return action == 'scmWrite' || action == 'scmApplyPatch'
              ? {'ok': false, 'error': 'stale'}
              : const {'error': 'stale'};
        }
        switch (action) {
          case 'git':
            check();
            return scm.snapshot(root);
          case 'scmWrite':
            return scm.write(params, root);
          case 'scmApplyPatch':
            return scm.applyPatch(params, root);
          case 'scmPatch':
          case 'scmDiff':
          case 'scmHistory':
          case 'scmCommitFiles':
          case 'scmCommitDiff':
            return scm.read(action, params, root);
        }
        final path = params['path'] as String;
        final stage = action == 'stage';
        check();
        await git.withWriteLock<void>(root, () async {
          final status = await git.status(root);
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
        });
        scm.invalidateTickets();
        return {};
      case 'forkMessages':
        {
          final rpc = transcripts[paneId]?.rpc;
          if (target.kind != RuntimeKind.local ||
              rpc is! PiRpcChat ||
              entry.view != PaneMode.chat ||
              !AgentTaskBoard.available(rpc.transcript.value)) {
            throw const FormatException();
          }
          final sid = rpc.transcript.value.sessionId;
          if (sid == null || sid != params['sessionId']) {
            throw const FormatException();
          }
          final messages = await listPiForkMessages(
            target: target,
            directory: rpc.directory,
            sessionId: sid,
            environment: entry.profile?.environment,
            openSession: openPiBranch,
          );
          check();
          if (messages == null ||
              rpc.transcript.value.sessionId != sid ||
              !identical(transcripts[paneId]?.rpc, rpc) ||
              entry.view != PaneMode.chat) {
            throw StateError('Failed to list fork messages');
          }
          return {
            'messages': [
              for (final message
                  in messages
                      .where((m) => _piForkEntryPattern.hasMatch(m.entryId))
                      .take(_maxForkMessages))
                {
                  'entryId': message.entryId,
                  'text': message.text.length > _maxForkTextLength
                      ? '${message.text.substring(0, _maxForkTextLength - 1)}…'
                      : message.text,
                },
            ],
          };
        }
      case 'fork':
      case 'history':
      case 'resume':
      case 'launch':
        final rpc = transcripts[paneId]?.rpc;
        final directory = action == 'fork' && rpc != null
            ? rpc.directory
            : paneSessionDirectory(entry, target);
        final service = sessions.forProfile(entry.profile?.environment);
        AgentCliSessionRecord? resume;
        String? launch;
        if (action == 'fork') {
          if (target.kind != RuntimeKind.local ||
              rpc is! PiRpcChat ||
              entry.view != PaneMode.chat ||
              !AgentTaskBoard.available(rpc.transcript.value)) {
            throw const FormatException();
          }
          final sid = rpc.transcript.value.sessionId;
          if (sid == null || sid != params['sessionId']) {
            throw const FormatException();
          }
          final rawEntry = params['entryId'];
          if (rawEntry != null &&
              (rawEntry is! String ||
                  !_piForkEntryPattern.hasMatch(rawEntry))) {
            throw const FormatException();
          }
          final entryId = rawEntry as String?;
          final cloned = entryId == null
              ? await clonePiBranch(
                  target: target,
                  directory: directory,
                  sessionId: sid,
                  environment: entry.profile?.environment,
                  openSession: openPiBranch,
                )
              : await forkPiBranch(
                  target: target,
                  directory: directory,
                  sessionId: sid,
                  entryId: entryId,
                  environment: entry.profile?.environment,
                  openSession: openPiBranch,
                );
          check();
          if (cloned == null ||
              cloned == sid ||
              rpc.transcript.value.sessionId != sid ||
              !identical(transcripts[paneId]?.rpc, rpc) ||
              entry.view != PaneMode.chat) {
            throw StateError('Failed to clone');
          }
          resume = AgentCliSessionRecord(
            family: AgentCliFamily.pi,
            sessionId: cloned,
          );
          launch = 'pi';
        } else if (action == 'launch') {
          launch = params['launch'] as String;
          if (!isPairingLaunch(launch)) {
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
          if (resume.family == AgentCliFamily.pi) launch = 'pi';
        }
        check();
        if (action != 'fork' &&
            directory != paneSessionDirectory(entry, target)) {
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
                  (launch != null &&
                      launch != 'terminal' &&
                      (NativeChatCommand.parse(entry.chatAgentCommand)?.name ??
                              entry.chatAgentCommand) ==
                          launch.replaceFirst(RegExp(r'^cli:'), ''))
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
