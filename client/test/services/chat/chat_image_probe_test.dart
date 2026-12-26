import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_image_probe.dart';

import '../../support/chat_image_test_bytes.dart';

void main() {
  test('reads PNG dimensions', () {
    expect(chatImageProbe(pngBytes(640, 480)), const ChatImageSize(640, 480));
  });

  test('reads JPEG dimensions past the APP0 segment', () {
    expect(chatImageProbe(jpegBytes(320, 200)), const ChatImageSize(320, 200));
  });

  test('reads GIF dimensions', () {
    expect(chatImageProbe(gifBytes(16, 9)), const ChatImageSize(16, 9));
  });

  test('reads WebP lossy, lossless and extended dimensions', () {
    expect(
      chatImageProbe(webpLossyBytes(1000, 500)),
      const ChatImageSize(1000, 500),
    );
    expect(
      chatImageProbe(webpLosslessBytes(77, 33)),
      const ChatImageSize(77, 33),
    );
    expect(
      chatImageProbe(webpExtendedBytes(4000, 3000)),
      const ChatImageSize(4000, 3000),
    );
  });

  test('rejects truncated and unknown headers', () {
    expect(chatImageProbe(Uint8List(0)), isNull);
    expect(chatImageProbe(Uint8List.fromList([1, 2, 3])), isNull);
    expect(chatImageProbe(pngBytes(4, 4).sublist(0, 20)), isNull);
    expect(chatImageProbe(jpegBytes(4, 4).sublist(0, 24)), isNull);
    expect(chatImageProbe(Uint8List.fromList('GIF89a'.codeUnits)), isNull);
    // Zero dimension is not an image.
    expect(chatImageProbe(gifBytes(0, 10)), isNull);
    // Unknown WebP chunk tag.
    final webp = webpLossyBytes(2, 2);
    final patched = Uint8List.fromList(webp)..[12] = 0x58;
    expect(chatImageProbe(patched), isNull);
  });

  test('size helpers report the longest side and pixel count', () {
    const size = ChatImageSize(400, 300);
    expect(size.longestSide, 400);
    expect(size.pixels, 120000);
  });
}
