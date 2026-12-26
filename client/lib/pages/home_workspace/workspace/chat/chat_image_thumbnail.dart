import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_image_pipeline.dart';
import '../../../../services/chat/chat_image_source.dart';

/// Inline preview of one validated in-app image.
///
/// Decoding goes through [ChatImagePipeline], never through the engine
/// directly: the request is clamped to [ChatImageThumbnail.maxSide] physical
/// pixels, shares the pipeline's concurrency and cache budgets, and is dropped
/// when the widget leaves the tree, is marked inactive, or sits inside a
/// disabled [TickerMode].
///
/// An image-dense transcript scrolls without decoding: the *first* request is
/// deferred while an enclosing [Scrollable] is scrolling, and starts as soon as
/// it settles.
class ChatImageThumbnail extends StatefulWidget {
  const ChatImageThumbnail({
    super.key,
    required this.source,
    this.width,
    this.height,
    this.maxSide = 240,
    this.borderRadius = 8,
    this.fit = BoxFit.cover,
    this.onTap,
    this.semanticLabel,
    this.active = true,
    this.pipeline,
  });

  final ChatImageSource source;

  /// Logical box. When null the other dimension (or [maxSide]) is used, so the
  /// decode target never depends on the ambient layout.
  final double? width;
  final double? height;

  /// Logical longest-side fallback when neither [width] nor [height] is given.
  final double maxSide;

  final double borderRadius;
  final BoxFit fit;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// False when the host knows the row is offscreen: the pending decode is
  /// cancelled and nothing new is requested.
  final bool active;

  /// Defaults to [ChatImagePipeline.shared].
  final ChatImagePipeline? pipeline;

  @override
  State<ChatImageThumbnail> createState() => _ChatImageThumbnailState();
}

class _ChatImageThumbnailState extends State<ChatImageThumbnail> {
  ChatImageHandle? _handle;
  ChatImagePipeline? _handlePipeline;
  ChatImageSource? _handleSource;
  int? _handleSide;

  ScrollPosition? _scrollPosition;
  bool _scrolling = false;

  ChatImagePipeline get _pipeline =>
      widget.pipeline ?? ChatImagePipeline.shared;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _scrollPosition)) {
      _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
      _scrollPosition = position;
      position?.isScrollingNotifier.addListener(_onScrollChanged);
      _scrolling = position?.isScrollingNotifier.value ?? false;
    }
    _syncRequest();
  }

  @override
  void didUpdateWidget(ChatImageThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRequest();
  }

  void _onScrollChanged() {
    final scrolling = _scrollPosition?.isScrollingNotifier.value ?? false;
    if (scrolling == _scrolling) return;
    _scrolling = scrolling;
    if (!scrolling) _syncRequest();
  }

  double _boxSide() {
    final width = widget.width;
    final height = widget.height;
    if (width != null && height != null) return math.max(width, height);
    return width ?? height ?? widget.maxSide;
  }

  int _decodeSide() {
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final side = (_boxSide() * ratio).round();
    return side < 1 ? 1 : side;
  }

  void _syncRequest() {
    if (!mounted) return;
    if (!widget.active) {
      _releaseHandle();
      return;
    }
    // New decodes wait for the scroll to settle; a ready frame stays mounted.
    if (_scrolling) return;
    if (!TickerMode.valuesOf(context).enabled) return;

    final pipeline = _pipeline;
    final source = widget.source;
    final side = _decodeSide();
    if (_handle != null &&
        identical(_handlePipeline, pipeline) &&
        identical(_handleSource, source) &&
        _handleSide == side) {
      return;
    }
    _releaseHandle();
    final handle = pipeline.request(
      source,
      role: ChatImageRole.thumbnail,
      targetSide: side,
    );
    _handle = handle;
    _handlePipeline = pipeline;
    _handleSource = source;
    _handleSide = side;
    handle.addListener(_onHandleChanged);
  }

  void _onHandleChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _releaseHandle() {
    final handle = _handle;
    _handle = null;
    _handlePipeline = null;
    _handleSource = null;
    _handleSide = null;
    if (handle != null) {
      handle.removeListener(_onHandleChanged);
      handle.dispose();
    }
  }

  @override
  void dispose() {
    _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
    _scrollPosition = null;
    _releaseHandle();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final handle = _handle;
    final ready = handle?.status == ChatImageStatus.ready;
    final image = ready ? handle?.image : null;
    final failed = handle?.status == ChatImageStatus.failed;
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(widget.borderRadius);

    Widget content;
    if (image != null) {
      content = RawImage(
        image: image,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        filterQuality: FilterQuality.low,
      );
    } else {
      content = ColoredBox(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        child: Center(
          child: Icon(
            failed ? Icons.broken_image_outlined : Icons.image_outlined,
            size: 18,
            color: colors.onSurfaceVariant.withValues(alpha: 0.55),
          ),
        ),
      );
    }

    Widget tile = SizedBox(
      width: widget.width,
      height: widget.height,
      child: ClipRRect(borderRadius: radius, child: content),
    );

    if (widget.onTap != null) {
      tile = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: tile,
        ),
      );
    }

    return Semantics(
      image: true,
      button: widget.onTap != null,
      label:
          widget.semanticLabel ??
          widget.source.name ??
          context.l10n.chatImageThumbnailOpen,
      child: tile,
    );
  }
}
