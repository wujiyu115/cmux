import 'dart:async';

import '../../models/pane_mode.dart';
import '../../models/runtime_target.dart';
import '../../models/workspace_terminal_session_spec.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../session/launch_command_builder.dart';
import '../ssh/ssh_member_session.dart';
import '../terminal/terminal_session_link_providers.dart';
import '../terminal/workspace_terminal_registry.dart';
import 'acp_chat.dart';
import 'chat_transcript_registry.dart';
import 'chat_transcript_session.dart';
import 'claude_rpc_chat.dart';
import 'codex_rpc_chat.dart';
import 'pi_rpc_chat.dart';
import 'rpc_chat.dart';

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
    Future<SshMemberSession?> Function(WorkspaceTerminalSessionSpec)? reopenSsh,
    bool waitForPty = true,
  }) {
    assert(entry.view == PaneMode.chat);
    final existing = this[entry.id];
    if (existing != null) return existing;
    RuntimeTarget target() => targetFor(entry.spec);
    final running = entry.commandTracker?.active;
    final command = entry.startsAgent
        ? entry.chatAgentCommand
        : running?.command ?? '';
    final native = entry.startsAgent ? NativeChatCommand.parse(command) : null;
    final ChatSpawn? profiled = entry.profile == null || native == null
        ? null
        : (target, cwd) => native.spawn(
            target,
            cwd,
            environment: entry.profile!.environment,
            resumeId: native == NativeChatCommand.pi
                ? entry.resume?.sessionId
                : null,
          );
    final generation = entry.connectGeneration;
    final launchTarget = target();
    final launchDirectory = paneSessionDirectory(entry, launchTarget);
    final reader = ChatTranscriptSession(
      rpc: switch (native) {
        NativeChatCommand.claude => ClaudeRpcChat(
          spawn: profiled,
          target: target(),
          directory: paneSessionDirectory(entry, target()),
        ),
        NativeChatCommand.opencode || NativeChatCommand.omp => AcpChat(
          command: native!,
          target: target(),
          directory: paneSessionDirectory(entry, target()),
        ),
        NativeChatCommand.pi => PiRpcChat(
          spawn: profiled,
          idleAllowed: target().kind == RuntimeKind.local
              ? () => !tasks.keepsAwake(entry.id)
              : null,
          reopenLocal: (id) => NativeChatCommand.pi.spawn(
            launchTarget,
            launchDirectory,
            environment: entry.profile?.environment,
            resumeId: id,
          ),
          target: target(),
          directory: paneSessionDirectory(entry, target()),
          resumeId: entry.resume?.sessionId,
        ),
        NativeChatCommand.codex => CodexRpcChat(
          spawn: profiled,
          resumeId: entry.resume?.sessionId,
          target: target(),
          directory: paneSessionDirectory(entry, target()),
        ),
        null => null,
      },
      paneId: entry.id,
      resume: entry.resume,
      resolveContext: sessions.resolveContextFor,
      target: target,
      directory: () => paneSessionDirectory(entry, target()),
      startedAt: entry.startsAgent
          ? entry.startedAt
          : running?.startedAt ?? entry.startedAt,
      expectOwnSession: entry.startsAgent,
      sameTerminalCommand: entry.startsAgent
          ? null
          : () =>
                generation == entry.connectGeneration &&
                running != null &&
                running.id == entry.commandTracker?.active?.id &&
                launchTarget.id == target().id &&
                launchDirectory == paneSessionDirectory(entry, launchTarget),
      expectedFamily: AgentCliFamily.fromCommand(command),
      sessionService: sessions.forProfile(entry.profile?.environment),
    );
    final rpc = reader.rpc;
    if (rpc != null && native != null && rpc.target.kind == RuntimeKind.ssh) {
      rpc.openRemote = () async {
        final epoch = rpc.epoch;
        bool valid() =>
            rpc.isCurrent(epoch) &&
            !entry.session.isDisposed &&
            this[entry.id] == reader &&
            target().id == rpc.target.id;
        // The phone may subscribe before the pane finishes authenticating.
        while (waitForPty &&
            !rpc.retrying &&
            entry.session.sshMemberSession == null &&
            valid()) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        var client = entry.session.sshMemberSession?.client;
        if (valid() &&
            (client == null || client.isClosed) &&
            reopenSsh != null) {
          final owned = await reopenSsh(entry.spec);
          if (!valid()) {
            owned?.close();
            throw StateError('Stale SSH session');
          }
          rpc.releaseRemote = owned?.close;
          client = owned?.client;
        }
        if (client == null || !valid()) {
          throw StateError('SSH session unavailable');
        }
        return client.execute(
          native.remoteCommand(
            rpc.directory,
            resumeId: rpc.transcript.value.sessionId ?? rpc.resumeSessionId,
          ),
        );
      };
    }
    register(entry.id, reader);
    reader.trackChanges();
    reader.start();
    return reader;
  }

  /// Shared desktop and mirror entry point. An RPC pane never falls back to
  /// typing a failed request into the shell.
  FutureOr<bool> perform(
    WorkspaceTerminalEntry entry,
    String action,
    String value, {
    String? requestId,
  }) {
    final reader = this[entry.id];
    if (reader == null || entry.view != PaneMode.chat) return false;
    final rpc = reader.rpc;
    if (rpc != null) {
      return rpc.dispatchConfirmed(action, value, requestId: requestId);
    }
    if (!entry.session.transportReadyForIo) return false;
    // A prompt marker means the agent has handed the PTY back to its shell.
    // Never submit chat text (or a stop key) to that shell or a replacement CLI.
    final tracker = entry.commandTracker;
    if (tracker != null && tracker.hasShellIntegration) {
      final active = tracker.active;
      if (active == null || reader.sameTerminalCommand?.call() == false) {
        return false;
      }
      if (reader.expectedFamily != null &&
          AgentCliFamily.fromCommand(active.command) != reader.expectedFamily) {
        return false;
      }
    }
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
