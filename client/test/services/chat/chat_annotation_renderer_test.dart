import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_annotation.dart';
import 'package:teampilot/services/chat/chat_annotation_renderer.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/chat_image_source.dart';

Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF203040),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<ui.Size> _sizeOf(Uint8List png) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(png);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  final size = ui.Size(
    descriptor.width.toDouble(),
    descriptor.height.toDouble(),
  );
  descriptor.dispose();
  buffer.dispose();
  return size;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('renders boxes onto a new PNG and never mutates the source', () async {
    final sourceBytes = await _png(80, 60);
    final snapshot = Uint8List.fromList(sourceBytes);
    final source = ChatImageSource.tryFromBytes(sourceBytes, name: 'shot.png')!;
    final annotations = const ChatAnnotations.empty()
        .add(const Rect.fromLTRB(0.1, 0.1, 0.5, 0.5), note: 'wrong button')
        .add(const Rect.fromLTRB(0.5, 0.5, 0.9, 0.9));

    final attachment = await ChatAnnotationRenderer.render(
      source: source,
      annotations: annotations,
    );

    expect(attachment, isNotNull);
    expect(attachment!.mime, 'image/png');
    expect(attachment.name, 'annotated.png');
    expect(attachment.bytes, isNot(sourceBytes));
    expect(source.bytes, snapshot);
    expect(attachment.bytes.length, lessThanOrEqualTo(ChatAttachment.maxBytes));
    expect(await _sizeOf(attachment.bytes), const ui.Size(80, 60));

    // The rendered file is a valid attachment on its own.
    final decoded = ChatAttachment.parse('annotated.png', attachment.bytes);
    expect(decoded.mime, 'image/png');
    expect(annotations.notesText, '1. wrong button');
  });

  test('bounds the output side for very large screenshots', () async {
    final bytes = await _png(2400, 300);
    final source = ChatImageSource.tryFromBytes(bytes, name: 'wide.png')!;

    final attachment = await ChatAnnotationRenderer.render(
      source: source,
      annotations: const ChatAnnotations.empty().add(
        const Rect.fromLTRB(0.2, 0.2, 0.4, 0.8),
      ),
    );

    expect(attachment, isNotNull);
    final size = await _sizeOf(attachment!.bytes);
    expect(
      size.width,
      lessThanOrEqualTo(ChatAnnotationRenderer.maxSide.toDouble()),
    );
    expect(
      size.height,
      lessThanOrEqualTo(ChatAnnotationRenderer.maxSide.toDouble()),
    );
    expect(size.width, greaterThan(size.height));
  });

  test('an image with no boxes still produces a valid copy', () async {
    final bytes = await _png(32, 32);
    final source = ChatImageSource.tryFromBytes(bytes, name: 'plain.png')!;

    final attachment = await ChatAnnotationRenderer.render(
      source: source,
      annotations: const ChatAnnotations.empty(),
    );

    expect(attachment, isNotNull);
    expect(attachment!.mime, 'image/png');
    expect(identical(attachment.bytes, bytes), isFalse);
    expect(identical(attachment.bytes.buffer, bytes.buffer), isFalse);
    expect(await _sizeOf(attachment.bytes), const ui.Size(32, 32));
  });
}
