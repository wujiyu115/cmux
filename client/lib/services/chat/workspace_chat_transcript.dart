import 'dart:async';

import '../../models/pane_mode.dart';
import '../../models/runtime_target.dart';
import '../../models/workspace_terminal_session_spec.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../session/launch_command_builder.dart';
import '../terminal/terminal_session_link_providers.dart';
import '../terminal/workspace_terminal_registry.dart';
import 'chat_transcript_registry.dart';
import 'chat_transcript_session.dart';
import 'pi_rpc_chat.dart';

/// The resume menu and the reader must scan the same native directory.
String paneSessionDirectory(
  WorkspaceTerminalEntry entry,
  RuntimeTarget target,
) {
  final osc7 = entry.session.engine.workingDir.value;
  return switch (target.kind) {
    RuntimeKind.local =>
      TerminalSessionLinkProviders.parseOsc7Cwd(osc7) ?? entry.cwd,
    RuntimeKind.wsl =>
      posixDirectoryFromOsc7(osc7) ??
          LaunchCommandBuilder.windowsPathToWsl(entry.cwd) ??
          entry.cwd,
    RuntimeKind.ssh => posixDirectoryFromOsc7(osc7) ?? entry.cwd,
  };
}

extension WorkspaceChatTranscript on ChatTranscriptRegistry {
  /// Either the paired phone or the desktop may open a pane first. Keep the
  /// reader independent of widget lifetime and share one poller per pane.
  ChatTranscriptSession forChatPane(
    WorkspaceTerminalEntry entry, {
    required AgentCliSessionService sessions,
    required RuntimeTarget Function(WorkspaceTerminalSessionSpec) targetFor,
  }) {
    assert(entry.view == PaneMode.chat);
    final existing = this[entry.id];
    if (existing != null) return existing;
    RuntimeTarget target() => targetFor(entry.spec);
    final running = entry.commandTracker?.active;
    final command = entry.startsAgent
        ? entry.chatAgentCommand
        : running?.command ?? '';
    final native = entry.startsAgent && PiRpcChat.matches(command);
    final reader = ChatTranscriptSession(
      rpc: native
          ? PiRpcChat(
              target: target(),
              directory: paneSessionDirectory(entry, target()),
            )
          : null,
      paneId: entry.id,
      resolveContext: sessions.resolveContextFor,
      target: target,
      directory: () => paneSessionDirectory(entry, target()),
      startedAt: entry.startsAgent
          ? entry.startedAt
          : running?.startedAt ?? entry.startedAt,
      expectOwnSession: entry.startsAgent,
      expectedFamily: AgentCliFamily.fromCommand(command),
      sessionService: sessions,
    );
    register(entry.id, reader);
    reader.start();
    return reader;
  }

  /// Shared desktop and mirror entry point. An RPC pane never falls back to
  /// typing a failed request into the shell.
  bool perform(
    WorkspaceTerminalEntry entry,
    String action,
    String value, {
    String? requestId,
  }) {
    final reader = this[entry.id];
    if (reader == null || entry.view != PaneMode.chat) return false;
    final rpc = reader.rpc;
    if (rpc != null) return rpc.act(action, value, requestId: requestId);
    if (!entry.session.transportReadyForIo) return false;
    final snapshot = reader.transcript.value;
    if (action == 'stop') {
      if (!snapshot.busy) return false;
      final family = snapshot.family;
      entry.session.input.writeToPty(
        family == 'pi' ||
                family == 'ohMyPi' ||
                family == 'codex' ||
                family == 'opencode' ||
                family == 'claude'
            ? '\x1b'
            : '\x03',
      );
      return true;
    }
    if (action != 'send' || value.trim().isEmpty) return false;
    if (!entry.startsAgent &&
        !snapshot.isAvailable &&
        AgentCliFamily.fromCommand(
              entry.commandTracker?.active?.command ?? '',
            ) ==
            null) {
      return false;
    }
    if (!value.startsWith('/')) reader.markPromptSent(value);
    if (value.contains('\n')) {
      unawaited(entry.session.input.submitFullScreenInput(value));
    } else {
      entry.session.input.writeln(value);
    }
    return true;
  }
}
