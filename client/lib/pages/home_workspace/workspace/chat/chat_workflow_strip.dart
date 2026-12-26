import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import 'chat_transcript_type.dart';

/// Progress of delegated tasks and Pi tool calls.
///
/// Reads only the bounded [ChatWorkflowState] the service published, so the
/// desktop pane and the paired phone draw the same rows and the same counts.
/// There is deliberately no bar or percentage: the CLI reports work done
/// (tool calls, tokens), never a total to divide by. Detail rows are built
/// only for the task the user opened.
class ChatWorkflowStrip extends StatefulWidget {
  const ChatWorkflowStrip({
    super.key,
    required this.workflow,
    this.includesTools = false,
    this.foreground,
    this.maxRows = 3,
  });

  final ChatWorkflowState? workflow;
  final bool includesTools;

  /// Pane foreground; defaults to the theme's `onSurface`.
  final Color? foreground;

  /// Collapsed row count before the header offers to show the rest.
  final int maxRows;

  @override
  State<ChatWorkflowStrip> createState() => _ChatWorkflowStripState();
}

class _ChatWorkflowStripState extends State<ChatWorkflowStrip> {
  String? _openId;
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final workflow = widget.workflow;
    if (workflow == null || workflow.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final type = ChatTranscriptType.of(context);
    final foreground =
        widget.foreground ?? Theme.of(context).colorScheme.onSurface;
    final muted = foreground.withValues(alpha: 0.6);

    // Live tasks first, then the finished ones in the order they started.
    final ordered = [
      for (final agent in workflow.agents)
        if (agent.phase.working) agent,
      for (final agent in workflow.agents)
        if (!agent.phase.working) agent,
    ];
    if (_openId != null && !ordered.any((agent) => agent.id == _openId)) {
      _openId = null;
    }
    final hidden = ordered.length > widget.maxRows;
    final visible = _showAll || !hidden
        ? ordered
        : ordered.take(widget.maxRows).toList();

    final counts = [
      if (workflow.running > 0) l.chatWorkflowRunningCount(workflow.running),
      if (workflow.completed > 0)
        l.chatWorkflowCompletedCount(workflow.completed),
      if (workflow.failed > 0) l.chatWorkflowFailedCount(workflow.failed),
      if (workflow.stopped > 0) l.chatWorkflowStoppedCount(workflow.stopped),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: hidden ? () => setState(() => _showAll = !_showAll) : null,
            child: Row(
              children: [
                Icon(Icons.account_tree_outlined, size: 14, color: muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.includesTools
                        ? l.chatWorkflowProgress
                        : l.chatWorkflowSubagents,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.metaIn(muted),
                  ),
                ),
                if (counts.isNotEmpty)
                  Flexible(
                    flex: 2,
                    child: Text(
                      counts.join(' · '),
                      style: type.metaIn(muted),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (hidden)
                  Icon(
                    _showAll ? Icons.expand_less : Icons.expand_more,
                    size: 14,
                    color: muted,
                  ),
              ],
            ),
          ),
          for (final agent in visible)
            _buildAgent(context, agent, type, foreground, muted),
        ],
      ),
    );
  }

  Widget _buildAgent(
    BuildContext context,
    ChatWorkflowAgent agent,
    ChatTranscriptType type,
    Color foreground,
    Color muted,
  ) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final accent = switch (agent.phase) {
      ChatWorkflowPhase.completed => muted,
      ChatWorkflowPhase.failed => scheme.error,
      ChatWorkflowPhase.stopped => foreground.withValues(alpha: 0.38),
      _ => foreground,
    };
    final phaseLabel = switch (agent.phase) {
      ChatWorkflowPhase.starting => l.chatWorkflowStarting,
      ChatWorkflowPhase.running => l.chatWorkflowRunning,
      ChatWorkflowPhase.completed => l.chatWorkflowCompleted,
      ChatWorkflowPhase.failed => l.chatWorkflowFailed,
      ChatWorkflowPhase.stopped => l.chatWorkflowStopped,
    };
    final title = agent.title.isNotEmpty
        ? agent.title
        : agent.type.isNotEmpty
        ? agent.type
        : widget.includesTools
        ? l.chatWorkflowTool
        : l.chatWorkflowSubagent;
    final open = _openId == agent.id;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _openId = open ? null : agent.id),
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.metaIn(foreground),
                  ),
                ),
                const SizedBox(width: 6),
                Text(phaseLabel, style: type.metaIn(muted)),
              ],
            ),
            if (open) _buildDetail(context, agent, type, muted),
          ],
        ),
      ),
    );
  }

  Widget _buildDetail(
    BuildContext context,
    ChatWorkflowAgent agent,
    ChatTranscriptType type,
    Color muted,
  ) {
    final l = context.l10n;
    final usage = agent.usage;
    final facts = [
      if (usage?.toolUses case final uses?) l.chatWorkflowToolUses(uses),
      if (usage?.totalTokens case final tokens?) l.chatWorkflowTokens(tokens),
      if (usage?.durationMs case final ms? when ms >= 1000)
        l.chatWorkflowSeconds((ms / 1000).round()),
    ];
    return Padding(
      padding: const EdgeInsets.only(left: 12, top: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (agent.steps.isNotEmpty)
            for (final step in agent.steps)
              Text(
                step,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.toolIn(muted),
              )
          else if (agent.lastTool.isNotEmpty)
            Text(
              l.chatWorkflowLastTool(agent.lastTool),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.toolIn(muted),
            ),
          if (agent.summary.isNotEmpty)
            Text(agent.summary, style: type.metaIn(muted)),
          if (facts.isNotEmpty)
            Text(facts.join(' · '), style: type.metaIn(muted)),
          if (agent.steps.isEmpty &&
              agent.summary.isEmpty &&
              agent.lastTool.isEmpty &&
              facts.isEmpty)
            Text(l.chatWorkflowNoDetail, style: type.metaIn(muted)),
        ],
      ),
    );
  }
}
