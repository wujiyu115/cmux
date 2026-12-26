import 'package:flutter/widgets.dart';
import 'package:shared_ui/shared_ui.dart';

/// One pane owns a live PTY and, once opened, a conversation. Keep the
/// composer mounted across view changes so attachment and send receipts can
/// settle even while the user is handling a prompt in the terminal. The PTY
/// engine belongs to the session, so its view can detach (including resizing).
class SessionPaneView extends StatefulWidget {
  const SessionPaneView({
    required super.key,
    required this.chat,
    required this.child,
  });

  final bool chat;
  final Widget child;

  @override
  State<SessionPaneView> createState() => _SessionPaneViewState();
}

class _SessionPaneViewState extends State<SessionPaneView> {
  Widget? _conversation;

  @override
  Widget build(BuildContext context) {
    if (widget.chat) _conversation = widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_conversation case final conversation?)
          TpKeepAliveLayer(
            active: widget.chat,
            child: ExcludeFocus(
              excluding: !widget.chat,
              child: TickerMode(enabled: widget.chat, child: conversation),
            ),
          ),
        if (!widget.chat) widget.child,
      ],
    );
  }
}
