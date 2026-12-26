import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/chat_image_source.dart';

import '../../support/chat_image_test_bytes.dart';

void main() {
  group('ChatImageSource.tryFromBytes', () {
    test('accepts the four supported signatures', () {
      expect(ChatImageSource.tryFromBytes(pngBytes(2, 3))?.mime, 'image/png');
      expect(ChatImageSource.tryFromBytes(jpegBytes(2, 3))?.mime, 'image/jpeg');
      expect(ChatImageSource.tryFromBytes(gifBytes(2, 3))?.mime, 'image/gif');
      expect(
        ChatImageSource.tryFromBytes(webpLossyBytes(2, 3))?.mime,
        'image/webp',
      );
    });

    test('rejects text, empty and oversized payloads', () {
      expect(ChatImageSource.tryFromBytes(Uint8List(0)), isNull);
      expect(
        ChatImageSource.tryFromBytes(Uint8List.fromList(utf8.encode('hello'))),
        isNull,
      );
      expect(
        ChatImageSource.tryFromBytes(
          Uint8List.fromList([0x3c, 0x73, 0x76, 0x67, 0x3e]),
        ),
        isNull,
      );
      final tooBig = Uint8List(
        ChatImageSource.maxBytes + 1,
      )..setRange(0, 8, const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
      expect(ChatImageSource.tryFromBytes(tooBig), isNull);
    });

    test('keeps a display name but drops unsafe ones', () {
      final bytes = pngBytes(1, 1);
      expect(
        ChatImageSource.tryFromBytes(bytes, name: 'shot.png')?.name,
        'shot.png',
      );
      expect(ChatImageSource.tryFromBytes(bytes, name: '  ')?.name, isNull);
      expect(ChatImageSource.tryFromBytes(bytes, name: 'a\nb')?.name, isNull);
    });
  });

  group('ChatImageSource.tryParse', () {
    test('accepts raw base64 and a matching data URI', () {
      final bytes = pngBytes(2, 2);
      final b64 = base64Encode(bytes);
      expect(ChatImageSource.tryParse(b64)?.bytes, bytes);
      expect(
        ChatImageSource.tryParse('data:image/png;base64,$b64')?.mime,
        'image/png',
      );
      expect(ChatImageSource.tryParse('  $b64\n')?.bytes, bytes);
    });

    test('accepts unpadded base64', () {
      final bytes = pngBytes(2, 2);
      final b64 = base64Encode(bytes).replaceAll('=', '');
      expect(ChatImageSource.tryParse(b64)?.bytes, bytes);
    });

    test('never accepts a URL, a path or a non-image data URI', () {
      for (final value in <String?>[
        null,
        '',
        '   ',
        'https://example.com/a.png',
        'http://127.0.0.1/a.png',
        'file:///etc/passwd',
        '/etc/passwd',
        'C:\\Users\\me\\shot.png',
        '~/Pictures/shot.png',
        'shot.png',
        'data:text/plain;base64,aGVsbG8=',
        'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=',
        'data:image/png,notbase64',
        'data:image/png;base64',
        'not base64 at all!',
      ]) {
        expect(ChatImageSource.tryParse(value), isNull, reason: '$value');
      }
    });

    test('rejects mismatched declared mime', () {
      final b64 = base64Encode(jpegBytes(2, 2));
      expect(ChatImageSource.tryParse('data:image/png;base64,$b64'), isNull);
    });

    test('rejects base64 that decodes to non-image bytes', () {
      final b64 = base64Encode(utf8.encode('plain text payload'));
      expect(ChatImageSource.tryParse(b64), isNull);
    });

    test('rejects a payload above the byte cap without decoding it', () {
      final huge = 'A' * (ChatImageSource.maxEncodedLength + 4);
      expect(ChatImageSource.tryParse(huge), isNull);
    });
  });

  group('ChatImageSource identity', () {
    test('same bytes share a key, different bytes do not', () {
      final a = ChatImageSource.tryFromBytes(pngBytes(2, 2))!;
      final b = ChatImageSource.tryFromBytes(pngBytes(2, 2))!;
      final c = ChatImageSource.tryFromBytes(pngBytes(3, 2))!;
      expect(a.key, b.key);
      expect(a.key, isNot(c.key));
      expect(a, b);
      expect(a.key, startsWith('9:image/png:'));
    });

    test('a key is computed once per source', () {
      final source = ChatImageSource.tryFromBytes(pngBytes(2, 2))!;
      expect(identical(source.key, source.key), isTrue);
    });
  });

  group('ChatImageSource.fromAttachment', () {
    test('wraps an image attachment and memoizes the instance', () {
      final attachment = ChatAttachment.parse('shot.png', pngBytes(2, 2));
      expect(attachment.mime, 'image/png');
      final first = ChatImageSource.fromAttachment(attachment);
      final second = ChatImageSource.fromAttachment(attachment);
      expect(first, isNotNull);
      expect(identical(first, second), isTrue);
      expect(first!.name, 'shot.png');
      expect(first.bytes, same(attachment.bytes));
    });

    test('returns null for a text attachment', () {
      final attachment = ChatAttachment.parse(
        'note.txt',
        Uint8List.fromList(utf8.encode('hello')),
      );
      expect(attachment.mime, isNull);
      expect(ChatImageSource.fromAttachment(attachment), isNull);
    });
  });
}
