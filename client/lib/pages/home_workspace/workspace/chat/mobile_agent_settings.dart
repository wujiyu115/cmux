import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import '../../../../services/pairing/pairing_workspace_index.dart';
import '../../../pairing/mobile_layout.dart';
import 'mobile_chat_menu.dart';

typedef MobileAgentChoice = ({String value, bool launch});

String mobileAgentName(BuildContext context, String? family) {
  final l = context.l10n;
  return switch (family) {
    'pi' => l.agentCliFamilyPi,
    'codex' => l.agentCliFamilyCodex,
    'claude' => l.agentCliFamilyClaude,
    'opencode' => l.agentCliFamilyOpencode,
    'ohMyPi' || 'omp' => l.agentCliFamilyOhMyPi,
    'qoder' => l.agentCliFamilyQoder,
    _ => family?.isNotEmpty == true ? family! : l.mobileAgentLabel,
  };
}

/// The sheet follows the actual host snapshot, including changes from desktop.
/// Selection results are never substituted for the agent's reported model.
class MobileAgentSettings extends StatefulWidget {
  const MobileAgentSettings({
    super.key,
    required this.transcript,
    required this.options,
    required this.apply,
    required this.current,
  });
  final ValueListenable<ChatTranscriptSnapshot> transcript;
  final Future<Map<String, Object?>>? options;
  final Future<bool> Function(String action, String choice) apply;
  final bool Function() current;

  @override
  State<MobileAgentSettings> createState() => _MobileAgentSettingsState();
}

class _MobileAgentSettingsState extends State<MobileAgentSettings> {
  bool _pending = false, _failed = false, _agents = false;
  late final _session = widget.transcript.value.sessionId;

  Future<void> _select(String action) async {
    final state = widget.transcript.value;
    final c = state.controls;
    if (c == null || _pending || !widget.current() || state.busy) return;
    final model = action == 'model';
    final choice = await pickMobileChatValue(
      context,
      model ? context.l10n.mobileChatModel : context.l10n.mobileChatEffort,
      model ? c.models : c.efforts,
      model ? c.model : c.effort,
      display: model ? null : context.l10n.mobileEffortName,
    );
    if (!mounted || !widget.current() || choice == null) return;
    final next = widget.transcript.value;
    if (next.sessionId != state.sessionId ||
        (!model && next.controls?.model != c.model)) {
      return;
    }
    setState(() {
      _pending = true;
      _failed = false;
    });
    final ok = await widget.apply(action, choice);
    if (mounted) {
      setState(() {
        _pending = false;
        _failed = !ok;
      });
    }
  }

  Widget _choices(BuildContext context, Map<String, Object?> data) {
    final l = context.l10n;
    final open = (data['open'] as List? ?? const [])
        .whereType<Map>()
        .where((row) => row['catalogId'] is String)
        .toList();
    final launch = (data['launch'] as List? ?? pairingLaunchOptions.toList())
        .whereType<String>()
        .where((id) => id != 'terminal' && pairingLaunchOptions.contains(id));
    void choose(String value, bool launch) {
      if (widget.current()) {
        Navigator.of(context)
            .pop<MobileAgentChoice>((value: value, launch: launch));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.mobileAgentSwitchHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (open.isNotEmpty) ...[
          const SizedBox(height: MobileLayout.gap),
          _sectionLabel(context, l.mobileAgentSession),
          for (final row in open)
            ListTile(
              leading: const Icon(Icons.forum_outlined),
              title: Text(mobileAgentName(context, row['family'] as String?)),
              subtitle: Text(
                [row['title'], row['model']].whereType<String>().join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => choose(row['catalogId'] as String, false),
            ),
        ],
        const SizedBox(height: MobileLayout.gap),
        _sectionLabel(context, l.mobileAgentNew),
        for (final agent in launch)
          ListTile(
            leading: const Icon(Icons.add),
            title: Text(mobileAgentName(context, agent)),
            onTap: () => choose(agent, true),
          ),
      ],
    );
  }

  Widget _sectionLabel(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: widget.transcript,
      builder: (context, s, _) {
        final c = s.controls;
        final active =
            widget.current() && (_session == null || s.sessionId == _session);
        final available =
            active &&
            !_pending &&
            !s.busy &&
            c?.ready == true &&
            c?.failed != true &&
            c?.dialog == null;
        final family = mobileAgentName(context, s.family);
        Widget row(String label, String value, VoidCallback? onTap) => ListTile(
          title: Row(
            children: [
              Expanded(
                flex: 4,
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 6,
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ),
            ],
          ),
          trailing: onTap != null
              ? const Icon(Icons.chevron_right, size: 20)
              : null,
          onTap: onTap,
        );
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .72,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                MobileLayout.inset,
                0,
                MobileLayout.inset,
                MobileLayout.sectionGap,
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _agents
                            ? BackButton(
                                onPressed: () =>
                                    setState(() => _agents = false),
                              )
                            : _pending
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : null,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        _agents ? l.mobileAgentLabel : family,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => Navigator.pop(context),
                          style: TextButton.styleFrom(
                            minimumSize: const Size.square(MobileLayout.touch),
                          ),
                          child: Text(l.mobileAgentDone),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: MobileLayout.gap),
                if (_agents)
                  FutureBuilder(
                    future: widget.options,
                    builder: (context, result) =>
                        result.connectionState == ConnectionState.waiting
                        ? const LinearProgressIndicator()
                        : _choices(context, result.data ?? const {}),
                  )
                else
                  Material(
                    borderRadius: BorderRadius.circular(MobileLayout.radius),
                    color: theme.colorScheme.onSurface.withValues(alpha: .07),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        row(
                          l.mobileAgentLabel,
                          family,
                          active && !_pending && widget.options != null
                              ? () => setState(() => _agents = true)
                              : null,
                        ),
                        if (c != null &&
                            (c.models.isNotEmpty || c.model != null)) ...[
                          const Divider(height: 1, indent: 16),
                          row(
                            l.chatPaneModel,
                            c.model ?? l.mobileAgentDefault,
                            available && c.models.isNotEmpty
                                ? () => _select('model')
                                : null,
                          ),
                        ],
                        if (c != null &&
                            (c.efforts.isNotEmpty || c.effort != null)) ...[
                          const Divider(height: 1, indent: 16),
                          row(
                            l.mobileAgentEffort,
                            c.effort == null
                                ? l.mobileAgentDefault
                                : l.mobileEffortName(c.effort!),
                            available && c.efforts.isNotEmpty
                                ? () => _select('effort')
                                : null,
                          ),
                        ],
                      ],
                    ),
                  ),
                if (!_agents &&
                    (s.busy || _pending || _failed || c?.error != null))
                  Padding(
                    padding: const EdgeInsets.only(top: MobileLayout.inset),
                    child: Text(
                      _pending
                          ? l.mobileAgentPending
                          : _failed
                          ? l.mobileAgentUnconfirmed
                          : c?.error ?? l.mobileAgentBusy,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
