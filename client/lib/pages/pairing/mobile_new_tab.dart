import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../models/pane_mode.dart';
import '../../services/pairing/pairing_workspace_index.dart';
import 'pairing_sheet_parts.dart';

/// Launch value for a standalone plain shell.
const newTabTerminalLaunch = 'terminal';

/// Prefix the host uses to launch an agent CLI inside a terminal pane.
const newTabCliPrefix = 'cli:';

/// The agent families from [pairingLaunchOptions], in the host's own order.
/// `terminal` is not an agent — it has its own standalone row.
final List<String> newTabAgents = List.unmodifiable(
  pairingLaunchOptions.where((id) => id != newTabTerminalLaunch),
);

const mobileNewTabSearchKey = ValueKey('mobile-new-tab-search');
const mobileNewTabPlainShellKey = ValueKey('mobile-new-tab-plain-shell');
Key mobileNewTabAgentKey(String agent) =>
    ValueKey('mobile-new-tab-agent-$agent');

/// Picks what a new tab opens as, Orca-style: one launch mode (Chat or
/// Terminal) chosen once for every agent, a searchable agent list that shows
/// the effective mode of each row, and a standalone plain shell.
///
/// Returned wire values:
/// - `'terminal'` for the standalone plain shell;
/// - the agent id (`claude`, `codex`, …) when the agent starts in chat mode —
///   the legacy launch payload;
/// - `cli:<agent>` when the agent CLI starts inside a terminal pane.
///
/// [initialMode] null follows the host's per-agent [defaults] (a missing entry
/// means chat). Passing a mode overrides every agent until either the user picks
/// a different mode or picks the "follow host" segment, which resets back to
/// null through [onModeChanged]. Keep this choice visible even if every agent
/// currently inherits the same mode.
///
/// When [supportsCli] is false the host cannot inject an agent CLI into a shell
/// pane, so the mode switch is hidden and every agent launches as chat, next to
/// the standalone plain shell.
Future<String?> pickMobileLaunch(
  BuildContext context, {
  required Map<String, PaneMode> defaults,
  required bool supportsCli,
  PaneMode? initialMode,
  required ValueChanged<PaneMode?> onModeChanged,
}) {
  return showPairingSheet<String>(
    context: context,
    builder: (_) => _MobileNewTabSheet(
      defaults: defaults,
      supportsCli: supportsCli,
      initialMode: initialMode,
      onModeChanged: onModeChanged,
    ),
  );
}

class _MobileNewTabSheet extends StatefulWidget {
  const _MobileNewTabSheet({
    required this.defaults,
    required this.supportsCli,
    required this.initialMode,
    required this.onModeChanged,
  });

  final Map<String, PaneMode> defaults;
  final bool supportsCli;
  final PaneMode? initialMode;
  final ValueChanged<PaneMode?> onModeChanged;

  @override
  State<_MobileNewTabSheet> createState() => _MobileNewTabSheetState();
}

class _MobileNewTabSheetState extends State<_MobileNewTabSheet> {
  PaneMode? _mode;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _searchController.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onQueryChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onQueryChanged() => setState(() {});

  String get _query => _searchController.text.trim().toLowerCase();

  PaneMode _inheritedMode(String agent) {
    if (!widget.supportsCli) return PaneMode.chat;
    return widget.defaults[agent] ?? PaneMode.chat;
  }

  PaneMode _effectiveMode(String agent) {
    if (!widget.supportsCli) return PaneMode.chat;
    return _mode ?? _inheritedMode(agent);
  }

  int get _selectedSegment => switch (_mode) {
    PaneMode.chat => 0,
    PaneMode.terminal => 1,
    null => 2,
  };

  void _onSegmentToggle(int? index) {
    if (index == null || index == _selectedSegment) return;
    final PaneMode? next = switch (index) {
      0 => PaneMode.chat,
      1 => PaneMode.terminal,
      2 => null,
      _ => _mode,
    };
    setState(() => _mode = next);
    widget.onModeChanged(next);
  }

  String _agentLabel(AppLocalizations l, String agent) => switch (agent) {
    'claude' => l.agentCliFamilyClaude,
    'codex' => l.agentCliFamilyCodex,
    'pi' => l.agentCliFamilyPi,
    'opencode' => l.agentCliFamilyOpencode,
    'omp' => l.agentCliFamilyOhMyPi,
    _ => agent,
  };

  String _launchValue(String agent) {
    if (_effectiveMode(agent) == PaneMode.chat) return agent;
    return '$newTabCliPrefix$agent';
  }

  bool _matchesQuery(AppLocalizations l, String agent) {
    final query = _query;
    if (query.isEmpty) return true;
    return _agentLabel(l, agent).toLowerCase().contains(query) ||
        agent.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final query = _query;
    final agents = [
      for (final agent in newTabAgents)
        if (_matchesQuery(l, agent)) agent,
    ];

    return Padding(
      // Lifts the sheet clear of the soft keyboard instead of covering search
      // or the lower rows.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PairingSheetGrab(),
            PairingSheetHead(
              title: l.newTabTitle,
              onClose: () => Navigator.of(context).pop(),
            ),
            if (widget.supportsCli) _modeSelector(l),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
              child: TpInput(
                key: mobileNewTabSearchKey,
                controller: _searchController,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.newTabSearch,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: l.close,
                          onPressed: _searchController.clear,
                        ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _NewTabRow(
                      key: mobileNewTabPlainShellKey,
                      icon: Icons.terminal,
                      title: l.newTabPlainShell,
                      modeLabel: l.newPaneModeTerminal,
                      onTap: () =>
                          Navigator.of(context).pop(newTabTerminalLaunch),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Divider(height: 1, color: cs.outlineVariant),
                    ),
                    if (agents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: Text(
                          l.newTabNoMatches,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: pairingMutedColor(cs),
                          ),
                        ),
                      )
                    else
                      for (final agent in agents) _agentRow(l, agent),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeSelector(AppLocalizations l) {
    final labels = [
      l.newPaneModeChat,
      l.newPaneModeTerminal,
      l.newTabFollowHost,
    ];
    final selected = _selectedSegment;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: TpSegmentedControl(
            key: ValueKey('mobile-new-tab-mode-$selected-${labels.length}'),
            totalSwitches: labels.length,
            initialLabelIndex: selected,
            labels: labels,
            minHeight: 36,
            onToggle: _onSegmentToggle,
          ),
        ),
      ),
    );
  }

  Widget _agentRow(AppLocalizations l, String agent) {
    final isChat = _effectiveMode(agent) == PaneMode.chat;
    return _NewTabRow(
      key: mobileNewTabAgentKey(agent),
      icon: isChat ? Icons.forum_outlined : Icons.terminal,
      title: _agentLabel(l, agent),
      modeLabel: isChat ? l.newPaneModeChat : l.newPaneModeTerminal,
      onTap: () => Navigator.of(context).pop(_launchValue(agent)),
    );
  }
}

/// One choice row: icon, label, the mode it will launch as, and a chevron.
class _NewTabRow extends StatelessWidget {
  const _NewTabRow({
    super.key,
    required this.icon,
    required this.title,
    required this.modeLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String modeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = cs.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 22, color: muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 104),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    modeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: cs.onSurface),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}
