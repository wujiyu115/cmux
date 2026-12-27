import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import '../../../../services/chat/mobile_chat_disclosures.dart';
import 'mobile_chat_breathing.dart';
import 'chat_transcript_type.dart';
import 'mobile_chat_duration.dart';

/// Orca-like roster of one turn's delegated subagent tasks.
///
/// Reads only the bounded [ChatWorkflowState] the service published: no bar, no
/// percentage. A single subagent stands as one row; two or more collapse behind
/// one summary row whose children open their own inline detail on tap.
class MobileChatWorkflow extends StatefulWidget {
  const MobileChatWorkflow({
    super.key,
    required this.workflow,
    required this.foreground,
    required this.includesTools,
    this.now,
    this.disclosures,
    this.transcript,
    this.scope = '',
  });

  final ChatWorkflowState workflow;
  final MobileChatDisclosures? disclosures;
  final String scope;
  final ValueListenable<ChatTranscriptSnapshot>? transcript;
  final Color foreground;

  /// True when bare tool calls are tracked too, so only tasks naming an agent
  /// type count as subagents.
  final bool includesTools;

  /// Test seam; defaults to the wall clock.
  final DateTime Function()? now;

  @override
  State<MobileChatWorkflow> createState() => _MobileChatWorkflowState();
}

/// Colors and text roles threaded through the row builders.
typedef _Look = ({
  AppLocalizations l,
  ChatTranscriptType type,
  Color fg,
  Color muted,
  Color error,
});

Widget _line(String value, TextStyle style, {int maxLines = 1}) => Text(
  value,
  maxLines: maxLines,
  overflow: TextOverflow.ellipsis,
  style: style,
);

class _MobileChatWorkflowState extends State<MobileChatWorkflow> {
  Timer? _timer;
  bool _tickerEnabled = true;
  final _local = MobileChatDisclosures();
  MobileChatDisclosures get _choices => widget.disclosures ?? _local;

  DateTime get _now => (widget.now ?? DateTime.now)();

  List<ChatWorkflowAgent> get _agents => [
    for (final agent in widget.workflow.agents)
      if (!widget.includesTools || agent.type.isNotEmpty) agent,
  ];

  /// A clock is only worth ticking while some visible task is still working.
  void _syncTimer() {
    final want =
        _tickerEnabled &&
        _agents.any((a) => a.phase.working && a.startedAtMs != null);
    if (want == (_timer != null)) return;
    _timer?.cancel();
    _timer = want
        ? Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncTimer();
  }

