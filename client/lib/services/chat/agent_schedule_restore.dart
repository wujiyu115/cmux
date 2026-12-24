import 'package:shared_preferences/shared_preferences.dart';

import '../../models/pane_mode.dart';
import '../../models/runtime_target.dart';
import '../../models/workspace.dart';
import '../../models/workspace_terminal_session_spec.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../terminal/workspace_shell_connector.dart';
import '../terminal/workspace_terminal_registry.dart';
import 'agent_profile.dart';
import 'agent_schedule_store.dart';
import 'rpc_chat.dart';
import 'workspace_chat_transcript.dart';

/// Called once after the home workspace index and SSH profiles are ready.
/// Each saved job gets a dedicated native chat. No PTY input is synthesized.
Future<void> restoreAgentSchedules({
  required WorkspaceTerminalRegistry registry,
  required WorkspaceShellConnector connector,
  required AgentCliSessionService sessions,
  required SharedPreferences preferences,
  required String home,
  required Iterable<Workspace> Function() workspaces,
}) async {
  final transcripts = registry.chatTranscripts;
  final tasks = transcripts.tasks;
  if (tasks.store != null) return;
  final store = AgentScheduleStore(preferences, home)
    ..onError = tasks.reportStorageError;
  tasks.store = store;
  tasks.destinationFor = (id) {
    final located = registry.locatePane(id);
    final rpc = transcripts[id]?.rpc;
    if (located == null || rpc == null) return null;
    final (group, entry) = located;
    final command = NativeChatCommand.parse(entry.chatAgentCommand);
    if (command == null ||
        !workspaces().any((w) => w.workspaceId == group.workspaceId)) {
      return null;
    }
    return (
      workspace: group.workspaceId,
      target: rpc.target.id,
      cwd: rpc.directory,
      command: command,
      profile: entry.profile?.name,
    );
  };
  for (final saved in store.read()) {
    final d = saved.destination;
    if (!workspaces().any((w) => w.workspaceId == d.workspace)) continue;
    try {
      final spec = WorkspaceTerminalWorkspaceTargetSpec(d.target);
      final target = connector.runtimeTargetFor(spec);
      if (target.id != d.target) throw StateError('Missing schedule target');
      AgentProfile? profile;
      if (d.profile case final name?) {
        if (target.kind != RuntimeKind.local ||
            !(await AgentProfile.names(d.command.name)).contains(name)) {
          throw StateError('Missing schedule profile');
        }
        profile = await AgentProfile.open(d.command.name, name);
      }
      final group = registry.groupFor(d.workspace);
      final entry = group.addEntry(
        cwd: d.cwd,
        spec: spec,
        session: connector.createSession(spec),
        select: group.entries.isEmpty,
        titleLabel: d.command.executable,
        mode: PaneMode.chat,
        chatAgentCommand: d.command.setting,
        profile: profile,
      );
      final chat = transcripts
          .forChatPane(
            entry,
            sessions: sessions,
            targetFor: connector.runtimeTargetFor,
            reopenSsh: connector.openSshSession,
            waitForPty: false,
          )
          .rpc!;
      tasks.restore(saved, entry.id, chat);
    } on Object {
      tasks.reportStorageError();
    }
  }
}
