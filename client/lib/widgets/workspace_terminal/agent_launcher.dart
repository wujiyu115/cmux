import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  Widget? board,
  bool local, {
  bool newTab = false,
}) {
  if (newTab) {
    return _chooseNewTab(context, cubit, board, local);
  }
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
              if (board != null)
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

String _agentLabel(AppLocalizations l, NativeChatCommand agent) {
  switch (agent) {
    case NativeChatCommand.pi:
      return l.agentCliFamilyPi;
    case NativeChatCommand.opencode:
      return l.agentCliFamilyOpencode;
    case NativeChatCommand.omp:
      return l.agentCliFamilyOhMyPi;
    case NativeChatCommand.codex:
      return l.agentCliFamilyCodex;
    case NativeChatCommand.claude:
      return l.agentCliFamilyClaude;
  }
}

Future<AgentLaunch?> _chooseNewTab(
  BuildContext context,
  SessionPreferencesCubit cubit,
  Widget? board,
  bool local,
) {
  var query = '';
  var launching = false;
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
  final defaultModes = {
    for (final agent in NativeChatCommand.values)
      agent: prefs.agentView(agent.executable),
  };
  return showTpDialog<AgentLaunch>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final l = context.l10n;
        final styles = TpTextStyles.of(context);
        final scheme = Theme.of(context).colorScheme;
        final needle = query.trim().toLowerCase();
        bool matches(String label, String executable) =>
            needle.isEmpty ||
            label.toLowerCase().contains(needle) ||
            executable.toLowerCase().contains(needle);

        Future<void> launchAgent(NativeChatCommand agent, PaneMode mode) async {
          if (launching) return;
          launching = true;
          AgentProfile? profile;
          if (name.isNotEmpty) {
            try {
              profile = await AgentProfile.open(agent.executable, name);
            } on Object {
              launching = false;
              if (context.mounted) {
                setState(() => failed = true);
              }
              return;
            }
          }
          if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
            return;
          }
          Navigator.of(context).pop<AgentLaunch>((
            profile: profile,
            command: mode == PaneMode.chat ? agent.setting : agent.executable,
            mode: mode,
          ));
        }

        void launchPlainShell() {
          if (launching) return;
          launching = true;
          Navigator.of(context).pop<AgentLaunch>((
            profile: null,
            command: '',
            mode: PaneMode.terminal,
          ));
        }

        bool canLaunch(NativeChatCommand agent) =>
            !failed &&
            (selectedAgent == null || selectedAgent == agent.executable) &&
            (name.isEmpty ||
                AgentProfile.variables.containsKey(agent.executable));

        final visibleAgents = [
          for (final agent in NativeChatCommand.values)
            if (matches(_agentLabel(l, agent), agent.executable)) agent,
        ];
        final showPlainShell = matches(l.newTabPlainShell, 'shell');
        final hasMatches = showPlainShell || visibleAgents.isNotEmpty;

        Widget profileControls() {
          if (profiles == null) return const SizedBox.shrink();
          return FutureBuilder<List<(String, List<String>)>>(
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
          );
        }

        return TpDialog(
          maxWidth: 550,
          scrollable: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TpDialogHeader(title: l.newTabTitle),
              TpInput(
                key: const ValueKey('new-tab-search'),
                autofocus: true,
                decoration: InputDecoration(hintText: l.newTabSearch),
                onChanged: (v) => setState(() => query = v),
                onSubmitted: (_) {
                  if (showPlainShell) {
                    launchPlainShell();
                  } else if (visibleAgents.isNotEmpty &&
                      canLaunch(visibleAgents.first)) {
                    final agent = visibleAgents.first;
                    launchAgent(agent, defaultModes[agent]!);
                  }
                },
              ),
              const SizedBox(height: 8),
              if (!hasMatches)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    l.newTabNoMatches,
                    textAlign: TextAlign.center,
                    style: styles.smColored(scheme.onSurfaceVariant),
                  ),
                ),
              if (showPlainShell)
                _PlainShellRow(
                  key: const ValueKey('new-tab-plain-shell'),
                  label: l.newTabPlainShell,
                  onTap: launchPlainShell,
                ),
              for (final agent in visibleAgents)
                _AgentRow(
                  key: ValueKey('new-tab-agent-${agent.executable}'),
                  agent: agent,
                  label: _agentLabel(l, agent),
                  defaultMode: defaultModes[agent]!,
                  defaultLabel: l.mobileAgentDefault,
                  chatLabel: l.newPaneModeChat,
                  terminalLabel: l.newPaneModeTerminal,
                  enabled: canLaunch(agent),
                  onOpenDefault: (mode) => launchAgent(agent, mode),
                  onOneOff: (mode) => launchAgent(agent, mode),
                ),
              if (profiles != null || local || board != null)
                const Divider(height: 24),
              if (profiles != null) profileControls(),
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
              if (board != null)
                ExpansionTile(title: Text(l.agentBoard), children: [board]),
            ],
          ),
        );
      },
    ),
  );
}

