import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_image_pipeline.dart';
import '../../../../services/chat/chat_image_source.dart';
import 'chat_annotation_editor.dart';
import 'chat_annotation_scope.dart';

/// Opens the full-screen, zoomable preview for [sources], starting at
/// [initialIndex]. Only the visible image decodes, and only at the original
/// role; leaving it (swipe, arrow, close) cancels that request and releases the
/// frame. Nothing here can fetch a URL or read a file: every entry is a
/// [ChatImageSource].
Future<void> showChatImagePreview(
  BuildContext context, {
  required List<ChatImageSource> sources,
  int initialIndex = 0,
  ChatImagePipeline? pipeline,
}) {
  if (sources.isEmpty) return Future<void>.value();
  final index = initialIndex.clamp(0, sources.length - 1);
  // Resolved here: the dialog lives above the transcript, so it cannot see a
  // [ChatAnnotationScope] wrapped around the transcript pane.
  final onAnnotate = ChatAnnotationScope.maybeOf(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: context.l10n.chatImageViewerClose,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (dialogContext, _, _) => ChatImageViewer(
      sources: sources,
      initialIndex: index,
      pipeline: pipeline,
      onAnnotate: onAnnotate,
    ),
  );
}

/// Full-screen preview: one image at a time, swipe or use the arrows to move
/// between a message's images, double-tap / pinch / scroll to zoom, Escape or
/// the close button to dismiss.
class ChatImageViewer extends StatefulWidget {
  const ChatImageViewer({
    super.key,
    required this.sources,
    this.initialIndex = 0,
    this.pipeline,
    this.onAnnotate,
  });

  final List<ChatImageSource> sources;
  final int initialIndex;

  /// Defaults to [ChatImagePipeline.shared].
  final ChatImagePipeline? pipeline;

  /// Draft sink for annotated screenshots; when null the viewer falls back to
  /// an enclosing [ChatAnnotationScope] and hides the annotate action when
  /// there is none.
  final ChatAnnotationAddCallback? onAnnotate;

  @override
  State<ChatImageViewer> createState() => _ChatImageViewerState();
}

class _ChatImageViewerState extends State<ChatImageViewer> {
  late int _index;

  @override
  void initState() {
    super.initState();
    final count = widget.sources.length;
    _index = count == 0 ? 0 : widget.initialIndex.clamp(0, count - 1);
  }

  void _go(int next) {
    if (next < 0 || next >= widget.sources.length || next == _index) return;
    setState(() => _index = next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onAnnotate =
        widget.onAnnotate ?? ChatAnnotationScope.maybeOf(context);
    final count = widget.sources.length;
    if (count == 0) return const SizedBox.shrink();
    return Material(
      type: MaterialType.transparency,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.maybePop(context),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _go(_index - 1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _go(_index + 1),
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _ChatImageViewerPage(
                key: ValueKey('chat-image-viewer-page-$_index'),
                source: widget.sources[_index],
                pipeline: widget.pipeline,
                onPrevious: _index > 0 ? () => _go(_index - 1) : null,
                onNext: _index < count - 1 ? () => _go(_index + 1) : null,
              ),
              if (onAnnotate != null)
                Positioned(
                  top: 4,
                  left: 4,
                  child: SafeArea(
                    child: TpIconButton(
                      icon: Icons.draw_outlined,
                      tooltip: l10n.chatImageAnnotate,
                      color: Colors.white,
                      onTap: () => showChatAnnotationEditor(
                        context,
                        source: widget.sources[_index],
                        onAdd: onAnnotate,
                        pipeline: widget.pipeline,
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 4,
                right: 4,
                child: SafeArea(
                  child: TpIconButton(
                    icon: Icons.close,
                    tooltip: l10n.chatImageViewerClose,
                    color: Colors.white,
                    onTap: () => Navigator.maybePop(context),
                  ),
                ),
              ),
              if (_index > 0)
                Positioned(
                  left: 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: TpIconButton(
                      icon: Icons.chevron_left,
                      color: Colors.white,
                      onTap: () => _go(_index - 1),
                    ),
                  ),
                ),
              if (_index < count - 1)
                Positioned(
                  right: 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: TpIconButton(
                      icon: Icons.chevron_right,
                      color: Colors.white,
                      onTap: () => _go(_index + 1),
                    ),
                  ),
                ),
              if (count > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 12,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: _PageDots(count: count, index: _index),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i == index ? Colors.white : Colors.white38,
            ),
          ),
      ],
    );
  }
}

/// One zoomable image.
///
/// At 1x the pan/zoom recognizers are off and a horizontal drag flings to the
/// next / previous image; once zoomed, [InteractiveViewer] owns pan and pinch
/// and a double tap returns to 1x (which re-enables swiping).
class _ChatImageViewerPage extends StatefulWidget {
  const _ChatImageViewerPage({
    super.key,
    required this.source,
    this.pipeline,
    this.onPrevious,
    this.onNext,
  });

