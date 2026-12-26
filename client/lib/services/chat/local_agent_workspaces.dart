import 'package:path/path.dart' as p;
import 'package:synchronized/synchronized.dart';

import '../../models/runtime_target.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../io/local_filesystem.dart';
import '../storage/workspace_layout.dart';
import '../terminal/workspace_shell_connector.dart';
import '../terminal/workspace_terminal_registry.dart';
import '../workbench/workbench_shell_launcher.dart';
import 'agent_workspace.dart';
import 'agent_workspace_diff.dart';
import 'agent_workspace_inspector.dart';
import 'agent_workspace_ops.dart';
import 'agent_worktree_creator.dart';
import 'pi_rpc_chat.dart';
import 'workspace_chat_transcript.dart';

/// Desktop composition root for the task board. No worktree parameters are
/// accepted from paired devices or restored task JSON.
class LocalAgentWorkspaces implements AgentWorkspaceOps, AgentWorkspaceDiffOps {
  LocalAgentWorkspaces({
    required this.registry,
    required this.launcher,
    required this.connector,
    required this.sessions,
    required this.nativeRoot,
  });
  final WorkspaceTerminalRegistry registry;
  final WorkbenchShellLauncher launcher;
  final WorkspaceShellConnector connector;
  final AgentCliSessionService sessions;
  final String nativeRoot;
  final _createLock = Lock();
  final _readLock = Lock();
  final _creator = AgentWorktreeCreator();
  final _inspector = AgentWorkspaceInspector();
  late final _fastForward = AgentFastForward(inspect);
  late final _diffReader = AgentWorkspaceDiffReader(inspect: inspect);
  final _diffLock = Lock();

  @override
  Future<AgentWorkspaceDiff?> readDiff(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    AgentWorkspaceDiffKind kind,
    String path, {
    required bool Function() active,
  }) => _diffLock.synchronized(() async {
    if (!active()) return null;
    return _diffReader.read(tree, expected, kind, path, active: active);
  });

  PiRpcChat? _worker(String group, String pane) {
    final entry = registry.locatePane(pane);
    if (entry == null ||
        entry.$1.workspaceId != group ||
        entry.$2.session.isDisposed ||
        connector.runtimeTargetFor(entry.$2.spec).kind != RuntimeKind.local) {
      return null;
    }
    final rpc = registry.chatTranscripts[pane]?.rpc;
    if (rpc is! PiRpcChat ||
        rpc.target.kind != RuntimeKind.local ||
        !p.isAbsolute(rpc.directory)) {
      return null;
    }
    return rpc;
  }

  @override
  bool canCreate(String group, String pane) =>
      _worker(group, pane) != null && p.isAbsolute(nativeRoot);

  @override
  bool matches(String group, String pane, AgentWorkspace tree) {
    final rpc = _worker(group, pane);
    return rpc != null && p.equals(rpc.directory, tree.directory);
  }

  @override
  bool idle(String group, AgentWorkspace tree) {
    for (final id in registry.chatTranscripts.chatPaneIds) {
      final rpc = registry.chatTranscripts[id]?.rpc;
      if (rpc == null || rpc.target.kind != RuntimeKind.local) continue;
      final dir = rpc.directory;
      if (![
        tree.source,
        tree.directory,
      ].any((root) => p.equals(root, dir) || p.isWithin(root, dir))) {
        continue;
      }
      final snapshot = rpc.transcript.value;
      final controls = snapshot.controls;
      if (snapshot.busy ||
          controls?.dialog != null ||
          controls?.outboxSending == true ||
          (controls?.outbox.isNotEmpty ?? false)) {
        return false;
      }
    }
    return true;
  }

  @override
  Future<AgentWorkspace> create(String group, String pane) =>
      _createLock.synchronized(() async {
        final rpc = _worker(group, pane);
        if (rpc == null || !p.isAbsolute(nativeRoot)) {
          throw StateError('Missing local Pi pane');
        }
        final layout = WorkspaceLayout(
          teampilotRoot: nativeRoot,
          fs: LocalFilesystem(),
        );
        final name = p.basename(p.normalize(rpc.directory));
        final parent = layout.worktreePathFor(
          repoName: RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,63}$').hasMatch(name)
              ? name
              : 'projects',
          branch: 'agents',
        );
        return _creator.create(rpc.directory, parent);
      });

  @override
  Future<String?> open(String group, String pane, AgentWorkspace tree) async {
    final source = registry.locatePane(pane);
    if (source == null || !canCreate(group, pane)) return null;
    final entry = await launcher.openAndSelect(
      workspaceId: group,
      tabScopeId: group,
      cwd: tree.directory,
      spec: source.$2.spec,
      launch: 'pi',
      profile: source.$2.profile,
      followWorkspace: false,
      mounted: () => registry.locatePane(pane)?.$1 == source.$1,
    );
    if (entry == null ||
        entry.session.isDisposed ||
        registry.locatePane(entry.id)?.$1 != source.$1) {
      return null;
    }
    registry.chatTranscripts.forChatPane(
      entry,
      sessions: sessions,
      targetFor: connector.runtimeTargetFor,
      waitForPty: false,
    );
    return entry.id;
  }

  // Never fan out N concurrent full status/merge-tree scans when many Pi
  // processes settle together. The graph dispatch path does not await this.
  @override
  Future<AgentWorkspaceReport> inspect(AgentWorkspace tree) =>
      _readLock.synchronized(() => _inspector.inspect(tree));

  @override
  Future<void> merge(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    bool Function() current,
  ) => _fastForward.run(tree, expected, current);
}
