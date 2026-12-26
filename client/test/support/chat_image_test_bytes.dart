import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// Header-only fixtures for the chat image preview tests. Only headers are
/// crafted — nothing here decodes except [realPngBytes], which renders a real
/// image through the engine.

List<int> _u16be(int v) => [(v >> 8) & 0xff, v & 0xff];

List<int> _u16le(int v) => [v & 0xff, (v >> 8) & 0xff];

List<int> _u32be(int v) => [
  (v >> 24) & 0xff,
  (v >> 16) & 0xff,
  (v >> 8) & 0xff,
  v & 0xff,
];

List<int> _u32le(int v) => [
  v & 0xff,
  (v >> 8) & 0xff,
  (v >> 16) & 0xff,
  (v >> 24) & 0xff,
];

List<int> _u24le(int v) => [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff];

Uint8List pngBytes(int width, int height) => Uint8List.fromList([
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  ..._u32be(13),
  ...ascii.encode('IHDR'),
  ..._u32be(width),
  ..._u32be(height),
  8,
  6,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
]);

Uint8List jpegBytes(int width, int height) => Uint8List.fromList([
  0xff,
  0xd8,
  0xff,
  0xe0,
  0x00,
  0x10,
  ...ascii.encode('JFIF'),
  0x00,
  0x01,
  0x01,
  0x00,
  0x00,
  0x01,
  0x00,
  0x01,
  0x00,
  0x00,
  0xff,
  0xc0,
  0x00,
  0x11,
  0x08,
  ..._u16be(height),
  ..._u16be(width),
  0x03,
  0x01,
  0x22,
  0x00,
  0x02,
  0x11,
  0x01,
  0x03,
  0x11,
  0x01,
]);

Uint8List gifBytes(int width, int height) => Uint8List.fromList([
  ...ascii.encode('GIF89a'),
  ..._u16le(width),
  ..._u16le(height),
  0x00,
  0x00,
  0x00,
]);

Uint8List webpLossyBytes(int width, int height) => Uint8List.fromList([
  ...ascii.encode('RIFF'),
  ..._u32le(0),
  ...ascii.encode('WEBP'),
  ...ascii.encode('VP8 '),
  ..._u32le(10),
  0x00,
  0x00,
  0x00,
  0x9d,
  0x01,
  0x2a,
  ..._u16le(width),
  ..._u16le(height),
]);

Uint8List webpLosslessBytes(int width, int height) => Uint8List.fromList([
  ...ascii.encode('RIFF'),
  ..._u32le(0),
  ...ascii.encode('WEBP'),
  ...ascii.encode('VP8L'),
  ..._u32le(5),
  0x2f,
  ..._u32le(((width - 1) & 0x3fff) | (((height - 1) & 0x3fff) << 14)),
]);

Uint8List webpExtendedBytes(int width, int height) => Uint8List.fromList([
  ...ascii.encode('RIFF'),
  ..._u32le(0),
  ...ascii.encode('WEBP'),
  ...ascii.encode('VP8X'),
  ..._u32le(10),
  0x00,
  0x00,
  0x00,
  0x00,
  ..._u24le(width - 1),
  ..._u24le(height - 1),
]);

/// A real, engine-decodable PNG of [width] x [height] red pixels.
Future<Uint8List> realPngBytes({int width = 4, int height = 4}) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xffff0000),
  );
  final image = await recorder.endRecording().toImage(width, height);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// A real `ui.Image` for fake decoders (no codec involved).
Future<ui.Image> testImage({int width = 4, int height = 4}) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xff00ff00),
  );
  return recorder.endRecording().toImage(width, height);
}

/// Minimal 2x2 image bytes whose header claims [width] x [height], so a fake
/// decoder never needs a matching payload.
Uint8List fakeImageBytes(int width, int height) => pngBytes(width, height);

/// Synchronous-ish idle pump for `testWidgets` without `pumpAndSettle`.
Future<void> pumpEventQueue([int turns = 4]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Ensures the bindings needed by `ui` are up (used by plain `test()` files).
void ensureChatImageTestBinding() {
  TestWidgetsFlutterBinding.ensureInitialized();
}