  final ChatImageSource source;
  final ChatImagePipeline? pipeline;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  State<_ChatImageViewerPage> createState() => _ChatImageViewerPageState();
}

class _ChatImageViewerPageState extends State<_ChatImageViewerPage> {
  final TransformationController _transform = TransformationController();
  ChatImageHandle? _handle;
  ChatImagePipeline? _handlePipeline;
  ChatImageSource? _handleSource;
  int? _handleSide;
  Offset? _doubleTapPosition;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransformChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_ChatImageViewerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.source, widget.source)) {
      _transform.value = Matrix4.identity();
      _doubleTapPosition = null;
    }
    _sync();
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransformChanged);
    _release();
    _transform.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    if (!mounted) return;
    setState(() => _zoomed = zoomed);
  }

  int _targetSide() {
    final size = MediaQuery.maybeSizeOf(context);
    if (size == null) return 1024;
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final longest = math.max(size.width, size.height);
    final side = (longest * ratio).round();
    return side < 1 ? 1 : side;
  }

  void _sync() {
    if (!mounted) return;
    final pipeline = widget.pipeline ?? ChatImagePipeline.shared;
    final source = widget.source;
    final side = _targetSide();
    if (_handle != null &&
        identical(_handlePipeline, pipeline) &&
        identical(_handleSource, source) &&
        _handleSide == side) {
      return;
    }
    _release();
    final handle = pipeline.request(
      source,
      role: ChatImageRole.original,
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

  void _release() {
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

  void _retry() {
    _release();
    _sync();
  }

  void _toggleZoom() {
    if (_zoomed) {
      _transform.value = Matrix4.identity();
      return;
    }
    final box = context.size;
    final focal =
        _doubleTapPosition ??
        (box == null
            ? const Offset(0, 0)
            : Offset(box.width / 2, box.height / 2));
    const scale = 2.5;
    // T(focal) * S(scale) * T(-focal), column-major.
    _transform.value = Matrix4.identity()
      ..[0] = scale
      ..[5] = scale
      ..[12] = focal.dx * (1 - scale)
      ..[13] = focal.dy * (1 - scale);
  }

  void _onSwipeEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity <= -180) {
      widget.onNext?.call();
    } else if (velocity >= 180) {
      widget.onPrevious?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final handle = _handle;
    final image = handle?.status == ChatImageStatus.ready
        ? handle?.image
        : null;
    if (image == null) {
      final failed = handle?.status == ChatImageStatus.failed;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failed ? Icons.broken_image_outlined : Icons.image_outlined,
              size: 36,
              color: Colors.white54,
            ),
            const SizedBox(height: 8),
            Text(
              failed ? l10n.chatImageViewerFailed : l10n.chatImageViewerLoading,
              style: const TextStyle(color: Colors.white70),
            ),
            if (failed) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _retry,
                child: Text(l10n.chatImageViewerRetry),
              ),
            ],
          ],
        ),
      );
    }
    return Semantics(
      image: true,
      label: l10n.chatImageViewerZoomHint,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: _zoomed ? null : _onSwipeEnd,
        child: InteractiveViewer(
          transformationController: _transform,
          minScale: 1,
          maxScale: 5,
          panEnabled: _zoomed,
          scaleEnabled: _zoomed,
          clipBehavior: Clip.none,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTapDown: (details) =>
                _doubleTapPosition = details.localPosition,
            onDoubleTap: _toggleZoom,
            child: Center(
              child: RawImage(
                image: image,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.low,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
