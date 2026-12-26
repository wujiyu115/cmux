import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'chat_attachment.dart';

/// An in-app image payload that already passed validation: PNG / JPEG / GIF /
/// WebP magic bytes, bounded by [ChatAttachment.maxBytes].
///
/// There is deliberately no constructor that takes a URL, a `File`, or an
/// unchecked blob, so a widget that accepts only a [ChatImageSource] can never
/// reach the network or an arbitrary path on disk. The only ways in are
/// [fromAttachment], [tryParse] and [tryFromBytes], and each one rejects
/// anything that is not a small, self-contained image.
@immutable
class ChatImageSource {
  ChatImageSource._(this.bytes, this.mime, this.name);

  /// Matches [ChatAttachment.maxBytes] so an attachment is never rejected here
  /// after the composer accepted it.
  static const int maxBytes = ChatAttachment.maxBytes;

  /// Upper bound on the encoded text form before any base64 work is done.
  static const int maxEncodedLength = (maxBytes * 4) ~/ 3 + 64;

  static const Set<String> allowedMimes = {
    'image/png',
    'image/jpeg',
    'image/gif',
    'image/webp',
  };

  /// The exact bytes that will be decoded. Never null, never empty.
  final Uint8List bytes;
  final String mime;

  /// Optional display label (file name). Never used to locate anything.
  final String? name;

  int get byteLength => bytes.length;

  /// Content identity, stable across rebuilds and reloads. Used as the decode
  /// cache key; hashed lazily on first use and then kept on the source.
  late final String key =
      '${mime.length}:$mime:${bytes.length}:${_hex64(_fnv1a64(bytes))}';

  /// Wraps an attachment that already passed [ChatAttachment] validation.
  ///
  /// Returns null for a text attachment (`mime == null`). The instance is
  /// memoized per attachment, so rebuilding a row re-uses one source (and never
  /// re-hashes the bytes).
  static ChatImageSource? fromAttachment(ChatAttachment attachment) {
    final mime = attachment.mime;
    if (mime == null || !allowedMimes.contains(mime)) return null;
    final bytes = attachment.bytes;
    if (bytes.isEmpty || bytes.length > maxBytes) return null;
    final cached = _attachmentSources[attachment];
    if (cached != null &&
        identical(cached.bytes, bytes) &&
        cached.mime == mime &&
        cached.name == attachment.name) {
      return cached;
    }
    final source = ChatImageSource._(bytes, mime, _safeName(attachment.name));
    _attachmentSources[attachment] = source;
    return source;
  }

  /// Parses an in-app payload string.
  ///
  /// Accepts raw base64 or `data:image/(png|jpeg|gif|webp);base64,<data>`.
  /// Everything else — `http(s)://…`, `file://…`, filesystem paths, non-image
  /// data URIs (SVG included), malformed base64, payloads over [maxBytes] —
  /// returns null.
  static ChatImageSource? tryParse(String? value, {String? name}) {
    if (value == null) return null;
    var text = value.trim();
    if (text.isEmpty || text.length > maxEncodedLength) return null;
    String? declaredMime;
    if (text.length >= 5 && text.substring(0, 5).toLowerCase() == 'data:') {
      final comma = text.indexOf(',');
      if (comma < 0) return null;
      final header = text.substring(5, comma).toLowerCase().split(';');
      if (header.length < 2 || header.last.trim() != 'base64') return null;
      declaredMime = header.first.trim();
      if (!allowedMimes.contains(declaredMime)) return null;
      text = text.substring(comma + 1);
    }
    // A scheme or a Windows separator can never appear in base64; rejecting
    // them early keeps "URL/path" values on the null path with a cheap check.
    if (text.contains('://') || text.contains('\\')) return null;
    text = _stripWhitespace(text);
    if (text.isEmpty) return null;
    if (text.length % 4 == 1) return null;
    if (text.length * 3 ~/ 4 > maxBytes + 3) return null;
    final padded = text.length % 4 == 0
        ? text
        : text.padRight(text.length + (4 - text.length % 4), '=');
    if (!_base64Pattern.hasMatch(padded)) return null;
    final Uint8List decoded;
    try {
      decoded = base64Decode(padded);
    } on FormatException {
      return null;
    }
    final source = tryFromBytes(decoded, name: name);
    if (source == null) return null;
    if (declaredMime != null && declaredMime != source.mime) return null;
    return source;
  }

  /// Validates raw bytes on their own: magic-byte sniff plus size caps.
  static ChatImageSource? tryFromBytes(Uint8List bytes, {String? name}) {
    if (bytes.isEmpty || bytes.length > maxBytes) return null;
    final mime = _sniffMime(bytes);
    if (mime == null) return null;
    return ChatImageSource._(bytes, mime, _safeName(name));
  }

  /// Same content, different bytes instance — used by tests and by callers
  /// that re-read a payload.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatImageSource &&
          other.mime == mime &&
          other.bytes.length == bytes.length &&
          other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() =>
      'ChatImageSource(${name ?? mime}, ${bytes.length}B, ${key.substring(0, 12)}…)';

  static final Expando<ChatImageSource> _attachmentSources =
      Expando<ChatImageSource>('chatImageSource');

  static final RegExp _base64Pattern = RegExp(r'^[A-Za-z0-9+/]+={0,2}$');

  static String _stripWhitespace(String value) {
    if (!value.contains(RegExp(r'\s'))) return value;
    return value.replaceAll(RegExp(r'\s+'), '');
  }

  static String? _safeName(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length > 255) return null;
    if (RegExp(r'[\x00-\x1f]').hasMatch(trimmed)) return null;
    return trimmed;
  }

  static String? _sniffMime(Uint8List b) {
    bool starts(List<int> prefix) {
      if (b.length < prefix.length) return false;
      for (var i = 0; i < prefix.length; i++) {
        if (b[i] != prefix[i]) return false;
      }
      return true;
    }

    if (starts(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return 'image/png';
    }
    if (starts(const [0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (b.length >= 6 &&
        b[0] == 0x47 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x38 &&
        (b[4] == 0x37 || b[4] == 0x39) &&
        b[5] == 0x61) {
      return 'image/gif';
    }
    if (b.length > 12 &&
        b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 &&
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  static int _fnv1a64(Uint8List bytes) {
    var hash = 0xcbf29ce484222325;
    for (var i = 0; i < bytes.length; i++) {
      hash ^= bytes[i];
      hash *= 0x100000001b3;
    }
    return hash;
  }

  static String _hex64(int hash) {
    final hi = (hash >> 32) & 0xffffffff;
    final lo = hash & 0xffffffff;
    return hi.toRadixString(16).padLeft(8, '0') +
        lo.toRadixString(16).padLeft(8, '0');
  }
}
