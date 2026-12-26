import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../services/chat/chat_annotation.dart';

/// Paints the numbered boxes on top of the editor's image. Everything is
/// normalized (0..1), so the overlay is correct at any display size and never
/// touches the image pixels.
class ChatAnnotationPainter extends CustomPainter {
  const ChatAnnotationPainter({
    required this.boxes,
    required this.draft,
    required this.selected,
    super.repaint,
  });

  final List<ChatAnnotation> boxes;

  /// The rectangle currently being dragged, normalized.
  final Rect? draft;
  final int? selected;

  static const Color _color = Color(0xFFE53935);

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);
    final stroke = math.max(2.0, shortest * 0.006);
    final radius = math.max(11.0, shortest * 0.028);
    for (var i = 0; i < boxes.length; i++) {
      final isSelected = i == selected;
      _paintBox(
        canvas,
        size,
        _scale(boxes[i].rect, size),
        stroke: isSelected ? stroke * 1.6 : stroke,
        radius: radius,
        fill: _color.withValues(alpha: isSelected ? 0.28 : 0.16),
        strokeColor: isSelected ? Colors.white : _color,
        badge: '${i + 1}',
      );
    }
    final draftRect = draft;
    if (draftRect != null) {
      _paintBox(
        canvas,
        size,
        _scale(draftRect, size),
        stroke: stroke,
        radius: radius,
        fill: _color.withValues(alpha: 0.1),
        strokeColor: _color.withValues(alpha: 0.9),
        badge: '${boxes.length + 1}',
      );
    }
  }

  Rect _scale(Rect normalized, Size size) => Rect.fromLTRB(
    normalized.left * size.width,
    normalized.top * size.height,
    normalized.right * size.width,
    normalized.bottom * size.height,
  );

  void _paintBox(
    Canvas canvas,
    Size size,
    Rect rect, {
    required double stroke,
    required double radius,
    required Color fill,
    required Color strokeColor,
    required String badge,
  }) {
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius * 0.5));
    canvas.drawRRect(rrect, Paint()..color = fill);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round
        ..color = strokeColor,
    );
    final cx = (rect.left + radius)
        .clamp(radius, math.max(radius, size.width - radius))
        .toDouble();
    final cy = (rect.top + radius)
        .clamp(radius, math.max(radius, size.height - radius))
        .toDouble();
    final center = Offset(cx, cy);
    canvas.drawCircle(center, radius, Paint()..color = _color);
    final painter = TextPainter(
      text: TextSpan(
        text: badge,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 1.25,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(ChatAnnotationPainter oldDelegate) =>
      oldDelegate.boxes != boxes ||
      oldDelegate.draft != draft ||
      oldDelegate.selected != selected;
}
