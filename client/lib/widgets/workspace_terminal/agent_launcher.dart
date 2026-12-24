import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/session_preferences_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/pane_mode.dart';
import '../../services/chat/agent_profile.dart';
import '../../services/chat/rpc_chat.dart';

typedef AgentLaunch = ({String command, PaneMode mode, AgentProfile? profile});

Future<AgentLaunch?> chooseAgent(
  BuildContext context,
  SessionPreferencesCubit cubit,
  Widget board,
  bool local,
) {
  var name = '';
  var profileRevision = 0;
  String? selectedAgent;
  var failed = false;
  final profiles = local
      ? Future.wait([
          for (final agent in AgentProfile.variables.keys)
            AgentProfile.names(agent).then((names) => (agent, names)),
        ])
      : null;
  final prefs = cubit.state.preferences;
  final selected = {
    for (final agent in NativeChatCommand.values)
      agent: prefs.agentView(agent.executable),
  };
  return showTpDialog<AgentLaunch>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final l = context.l10n;
        return TpDialog(
          maxWidth: 550,
          scrollable: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TpDialogHeader(title: l.chatLaunchAgent),
              ExpansionTile(title: Text(l.agentBoard), children: [board]),
              if (profiles != null)
                FutureBuilder<List<(String, List<String>)>>(
                  future: profiles,
                  builder: (context, snapshot) => Wrap(
                    spacing: 4,
                    children: [
                      if (name.isNotEmpty)
                        TpButton(
                          onPressed: () => setState(() {
                            name = '';
                            selectedAgent = null;
                            profileRevision++;
                            failed = false;
                          }),
                          child: Text(l.agentProfileDefault),
                        ),
                      for (final (agent, names)
                          in snapshot.data ?? const <(String, List<String>)>[])
                        for (final existing in names)
                          Tooltip(
                            message: l.agentUseProfile,
                            child: TpButton(
                              onPressed: () => setState(() {
                                name = existing;
                                selectedAgent = agent;
                                profileRevision++;
                                failed = false;
                              }),
                              child: Text('$agent · $existing'),
                            ),
                          ),
                    ],
                  ),
                ),
              if (local)
                TpInput(
                  key: ValueKey(profileRevision),
                  initialValue: name,
                  decoration: InputDecoration(
                    labelText: l.agentAccount,
                    hintText: l.agentProfileHint,
                    errorText: failed ? l.agentProfileInvalid : null,
                  ),
                  onChanged: (v) => setState(() {
                    selectedAgent = null;
                    name = v.trim();
                    failed = name.isNotEmpty && !AgentProfile.valid(name);
                  }),
                ),
              for (final agent in NativeChatCommand.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(agent.executable)),
                      TpSegmentedControl(
                        totalSwitches: 2,
                        initialLabelIndex: selected[agent] == PaneMode.chat
                            ? 1
                            : 0,
                        labels: [l.newPaneModeTerminal, l.chatNative],
                        onToggle: (index) {
                          final mode = index == 1
                              ? PaneMode.chat
                              : PaneMode.terminal;
                          setState(() => selected[agent] = mode);
                          cubit.setAgentView(agent.executable, mode);
                        },
                      ),
                      TpIconButton(
                        icon: Icons.play_arrow,
                        tooltip: l.chatLaunchAgent,
                        enabled:
                            !failed &&
                            (selectedAgent == null ||
                                selectedAgent == agent.executable) &&
                            (name.isEmpty ||
                                AgentProfile.variables.containsKey(
                                  agent.executable,
                                )),
                        onTap: () async {
                          final mode = selected[agent]!;
                          AgentProfile? profile;
                          if (name.isNotEmpty) {
                            try {
                              profile = await AgentProfile.open(
                                agent.executable,
                                name,
                              );
                            } on Object {
                              if (context.mounted) {
                                setState(() => failed = true);
                              }
                              return;
                            }
                          }
                          if (!context.mounted) return;
                          Navigator.of(context).pop<AgentLaunch>((
                            profile: profile,
                            command: mode == PaneMode.chat
                                ? agent.setting
                                : agent.executable,
                            mode: mode,
                          ));
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
