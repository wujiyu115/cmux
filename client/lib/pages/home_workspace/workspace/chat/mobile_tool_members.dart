import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Scroll viewport for an expanded mobile tool run.
///
/// Mirrors the Orca mobile `ToolRunMembers` viewport: the height is capped at
/// `min(288, half the window height)`, the newest work is scrolled into view
/// only for live/failed runs ([startsAtEnd]), new work is followed only while
/// the reader stays near the bottom, and the reading position survives a
/// remount through [PageStorage] keyed by [identity].
///
/// A detail expansion changes the child's height but not [followKey], so
/// opening a detail never triggers an automatic jump.
class MobileToolMembers extends StatefulWidget {
  const MobileToolMembers({
    super.key,
    required this.child,
    required this.identity,
    required this.followKey,
    required this.startsAtEnd,
  });

  /// Rows rendered inside the scrollable viewport.
  final Widget child;

  /// Stable key used to remember the scroll position across remounts.
  final String identity;

  /// Changes whenever new work is appended to the run. Only changes to this
  /// value may trigger a follow-the-end scroll.
  final int followKey;

  /// Whether the viewport should open at the newest row (live or failed runs).
  final bool startsAtEnd;

  @override
  State<MobileToolMembers> createState() => _MobileToolMembersState();
}

class _MobileToolMembersState extends State<MobileToolMembers> {
  /// Desktop's 18rem: an expanded run lists this much before it scrolls.
  static const double _membersMinHeight = 288;
  static const double _followRearmPx = 24;

  final ScrollController _controller = ScrollController();
  PageStorageBucket? _bucket;
  bool _initialized = false;
  bool _followsEnd = false;
  bool _pendingFollow = false;
  double? _pendingRestoreTop;
  bool _syncScheduled = false;

  String get _storageId => 'mobileToolMembers.${widget.identity}';

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _bucket = PageStorage.maybeOf(context);
    _loadMemory();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant MobileToolMembers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.identity != oldWidget.identity) {
      _loadMemory();
      _scheduleSync();
      return;
    }
    // Decide whether to follow in the work update itself so a later detail
    // expansion cannot inherit the decision.
    if (widget.followKey != oldWidget.followKey && _followsEnd) {
      _pendingFollow = true;
      _scheduleSync();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleScroll);
    _controller.dispose();
    super.dispose();
  }

  void _loadMemory() {
    final saved = _bucket?.readState(context, identifier: _storageId);
    if (saved is _MobileToolMembersMemory) {
      _followsEnd = saved.followsEnd;
      _pendingRestoreTop = saved.followsEnd ? null : saved.top;
      _pendingFollow = saved.followsEnd;
    } else {
      _followsEnd = widget.startsAtEnd;
      _pendingRestoreTop = null;
      _pendingFollow = widget.startsAtEnd;
    }
  }

  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (!mounted) return;
      _applyPendingSync();
    });
  }

  void _applyPendingSync() {
    final restoreTop = _pendingRestoreTop;
    if (restoreTop != null) {
      _pendingRestoreTop = null;
      _jumpToOffset(restoreTop);
      return;
    }
    if (!_pendingFollow) return;
    _pendingFollow = false;
    _jumpToEnd();
  }

  void _jumpToOffset(double top) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return;
    }
    final max = math.max(0.0, position.maxScrollExtent);
    _controller.jumpTo(top.clamp(0.0, max).toDouble());
  }

  void _jumpToEnd() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return;
    }
    _controller.jumpTo(math.max(0.0, position.maxScrollExtent));
  }

  void _handleScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return;
    }
    final pixels = position.pixels;
    _followsEnd = (position.maxScrollExtent - pixels) <= _followRearmPx;
    _bucket?.writeState(
      context,
      _MobileToolMembersMemory(top: pixels, followsEnd: _followsEnd),
      identifier: _storageId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewportHeight = MediaQuery.maybeSizeOf(context)?.height ?? 0;
    final maxHeight = viewportHeight > 0
        ? math.min(_membersMinHeight, viewportHeight / 2)
        : _membersMinHeight;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          controller: _controller,
          primary: false,
          physics: const ClampingScrollPhysics(),
          child: constraints.hasBoundedWidth
              ? SizedBox(width: constraints.maxWidth, child: widget.child)
              : widget.child,
        ),
      ),
    );
  }
}

class _MobileToolMembersMemory {
  const _MobileToolMembersMemory({required this.top, required this.followsEnd});

  final double top;
  final bool followsEnd;
}
