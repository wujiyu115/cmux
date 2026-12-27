import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import 'mobile_chat_duration.dart';
import 'mobile_chat_breathing.dart';
import 'mobile_tool_members.dart';

/// Builds one row inside an expanded tool run.
typedef MobileChatRowBuilder = Widget Function(
  BuildContext context,
  ChatTranscriptRow row,
  int index,
);

/// Orca-like mobile tool-call run: a single tappable header summarizing a
/// consecutive group of tool rows, expanding into the rows themselves.
///
/// A pure projection: the parent owns [expanded] / [onToggle] and builds the
/// children through [rowBuilder], so this widget never touches cubits or IO.
class MobileChatToolRun extends StatefulWidget {
  const MobileChatToolRun({
    super.key,
    required this.rows,
    required this.expanded,
    required this.onToggle,
    required this.foreground,
    required this.rowBuilder,
    this.active = false,
    this.identity,
    this.now,
  });

  final List<ChatTranscriptRow> rows;
  final bool expanded;
  final VoidCallback onToggle;
  final Color foreground;
  final MobileChatRowBuilder rowBuilder;

  /// True while this is the trailing run of a working turn. Between two tool
  /// calls no row is marked running, but the header stays live to avoid a
  /// running -> settled -> running flicker once the next call arrives.
  final bool active;
  final String? identity;

  /// Clock override for tests; defaults to [DateTime.now].
  final DateTime Function()? now;

  @override
  State<MobileChatToolRun> createState() => _MobileChatToolRunState();
}

class _MobileChatToolRunState extends State<MobileChatToolRun> {
  static const Set<String> _commandTools = {
    'bash',
    'shell',
    'exec',
    'exec_command',
    'local_shell',
    'run_command',
    'terminal',
  };

  Timer? _timer;
  bool _tickerEnabled = true;
  String? _observedRowId;
  DateTime? _observedAt;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  ChatTranscriptRow? get _runningRow {
    for (final row in widget.rows.reversed) {
      if (row.running) return row;
    }
    final last = widget.rows.lastOrNull;
    if (!widget.active || last == null || last.failed || last.interrupted) {
      return null;
    }
    return last;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _resync();
  }

  @override
  void didUpdateWidget(covariant MobileChatToolRun oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resync();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  /// Keeps the 1s tick alive only while a row is running, the tree is visible,
  /// and the widget owns a real running observation window.
  void _resync() {
    final running = _runningRow;
    if (_tickerEnabled &&
        _timer != null &&
        running?.id == _observedRowId &&
        running?.running == true) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    if (running == null || !running.running) {
      _observedRowId = null;
      _observedAt = null;
      return;
    }
    if (_observedRowId != running.id) {
      _observedRowId = running.id;
      _observedAt = _now();
    }
    if (!_tickerEnabled) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.rows.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final muted = widget.foreground.withValues(alpha: 0.62);
    final running = _runningRow;
    final failed = widget.rows.where((row) => row.failed).length;
    final interrupted = widget.rows.where((r) => r.interrupted).length;
    final errorColor = scheme.error;

    final List<InlineSpan> spans;
    if (running != null) {
      final name = running.toolName.trim();
      final label = name.isEmpty
          ? l.mobileToolRunRunningGeneric
          : l.mobileToolRunRunning(name);
      final started = running.running ? running.at ?? _observedAt : null;
      final seconds = started == null
          ? 0
          : _now().difference(started).inSeconds;
      final elapsed = seconds >= 1 ? formatMobileChatDuration(l, seconds) : '';
      spans = [
        TextSpan(text: label),
        if (elapsed.isNotEmpty) TextSpan(text: ' · $elapsed'),
      ];
    } else {
      final count = widget.rows.length;
      final allCommands =
          widget.rows.every(
            (row) => _commandTools.contains(row.toolName.trim().toLowerCase()),
          ) &&
          count > 0;
      final summary = allCommands
          ? l.mobileToolRunCommands(count)
          : l.mobileToolRunTools(count);
      spans = [TextSpan(text: summary)];
    }
    if (failed > 0) {
      spans.addAll([
        const TextSpan(text: ' · '),
        TextSpan(
          text: l.mobileToolRunFailed(failed),
          style: TextStyle(color: errorColor),
        ),
      ]);
    }
    if (interrupted > 0) {
      spans.add(
        TextSpan(text: ' · ${l.mobileToolRunInterrupted(interrupted)}'),
      );
    }
    final icon = failed > 0
        ? Icons.error_outline
        : running == null && interrupted > 0
        ? Icons.stop_circle_outlined
        : _commandTools.contains(running?.toolName.trim().toLowerCase())
        ? Icons.terminal
        : Icons.build_outlined;
    final leading = Icon(
      icon,
      size: 20,
      color: failed > 0 ? errorColor : muted,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: ValueKey('mobileToolRun.${widget.rows.first.id}'),
          onTap: widget.onToggle,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: MobileChatBreathing(
                    active: running != null,
                    child: Row(
                      children: [
                        leading,
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(children: spans),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: running != null
                                  ? widget.foreground.withValues(alpha: 0.82)
                                  : muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: Icon(
                    widget.expanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.expanded)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: MobileToolMembers(
              identity: widget.identity ?? widget.rows.first.id,
              startsAtEnd: running != null || failed > 0,
              followKey: Object.hash(
                widget.rows.length,
                failed,
                interrupted,
                running?.id,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < widget.rows.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    KeyedSubtree(
                      key: ValueKey(i),
                      child: KeyedSubtree(
                        key: ValueKey('mobileToolRunRow.${widget.rows[i].id}'),
                        child: widget.rowBuilder(context, widget.rows[i], i),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
