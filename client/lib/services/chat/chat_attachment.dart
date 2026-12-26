import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// A self-contained message. No path from a paired device is ever opened by
/// the host. Both sides validate the same limits before decoding content.
class ChatAttachment {
  ChatAttachment._(this.name, this.bytes, this.mime);
  static const maxFiles = 8;
  static const maxBytes = 2 * 1024 * 1024;
  static const maxTextBytes = 128 * 1024;
  final String name;
  final Uint8List bytes;
  final String? mime;
  String get data => base64Encode(bytes);
  // Skill import still selects exactly one Markdown document.
  static Future<ChatAttachment?> pick() async =>
      (await _select(const [], multiple: false))?.single;

  static Future<List<ChatAttachment>?> pickMore(List<ChatAttachment> current) =>
      _select(current, multiple: true);

  static Future<List<ChatAttachment>?> pickPhotos(
    List<ChatAttachment> current,
  ) => _select(current, multiple: true, type: FileType.image);

  static Future<List<ChatAttachment>?> _select(
    List<ChatAttachment> current, {
    required bool multiple,
    FileType type = FileType.any,
  }) async {
    final selection = await FilePicker.platform.pickFiles(
      type: type,
      allowMultiple: multiple,
      withReadStream: true,
      withData: false,
    );
    if (selection == null || selection.files.isEmpty) return null;
    return append(current, selection.files, _read);
  }

  /// Stage the entire selection before replacing a draft. Each reader gets
  /// only the remaining byte budget, even for a stream of unknown size.
  static Future<List<ChatAttachment>> append<T>(
    List<ChatAttachment> current,
    List<T> items,
    Future<ChatAttachment> Function(T item, int remaining) read,
  ) async {
    if (current.length + items.length > maxFiles) {
      throw const FormatException();
    }
    final files = [...current];
    var remaining =
        maxBytes - current.fold<int>(0, (n, f) => n + f.bytes.length);
    for (final item in items) {
      if (remaining <= 0) throw const FormatException();
      final attachment = await read(item, remaining);
      remaining -= attachment.bytes.length;
      if (remaining < 0) throw const FormatException();
      files.add(attachment);
    }
    return files;
  }

  static Future<ChatAttachment> _read(PlatformFile file, int remaining) async {
    if (file.size > remaining) throw const FormatException();
    final buffer = BytesBuilder();
    await for (final chunk
        in file.readStream ?? Stream.value(file.bytes ?? const <int>[])) {
      if (buffer.length + chunk.length > remaining) {
        throw const FormatException();
      }
      buffer.add(chunk);
    }
    return parse(file.name, buffer.takeBytes());
  }

  static ChatAttachment parse(String name, Uint8List bytes) {
    if (name.isEmpty ||
        name.length > 255 ||
        RegExp(r'[\x00-\x1f/\\]').hasMatch(name) ||
        bytes.isEmpty ||
        bytes.length > maxBytes) {
      throw const FormatException();
    }
    bool starts(List<int> prefix) {
      if (bytes.length < prefix.length) return false;
      for (var i = 0; i < prefix.length; i++) {
        if (prefix[i] != bytes[i]) return false;
      }
      return true;
    }

    String? mime;
    if (starts([137, 80, 78, 71, 13, 10, 26, 10])) {
      mime = 'image/png';
    } else if (starts([255, 216, 255])) {
      mime = 'image/jpeg';
    } else if (starts(ascii.encode('GIF8'))) {
      mime = 'image/gif';
    } else if (bytes.length > 12 &&
        starts(ascii.encode('RIFF')) &&
        ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP') {
      mime = 'image/webp';
    } else {
      if (bytes.length > maxTextBytes || bytes.contains(0)) {
        throw const FormatException();
      }
      utf8.decode(bytes);
    }
    return ChatAttachment._(name, bytes, mime);
  }

  Map<String, String> toJson() => {'name': name, 'data': data};

  String encode(String prompt) => jsonEncode({...toJson(), 'text': prompt});

  static String encodeAll(String prompt, List<ChatAttachment> files) =>
      files.length == 1
      ? files.single.encode(prompt)
      : jsonEncode({'files': files, 'text': prompt});

  /// Accept legacy single-file messages. Validate the entire batch before
  /// forwarding anything to the CLI, including on the paired host.
  static (String, List<ChatAttachment>)? decode(String value) {
    if (value.length > maxBytes * 2) return null;
    try {
      final json = jsonDecode(value);
      if (json is! Map || json['text'] is! String) return null;
      final entries = json.containsKey('files') ? json['files'] : [json];
      if (entries is! List || entries.isEmpty || entries.length > maxFiles) {
        return null;
      }
      final text = StringBuffer(json['text']);
      final images = <ChatAttachment>[];
      var remaining = maxBytes;
      for (final entry in entries) {
        if (entry case {'name': final String name, 'data': final String data}) {
          final file = parse(name, base64Decode(data));
          remaining -= file.bytes.length;
          if (remaining < 0) return null;
          if (file.mime == null) {
            text.write('\n\n[$name]\n${utf8.decode(file.bytes)}');
          } else {
            images.add(file);
          }
        } else {
          return null;
        }
      }
      final prompt = text.toString();
      return (
        prompt.trim().isEmpty
            ? images.map((f) => '[${f.name}]').join(' ')
            : prompt,
        images,
      );
    } on FormatException {
      return null;
    }
  }
}
