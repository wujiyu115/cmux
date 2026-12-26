import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../l10n/l10n_extensions.dart';

class MobileChatProgress extends StatefulWidget {
  const MobileChatProgress({
    super.key,
    required this.started,
    required this.foreground,
    this.activity,
  });
  final DateTime? started;
  final Color foreground;

  /// What the running turn is doing right now (current tool/subagent).
  final String? activity;
  @override
  State<MobileChatProgress> createState() => _MobileChatProgressState();
}

class _MobileChatProgressState extends State<MobileChatProgress> {
  Timer? _timer;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (TickerMode.valuesOf(context).enabled && widget.started != null) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.started == null
        ? 0
        : DateTime.now().difference(widget.started!).inSeconds;
    final muted = widget.foreground.withValues(alpha: .59);
    final l = context.l10n;
    final activity = widget.activity?.trim() ?? '';
    final elapsed = seconds > 0 ? l.mobileChatElapsed(seconds) : '';
    final label = activity.isEmpty
        ? (elapsed.isEmpty ? l.mobileChatWorking : elapsed)
        : elapsed.isEmpty
        ? activity
        : '$activity · $elapsed';
    final running = activity.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Row(
        children: [
          if (running)
            Padding(
              padding: const EdgeInsets.all(1.5),
              child: SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: muted,
                ),
              ),
            )
          else
            Icon(Icons.monitor_heart_outlined, size: 17, color: muted),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: muted, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

/// Track scrolling outside the lazy list so streaming updates never pull the
/// reader away from earlier messages.
class MobileChatHistory extends StatefulWidget {
  const MobileChatHistory({
    super.key,
    required this.controller,
    required this.child,
  });
  final ScrollController controller;
  final Widget child;
  @override
  State<MobileChatHistory> createState() => _MobileChatHistoryState();
}

class _MobileChatHistoryState extends State<MobileChatHistory> {
  bool _show = false;
  void _sync() {
    if (!mounted || !widget.controller.hasClients) return;
    final show = widget.controller.position.extentAfter > 120;
    if (show != _show) setState(() => _show = show);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (event) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
          return false;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (_show)
              Positioned(
                right: 12,
                bottom: 6,
                child: IconButton.filledTonal(
                  tooltip: context.l10n.mobileChatJump,
                  icon: const Icon(Icons.arrow_downward),
                  onPressed: () async {
                    final controller = widget.controller;
                    if (!controller.hasClients) return;
                    await controller.animateTo(
                      controller.position.maxScrollExtent,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                    );
                    if (mounted && controller.hasClients) {
                      controller.jumpTo(controller.position.maxScrollExtent);
                    }
                  },
                ),
              ),
          ],
        ),
      );
}