  @override
  void didUpdateWidget(MobileChatWorkflow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  /// Seconds one row prints, or `null` when nothing is known yet.
  int? _agentSeconds(ChatWorkflowAgent agent, int nowMs) {
    final start = agent.startedAtMs;
    if (agent.phase.working) {
      if (start == null) return null;
      final ms = nowMs - start;
      return ms < 1000 ? null : ms ~/ 1000;
    }
    final settled = agent.settledAtMs;
    final known =
        agent.usage?.durationMs ??
        (start == null || settled == null ? null : settled - start);
    if (known == null || known < 1000) return null;
    return (known / 1000).round();
  }

  /// Roster span: first start to the last settle (or now while anything runs).
  int? _rosterSeconds(List<ChatWorkflowAgent> agents, int nowMs) {
    final starts = [
      for (final agent in agents) agent.startedAtMs,
    ].whereType<int>();
    if (starts.isEmpty) return null;
    final start = starts.reduce((a, b) => a < b ? a : b);
    final ends = <int>[];
    for (final agent in agents) {
      if (agent.phase.working) continue;
      final duration = agent.usage?.durationMs;
      final settled =
          agent.settledAtMs ??
          (agent.startedAtMs == null || duration == null
              ? null
              : agent.startedAtMs! + duration);
      if (settled != null) ends.add(settled);
    }
    final working = agents.any((a) => a.phase.working);
    if (!working && ends.isEmpty) return null;
    final stop = working ? nowMs : ends.reduce((a, b) => a > b ? a : b);
    final ms = stop - start;
    if (ms < 1000) return null;
    return working ? ms ~/ 1000 : (ms / 1000).round();
  }

  List<String> _usageFacts(ChatWorkflowAgent agent, AppLocalizations l) {
    final usage = agent.usage;
    if (usage == null) return const [];
    return [
      if (usage.toolUses case final uses?) l.chatWorkflowToolUses(uses),
      if (usage.totalTokens case final tokens?) l.chatWorkflowTokens(tokens),
      if (usage.durationMs case final ms? when ms >= 1000)
        l.chatWorkflowSeconds((ms / 1000).round()),
    ];
  }

  bool _hasDetail(ChatWorkflowAgent a) =>
      a.steps.isNotEmpty ||
      a.summary.isNotEmpty ||
      a.lastTool.isNotEmpty ||
      !(a.usage?.isEmpty ?? true);

  String _stateSegment(AppLocalizations l, List<ChatWorkflowAgent> agents) {
    final phases = {for (final agent in agents) agent.phase};
    if (phases.length == 1) {
      return switch (phases.first) {
        ChatWorkflowPhase.starting => l.chatWorkflowStarting,
        ChatWorkflowPhase.running => l.chatWorkflowRunning,
        ChatWorkflowPhase.completed => l.chatWorkflowCompleted,
        ChatWorkflowPhase.failed => l.chatWorkflowFailed,
        ChatWorkflowPhase.stopped => l.chatWorkflowStopped,
      };
    }
    int of(bool Function(ChatWorkflowPhase) test) =>
        agents.where((agent) => test(agent.phase)).length;
    final running = of((p) => p.working);
    final failed = of((p) => p == ChatWorkflowPhase.failed);
    final completed = of((p) => p == ChatWorkflowPhase.completed);
    final stopped = of((p) => p == ChatWorkflowPhase.stopped);
    return [
      if (running > 0) l.chatWorkflowRunningCount(running),
      if (completed > 0) l.chatWorkflowCompletedCount(completed),
      if (failed > 0) l.chatWorkflowFailedCount(failed),
      if (stopped > 0) l.chatWorkflowStoppedCount(stopped),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final agents = _agents;
    if (agents.isEmpty) return const SizedBox.shrink();
    final fg = widget.foreground;
    final _Look look = (
      l: context.l10n,
      type: ChatTranscriptType.of(context),
      fg: fg,
      muted: fg.withValues(alpha: 0.6),
      error: Theme.of(context).colorScheme.error,
    );
    final nowMs = _now.millisecondsSinceEpoch;
    final group =
        'roster:${widget.scope}:${agents.first.id}:${agents.first.startedAtMs}';
    final expanded = _choices[group] ?? false;
    final live = agents.any((a) => a.phase.working);

    if (agents.length == 1) {
      final agent = agents.single;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: KeyedSubtree(
          key: ValueKey('mobileSubagentSingle.${agent.id}'),
          child: _agentRow(agent, look, nowMs),
        ),
      );
    }

    final seconds = _rosterSeconds(agents, nowMs);
    final failed = agents.any((a) => a.phase == ChatWorkflowPhase.failed);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            key: const ValueKey('mobileSubagentSummary'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _choices[group] = !expanded),
            child: Row(
              children: [
                MobileChatBreathing(
                  active: live,
                  child: Icon(Icons.smart_toy, size: 16, color: look.muted),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 3,
                    children: [
                      Text(
                        live
                            ? look.l.mobileSubagentsLive(agents.length)
                            : look.l.mobileSubagentRanCount(agents.length),
                        style: look.type.metaIn(fg),
                      ),
                      Text(
                        _stateSegment(look.l, agents),
                        style: look.type.metaIn(
                          failed ? look.error : look.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (seconds != null) ...[
                  const SizedBox(width: 6),
                  _line(
                    formatMobileChatDuration(look.l, seconds),
                    look.type.metaIn(look.muted),
                  ),
                ],
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: look.muted,
                ),
              ],
            ),
          ),
          if (expanded)
            for (final agent in agents) _agentRow(agent, look, nowMs),
        ],
      ),
    );
  }

