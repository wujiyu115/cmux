import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/agent_schedule_restore.dart';
import 'package:teampilot/services/chat/agent_schedule_store.dart';
import 'package:teampilot/services/chat/agent_task_board.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_shell_connector.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';

class _Connector extends Mock implements WorkspaceShellConnector {}

void main() {
  testWidgets(
    'startup restores a dedicated native pane once and explicit close forgets the job',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final store = AgentScheduleStore(preferences, 'local');
      final target = RuntimeTarget.ssh('work', label: 'Work');
      final destination = (
        workspace: 'a',
        target: target.id,
        cwd: '/project',
        command: NativeChatCommand.codex,
        profile: null,
      );
      store.save(
        StoredSchedule(
          'saved',
          destination,
          'check',
          5,
          DateTime.now(),
          true,
          precheck: AgentPrecheck.gitHeadChanged,
          gitBaseline: 'abc123',
        ),
      );
      await store.flushed;
      final spec = WorkspaceTerminalWorkspaceTargetSpec(target.id);
      final connector = _Connector();
      when(() => connector.runtimeTargetFor(spec)).thenReturn(target);
      when(() => connector.createSession(spec)).thenAnswer(
        (_) => TerminalSession(
          executable: '/bin/bash',
          validateLaunch: false,
          parseExecutable: false,
        ),
      );
      when(() => connector.openSshSession(spec)).thenAnswer((_) async => null);
      Future<void> restore(WorkspaceTerminalRegistry registry) =>
          restoreAgentSchedules(
            registry: registry,
            connector: connector,
            preferences: preferences,
            home: 'local',
            sessions: AgentCliSessionService(
              resolveContext: (_) async =>
                  throw StateError('unexpected filesystem access'),
            ),
            workspaces: () => [Workspace(workspaceId: 'a', createdAt: 1)],
          );
      final first = WorkspaceTerminalRegistry();
      await restore(first);
      await restore(first);
      await tester.pump();
      final entry = first.groupFor('a').entries.single;
      final tasks = first.chatTranscripts.tasks;
      expect(tasks.scheduleFor(entry.id)?.paused, isTrue);
      expect(
        tasks.scheduleFor(entry.id)?.precheck,
        AgentPrecheck.gitHeadChanged,
      );
      expect(tasks.scheduleFor(entry.id)?.gitBaseline, 'abc123');
      expect(entry.cwd, '/project');
      expect(entry.session.isRunning, isFalse);
      expect(first.chatTranscripts[entry.id]?.rpc?.target.id, target.id);
      tasks.toggle(entry.id);
      first.disposeAll();
      await tasks.store!.flushed;
      expect(store.read().single.paused, isFalse);
      final second = WorkspaceTerminalRegistry();
      await restore(second);
      await tester.pump();
      final group = second.groupFor('a');
      final current = group.entries.single.id;
      expect(current, isNot(entry.id));
      expect(
        second.chatTranscripts.tasks.scheduleFor(current)?.prompt,
        'check',
      );
      expect(
        second.chatTranscripts.tasks.scheduleFor(current)?.precheck,
        AgentPrecheck.gitHeadChanged,
      );
      expect(
        second.chatTranscripts.tasks.scheduleFor(current)?.gitBaseline,
        'abc123',
      );
      group.removeEntry(current);
      await second.chatTranscripts.tasks.store!.flushed;
      expect(store.read(), isEmpty);
      second.disposeAll();
    },
  );
}
