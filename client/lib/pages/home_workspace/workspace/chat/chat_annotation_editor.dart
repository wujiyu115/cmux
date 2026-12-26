import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_annotation.dart';
import '../../../../services/chat/chat_annotation_renderer.dart';
import '../../../../services/chat/chat_image_pipeline.dart';
import '../../../../services/chat/chat_image_source.dart';
import 'chat_annotation_painter.dart';
import 'chat_annotation_scope.dart';

/// Opens the screenshot annotation editor for [source].
///
/// Nothing is produced until the user confirms: the editor keeps boxes in
/// normalized coordinates on top of the untouched original and only then
/// rasterizes a new PNG attachment handed to [onAdd].
Future<bool?> showChatAnnotationEditor(
  BuildContext context, {
  required ChatImageSource source,
  required ChatAnnotationAddCallback onAdd,
  ChatImagePipeline? pipeline,
}) {
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: context.l10n.chatAnnotationClose,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (_, _, _) => ScaffoldMessenger(
      child: ChatAnnotationEditor(
        source: source,
        onAdd: onAdd,
        pipeline: pipeline,
      ),
    ),
  );
}

class ChatAnnotationEditor extends StatefulWidget {
  const ChatAnnotationEditor({
    super.key,
    required this.source,
    required this.onAdd,
    this.pipeline,
  });

  final ChatImageSource source;
  final ChatAnnotationAddCallback onAdd;
  final ChatImagePipeline? pipeline;

  @override
  State<ChatAnnotationEditor> createState() => _ChatAnnotationEditorState();
}

class _ChatAnnotationEditorState extends State<ChatAnnotationEditor> {
  final TextEditingController _note = TextEditingController();
  ChatImageHandle? _handle;
  ChatAnnotations _doc = const ChatAnnotations.empty();
  Offset? _start;
  Rect? _draft;
  int? _selected;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    _release();
    _note.dispose();
    super.dispose();
  }

  int _targetSide() {
    final size = MediaQuery.maybeSizeOf(context);
    if (size == null) return 1024;
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final side = (math.max(size.width, size.height) * ratio).round();
    return side < 1 ? 1 : side;
  }

  void _sync() {
    if (!mounted || _handle != null) return;
    final handle = (widget.pipeline ?? ChatImagePipeline.shared).request(
      widget.source,
      role: ChatImageRole.original,
      targetSide: _targetSide(),
    );
    _handle = handle;
    handle.addListener(_onHandleChanged);
  }

  void _onHandleChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _release() {
    final handle = _handle;
    _handle = null;
    handle?.removeListener(_onHandleChanged);
    handle?.dispose();
  }

  void _retry() {
    _release();
    _sync();
  }

  void _select(int? index) {
    setState(() {
      _selected = index;
      _note.text = index == null ? '' : _doc.boxes[index].note;
    });
  }

  int? _hitTest(Offset point) {
    for (var i = _doc.boxes.length - 1; i >= 0; i--) {
      if (_doc.boxes[i].rect.contains(point)) return i;
    }
    return null;
  }

  void _onPanStart(Offset local, Size size) {
    if (_busy) return;
    final point = ChatAnnotations.toNormalized(local, size);
    final hit = _hitTest(point);
    if (hit != null) {
      _start = null;
      _draft = null;
      _select(hit);
      return;
    }
    _start = point;
  }

  void _onPanUpdate(Offset local, Size size) {
    final start = _start;
    if (start == null) return;
    final current = ChatAnnotations.toNormalized(local, size);
    setState(() => _draft = Rect.fromPoints(start, current));
  }

  void _onPanEnd() {
    final draft = _draft;
    _start = null;
    _draft = null;
    if (draft == null) return;
    final box = ChatAnnotations.normalize(draft);
    if (box == null) {
      if (mounted) setState(() {});
      return;
    }
    if (_doc.isFull) {
      setState(() {});
      _snack(context.l10n.chatAnnotationLimit);
      return;
    }
    final next = _doc.add(box);
    _doc = next;
    _select(next.length - 1);
  }

  void _undo() {
    if (!_doc.canUndo) return;
    final next = _doc.undo();
    _doc = next;
    if (next.isEmpty) {
      _select(null);
    } else if ((_selected ?? 0) >= next.length) {
      _select(next.length - 1);
    } else if (_selected != null) {
      _note.text = next.boxes[_selected!].note;
      setState(() {});
    } else {
      setState(() {});
    }
  }

  void _deleteSelected() {
    final index = _selected;
    if (index == null) return;
    _doc = _doc.removeAt(index);
    _select(_doc.isEmpty ? null : math.min(index, _doc.length - 1));
  }

  void _onNoteChanged(String value) {
    final index = _selected;
    if (index == null) return;
    _doc = _doc.updateNote(index, value);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    final attachment = await ChatAnnotationRenderer.render(
      source: widget.source,
      annotations: _doc,
    );
    if (!mounted) return;
    if (attachment == null) {
      setState(() => _busy = false);
      _snack(context.l10n.chatAnnotationFailed);
      return;
    }
    if (widget.onAdd(attachment, _doc.notesText)) {
      Navigator.of(context).pop(true);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(context.l10n.chatAnnotationFull);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => _close(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Column(
              children: [
                _bar(l10n),
                Expanded(child: _canvas(l10n)),
                _footer(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _close() {
    if (_busy) return;
    Navigator.of(context).maybePop();
  }

  Widget _bar(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          TpIconButton(
            icon: Icons.close,
            tooltip: l10n.chatAnnotationClose,
            color: Colors.white,
            onTap: _close,
          ),
          Expanded(
            child: Text(
              l10n.chatAnnotationTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TpIconButton(
            icon: Icons.undo,
            tooltip: l10n.chatAnnotationUndo,
            color: _doc.canUndo ? Colors.white : Colors.white38,
            onTap: _doc.canUndo ? _undo : null,
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: _busy ? null : _confirm,
            child: Text(l10n.chatAnnotationConfirm),
          ),
        ],
      ),
    );
  }

  Widget _canvas(AppLocalizations l10n) {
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
    final natural = Size(image.width.toDouble(), image.height.toDouble());
    return LayoutBuilder(
      builder: (context, constraints) {
        final fitted = applyBoxFit(
          BoxFit.contain,
          natural,
          constraints.biggest,
        );
        final size = fitted.destination;
        if (size.isEmpty) return const SizedBox.shrink();
        return Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RawImage(
                  image: image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.low,
                ),
                GestureDetector(
                  key: const ValueKey('chat-annotation-canvas'),
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (d) => _onPanStart(d.localPosition, size),
                  onPanUpdate: (d) => _onPanUpdate(d.localPosition, size),
                  onPanEnd: (_) => _onPanEnd(),
                  child: CustomPaint(
                    painter: ChatAnnotationPainter(
                      boxes: _doc.boxes,
                      draft: _draft,
                      selected: _selected,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _footer(AppLocalizations l10n) {
    final index = _selected;
    if (index == null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          l10n.chatAnnotationDrawHint,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Text(
            l10n.chatAnnotationNoteLabel(index + 1),
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _note,
              maxLength: ChatAnnotations.maxNoteLength,
              onChanged: _onNoteChanged,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                counterText: '',
                isDense: true,
                hintText: l10n.chatAnnotationNoteHint,
                hintStyle: const TextStyle(color: Colors.white38),
              ),
            ),
          ),
          TpIconButton(
            icon: Icons.delete_outline,
            tooltip: l10n.chatAnnotationDelete,
            color: Colors.white,
            onTap: _deleteSelected,
          ),
        ],
      ),
    );
  }
}