  Widget _agentRow(ChatWorkflowAgent agent, _Look look, int nowMs) {
    final identity = 'agent:${widget.scope}:${agent.id}:${agent.startedAtMs}';
    final open = _choices[identity] ?? false;
    final tappable = _hasDetail(agent);
    final isFailed = agent.phase == ChatWorkflowPhase.failed;
    final accent = switch (agent.phase) {
      ChatWorkflowPhase.failed => look.error,
      ChatWorkflowPhase.completed => look.muted,
      ChatWorkflowPhase.stopped => look.fg.withValues(alpha: 0.38),
      _ => look.fg,
    };
    final title = [
      agent.title,
      agent.type,
      look.l.chatWorkflowSubagent,
    ].firstWhere((value) => value.isNotEmpty);
    final steps = agent.steps;
    final preview = agent.phase.working
        ? [
            if (steps.isNotEmpty) steps.last,
            agent.lastTool,
            look.l.mobileSubagentWorking,
          ].firstWhere((value) => value.isNotEmpty)
        : agent.summary.split(RegExp(r'\n|(?<=[。！？])|(?<=[.!?])\s')).first;
    final seconds = _agentSeconds(agent, nowMs);
    return GestureDetector(
      key: ValueKey('mobileSubagent.${agent.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: tappable ? () => _showDetail(agent, look, title) : null,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                MobileChatBreathing(
                  active: agent.phase.working,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _line(
                    title,
                    look.type.metaIn(isFailed ? look.error : look.fg),
                  ),
                ),
                if (!agent.phase.working)
                  _line(
                    _stateSegment(look.l, [agent]),
                    look.type.metaIn(accent),
                  ),
                if (seconds != null) ...[
                  const SizedBox(width: 8),
                  _line(
                    formatMobileChatDuration(look.l, seconds),
                    look.type.metaIn(look.muted),
                  ),
                ],
                if (tappable)
                  IconButton(
                    key: ValueKey('mobileSubagentToggle.${agent.id}'),
                    tooltip: open
                        ? MaterialLocalizations.of(context).expandedIconTapHint
                        : MaterialLocalizations.of(
                            context,
                          ).collapsedIconTapHint,
                    iconSize: 17,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _choices[identity] = !open),
                    icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                  ),
              ],
            ),
            if (preview.isNotEmpty && !(open && tappable))
              Padding(
                padding: const EdgeInsets.only(left: 14, top: 2),
                child: _line(preview, look.type.metaIn(look.muted)),
              ),
            if (open && tappable) _detailRow(agent, look),
          ],
        ),
      ),
    );
  }

  void _showDetail(ChatWorkflowAgent agent, _Look look, String title) {
    final source = widget.transcript;
    final session = source?.value.sessionId;
    final family = source?.value.family;
    var latest = agent;
    Widget sheet() => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: look.type.bodyIn(look.fg)),
            Text(
              [
                if (latest.type.isNotEmpty) latest.type,
                _stateSegment(look.l, [latest]),
              ].join(' · '),
              style: look.type.metaIn(look.muted),
            ),
            const SizedBox(height: 8),
            _detailRow(latest, look, full: true),
          ],
        ),
      ),
    );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      builder: (_) => source == null
          ? sheet()
          : ValueListenableBuilder(
              valueListenable: source,
              builder: (_, snapshot, _) {
                if (snapshot.sessionId == session &&
                    snapshot.family == family) {
                  latest =
                      snapshot.controls?.workflow?.agents
                          .where(
                            (a) =>
                                a.id == agent.id &&
                                a.startedAtMs == agent.startedAtMs,
                          )
                          .firstOrNull ??
                      latest;
                }
                return sheet();
              },
            ),
    );
  }

  Widget _detailRow(ChatWorkflowAgent agent, _Look look, {bool full = false}) {
    final facts = _usageFacts(agent, look.l);
    final muted = look.type.metaIn(look.muted);
    final tool = look.type.toolIn(look.muted);
    return Padding(
      key: ValueKey('mobileSubagentDetail.${agent.id}'),
      padding: const EdgeInsets.only(left: 14, top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final step in agent.steps)
            full ? Text(step, style: tool) : _line(step, tool),
          if (agent.lastTool.isNotEmpty)
            _line(look.l.chatWorkflowLastTool(agent.lastTool), tool),
          if (agent.summary.isNotEmpty)
            full
                ? SelectableText(agent.summary, style: muted)
                : _line(agent.summary, muted, maxLines: 3),
          if (facts.isNotEmpty) _line(facts.join(' · '), muted),
        ],
      ),
    );
  }
}