class _PlainShellRow extends StatelessWidget {
  const _PlainShellRow({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.terminal_outlined, size: 18, color: scheme.onSurface),
              const SizedBox(width: 10),
              Expanded(child: Text(label)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AgentRow extends StatefulWidget {
  const _AgentRow({
    required this.agent,
    required this.label,
    required this.defaultMode,
    required this.defaultLabel,
    required this.chatLabel,
    required this.terminalLabel,
    required this.enabled,
    required this.onOpenDefault,
    required this.onOneOff,
    super.key,
  });

  final NativeChatCommand agent;
  final String label;
  final PaneMode defaultMode;
  final String defaultLabel;
  final String chatLabel;
  final String terminalLabel;
  final bool enabled;
  final ValueChanged<PaneMode> onOpenDefault;
  final ValueChanged<PaneMode> onOneOff;

  @override
  State<_AgentRow> createState() => _AgentRowState();
}

class _AgentRowState extends State<_AgentRow> {
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      if (!node.hasPrimaryFocus || !widget.enabled) {
        return KeyEventResult.ignored;
      }
      widget.onOpenDefault(widget.defaultMode);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final styles = TpTextStyles.of(context);
    final scheme = Theme.of(context).colorScheme;
    final agent = widget.agent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Focus(
        focusNode: _focusNode,
        onKeyEvent: _onKey,
        child: InkWell(
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(8),
          onTap: widget.enabled
              ? () => widget.onOpenDefault(widget.defaultMode)
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Icon(
                  widget.defaultMode == PaneMode.chat
                      ? Icons.forum_outlined
                      : Icons.terminal,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        agent.executable,
                        style: styles.xsColored(scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                _ModeButton(
                  key: ValueKey('new-tab-agent-chat-${agent.executable}'),
                  label: widget.chatLabel,
                  isDefault: widget.defaultMode == PaneMode.chat,
                  defaultLabel: widget.defaultLabel,
                  onPressed: widget.enabled
                      ? () => widget.onOneOff(PaneMode.chat)
                      : null,
                ),
                const SizedBox(width: 6),
                _ModeButton(
                  key: ValueKey('new-tab-agent-terminal-${agent.executable}'),
                  label: widget.terminalLabel,
                  isDefault: widget.defaultMode == PaneMode.terminal,
                  defaultLabel: widget.defaultLabel,
                  onPressed: widget.enabled
                      ? () => widget.onOneOff(PaneMode.terminal)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.isDefault,
    required this.defaultLabel,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool isDefault;
  final String defaultLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final styles = TpTextStyles.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TpButton(
          variant: isDefault
              ? TpButtonVariant.primary
              : TpButtonVariant.outline,
          size: TpControlSize.medium,
          onPressed: onPressed,
          child: Text(label),
        ),
        // Reserve a caption line on both buttons so their baselines align.
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            isDefault ? defaultLabel : '',
            style: styles.xsColored(scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
