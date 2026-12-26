import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/services/pairing/pairing_workspace_index.dart';
import 'package:teampilot/services/terminal/workspace_terminal_session_ops.dart';
import 'package:teampilot/services/workbench/workbench_shell_launcher.dart';

void main() {
  test('plain shell never types a command', () {
    expect(resolveTabLaunch('terminal'), (
      mode: PaneMode.terminal,
      command: '',
      launchCli: false,
    ));
  });
  for (final agent in NativeChatCommand.values) {
    test(
      '${agent.name} has distinct native chat and interactive CLI launches',
      () {
        expect(isPairingLaunch(agent.name), isTrue);
        expect(isPairingLaunch('cli:${agent.name}'), isTrue);
        final chat = resolveTabLaunch(agent.name);
        expect(chat.mode, PaneMode.chat);
        expect(NativeChatCommand.parse(chat.command), agent);
        expect(chat.launchCli, isFalse);
        final cli = resolveTabLaunch('cli:${agent.name}');
        expect(cli.mode, PaneMode.terminal);
        expect(cli.launchCli, isTrue);
        expect(
          chatAgentLaunchLine(mode: PaneMode.chat, command: cli.command),
          '${agent.executable}\r',
        );
      },
    );
  }
  test(
    'host advertises valid per-agent modes, old hosts keep chat behavior',
    () {
      expect(
        PairingPaneDefaults.fromWire({'mode': 'terminal'}).supportsAgentCli,
        isFalse,
      );
      final prefs = PairingPaneDefaults.fromWire({
        'agentCli': true,
        'agentModes': {'pi': 'chat', 'claude': 'terminal', 'codex': 'invalid'},
      });
      expect(prefs.supportsAgentCli, isTrue);
      expect(prefs.agentModes, {
        'pi': PaneMode.chat,
        'claude': PaneMode.terminal,
      });
      expect(() => resolveTabLaunch('cli:pi --flags'), throwsArgumentError);
    },
  );
}
