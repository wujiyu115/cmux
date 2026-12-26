import 'package:flutter/foundation.dart';

/// Header-only dimensions of an encoded image.
///
/// Reading them without decoding lets the preview pipeline compute an exact,
/// aspect-preserving decode target and reject implausible headers before the
/// engine allocates anything.
@immutable
class ChatImageSize {
  const ChatImageSize(this.width, this.height);

  final int width;
  final int height;

  int get pixels => width * height;
  int get longestSide => width >= height ? width : height;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatImageSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'ChatImageSize($width x $height)';
}

/// Reads the dimensions out of a PNG / JPEG / GIF / WebP header.
///
/// Returns null for an unrecognised, truncated or self-contradictory header —
/// callers treat that as "not decodable" rather than guessing.
ChatImageSize? chatImageProbe(Uint8List bytes) {
  if (bytes.length < 12) return null;
  if (_isPng(bytes)) return _pngSize(bytes);
  if (_isJpeg(bytes)) return _jpegSize(bytes);
  if (_isGif(bytes)) return _gifSize(bytes);
  if (_isWebp(bytes)) return _webpSize(bytes);
  return null;
}

bool _isPng(Uint8List b) =>
    b.length >= 24 &&
    b[0] == 0x89 &&
    b[1] == 0x50 &&
    b[2] == 0x4e &&
    b[3] == 0x47 &&
    b[4] == 0x0d &&
    b[5] == 0x0a &&
    b[6] == 0x1a &&
    b[7] == 0x0a;

bool _isJpeg(Uint8List b) => b.length > 3 && b[0] == 0xff && b[1] == 0xd8;

bool _isGif(Uint8List b) {
  if (b.length < 10) return false;
  return b[0] == 0x47 && // G
      b[1] == 0x49 && // I
      b[2] == 0x46 && // F
      b[3] == 0x38 && // 8
      (b[4] == 0x37 || b[4] == 0x39) &&
      b[5] == 0x61; // a
}

bool _isWebp(Uint8List b) =>
    b.length >= 16 &&
    b[0] == 0x52 && // R
    b[1] == 0x49 && // I
    b[2] == 0x46 && // F
    b[3] == 0x46 && // F
    b[8] == 0x57 && // W
    b[9] == 0x45 && // E
    b[10] == 0x42 && // B
    b[11] == 0x50; // P

ChatImageSize? _pngSize(Uint8List b) {
  // IHDR must be the first chunk: length, 'IHDR', width, height.
  if (b[12] != 0x49 || b[13] != 0x48 || b[14] != 0x44 || b[15] != 0x52) {
    return null;
  }
  return _valid(_readUint32(b, 16), _readUint32(b, 20));
}

ChatImageSize? _gifSize(Uint8List b) =>
    _valid(_readUint16Le(b, 6), _readUint16Le(b, 8));

ChatImageSize? _webpSize(Uint8List b) {
  final tag = String.fromCharCodes([b[12], b[13], b[14], b[15]]);
  switch (tag) {
    case 'VP8 ':
      // Chunk payload: 3-byte frame tag, 3-byte start code, then 16-bit
      // width/height (14 bits used each).
      if (b.length < 30) return null;
      if (b[23] != 0x9d || b[24] != 0x01 || b[25] != 0x2a) return null;
      final w = _readUint16Le(b, 26) & 0x3fff;
      final h = _readUint16Le(b, 28) & 0x3fff;
      return _valid(w, h);
    case 'VP8L':
      if (b.length < 25 || b[20] != 0x2f) return null;
      final bits = _readUint32Le(b, 21);
      final w = (bits & 0x3fff) + 1;
      final h = ((bits >> 14) & 0x3fff) + 1;
      return _valid(w, h);
    case 'VP8X':
      if (b.length < 30) return null;
      final w = _readUint24Le(b, 24) + 1;
      final h = _readUint24Le(b, 27) + 1;
      return _valid(w, h);
    default:
      return null;
  }
}

ChatImageSize? _jpegSize(Uint8List b) {
  var offset = 2;
  // Each marker walk consumes at least two bytes; the cap keeps a malformed
  // file from spinning through the whole buffer.
  for (var guard = 0; guard < 1024 && offset + 3 < b.length; guard++) {
    if (b[offset] != 0xff) {
      offset++;
      continue;
    }
    var marker = b[offset + 1];
    if (marker == 0xff) {
      offset++;
      continue;
    }
    offset += 2;
    // Standalone markers without a payload.
    if (marker == 0xd8 ||
        marker == 0x01 ||
        (marker >= 0xd0 && marker <= 0xd7)) {
      continue;
    }
    if (marker == 0xd9 || marker == 0xda) return null; // EOI / start of scan
    if (offset + 2 > b.length) return null;
    final length = _readUint16Be(b, offset);
    if (length < 2) return null;
    final isFrame =
        (marker >= 0xc0 && marker <= 0xc3) ||
        (marker >= 0xc5 && marker <= 0xc7) ||
        (marker >= 0xc9 && marker <= 0xcb) ||
        (marker >= 0xcd && marker <= 0xcf);
    if (isFrame) {
      if (offset + 7 > b.length) return null;
      // length(2) precision(1) height(2) width(2)
      final h = _readUint16Be(b, offset + 3);
      final w = _readUint16Be(b, offset + 5);
      return _valid(w, h);
    }
    offset += length;
  }
  return null;
}

int _readUint16Be(Uint8List b, int o) => (b[o] << 8) | b[o + 1];

int _readUint16Le(Uint8List b, int o) => b[o] | (b[o + 1] << 8);

int _readUint24Le(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16);

int _readUint32(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

int _readUint32Le(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

ChatImageSize? _valid(int width, int height) =>
    width <= 0 || height <= 0 ? null : ChatImageSize(width, height);
