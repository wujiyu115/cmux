import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart'
    show Color, FontWeight, TextStyle, TextPainter, TextSpan;

import 'chat_annotation.dart';
import 'chat_attachment.dart';
import 'chat_image_source.dart';

/// Rasterizes [annotations] onto a **copy** of [source].
///
/// The source bytes are never modified and the output is a brand new PNG that
/// goes through [ChatAttachment.parse], so an annotated screenshot keeps the
/// exact same validation and size limits as a picked file. Decoding and
/// encoding are bounded by [maxSide] / [maxPixels]; when the PNG does not fit
/// in [ChatAttachment.maxBytes] the image is re-encoded at lower scales.
class ChatAnnotationRenderer {
  const ChatAnnotationRenderer._();

  static const int maxSide = 2048;
  static const int maxPixels = maxSide * maxSide;
  static const double _minScale = 0.25;

  static const List<double> _steps = [1.0, 0.75, 0.5, 0.35];

  static Future<ChatAttachment?> render({
    required ChatImageSource source,
    required ChatAnnotations annotations,
    String name = 'annotated.png',
  }) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(source.bytes);
    ui.ImageDescriptor? descriptor;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      for (final step in _steps) {
        final size = _targetSize(descriptor, step);
        if (size.width < 1 || size.height < 1) continue;
        final bytes = await _encode(descriptor, size, annotations.boxes);
        if (bytes == null ||
            bytes.isEmpty ||
            bytes.length > ChatAttachment.maxBytes) {
          continue;
        }
        try {
          final attachment = ChatAttachment.parse(name, bytes);
          return attachment.mime == 'image/png' ? attachment : null;
        } on FormatException {
          return null;
        }
      }
      return null;
    } on Object {
      return null;
    } finally {
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  static ({int width, int height}) _targetSize(
    ui.ImageDescriptor descriptor,
    double step,
  ) {
    final w = descriptor.width;
    final h = descriptor.height;
    if (w <= 0 || h <= 0) return (width: 0, height: 0);
    final longest = math.max(w, h);
    var scale = math.min(1.0, maxSide / longest) * step;
    if (scale < _minScale) scale = _minScale;
    var width = math.max(1, (w * scale).round());
    var height = math.max(1, (h * scale).round());
    if (width * height > maxPixels) {
      final shrink = math.sqrt(maxPixels / (width * height));
      width = math.max(1, (width * shrink).round());
      height = math.max(1, (height * shrink).round());
    }
    return (width: width, height: height);
  }

  static Future<Uint8List?> _encode(
    ui.ImageDescriptor descriptor,
    ({int width, int height}) size,
    List<ChatAnnotation> boxes,
  ) async {
    ui.Codec? codec;
    ui.Image? decoded;
    ui.Picture? picture;
    ui.Image? composed;
    try {
      codec = await descriptor.instantiateCodec(
        targetWidth: size.width,
        targetHeight: size.height,
      );
      decoded = (await codec.getNextFrame()).image;
      final width = decoded.width.toDouble();
      final height = decoded.height.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, width, height));
      canvas.drawImage(
        decoded,
        ui.Offset.zero,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
      _paintBoxes(canvas, boxes, width, height);
      picture = recorder.endRecording();
      composed = await picture.toImage(decoded.width, decoded.height);
      final data = await composed.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } on Object {
      return null;
    } finally {
      composed?.dispose();
      picture?.dispose();
      decoded?.dispose();
      codec?.dispose();
    }
  }

  static void _paintBoxes(
    ui.Canvas canvas,
    List<ChatAnnotation> boxes,
    double width,
    double height,
  ) {
    if (boxes.isEmpty) return;
    final shortest = math.min(width, height);
    final stroke = math.max(2.5, shortest * 0.006);
    final radius = math.max(11.0, shortest * 0.028);
    const color = Color(0xFFE53935);
    final strokePaint = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = ui.StrokeJoin.round
      ..color = color;
    final fillPaint = ui.Paint()..color = color.withValues(alpha: 0.16);
    final badgePaint = ui.Paint()..color = color;
    for (var i = 0; i < boxes.length; i++) {
      final rect = ui.Rect.fromLTRB(
        boxes[i].rect.left * width,
        boxes[i].rect.top * height,
        boxes[i].rect.right * width,
        boxes[i].rect.bottom * height,
      );
      final rrect = ui.RRect.fromRectAndRadius(
        rect,
        ui.Radius.circular(radius * 0.5),
      );
      canvas.drawRRect(rrect, fillPaint);
      canvas.drawRRect(rrect, strokePaint);
      final center = ui.Offset(
        (rect.left + radius)
            .clamp(radius, math.max(radius, width - radius))
            .toDouble(),
        (rect.top + radius)
            .clamp(radius, math.max(radius, height - radius))
            .toDouble(),
      );
      canvas.drawCircle(center, radius, badgePaint);
      _paintNumber(canvas, '${i + 1}', center, radius);
    }
  }

  static void _paintNumber(
    ui.Canvas canvas,
    String label,
    ui.Offset center,
    double radius,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: const Color(0xFFFFFFFF),
          fontSize: radius * 1.25,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(
      canvas,
      center - ui.Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }
}
