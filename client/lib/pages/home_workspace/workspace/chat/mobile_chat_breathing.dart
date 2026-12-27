import 'package:flutter/material.dart';

/// Pulse the current activity without changing its layout or focus target.
class MobileChatBreathing extends StatefulWidget {
  const MobileChatBreathing({
    super.key,
    required this.active,
    required this.child,
  });
  final bool active;
  final Widget child;

  @override
  State<MobileChatBreathing> createState() => _MobileChatBreathingState();
}

class _MobileChatBreathingState extends State<MobileChatBreathing>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
    value: 1,
  );
  late final _opacity = Tween<double>(
    begin: .58,
    end: 1,
  ).chain(CurveTween(curve: Curves.easeInOut)).animate(_pulse);
  bool _enabled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(MobileChatBreathing oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (_enabled && widget.active) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 1;
    }
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }
}
