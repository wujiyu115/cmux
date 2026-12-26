import 'dart:convert';

import 'chat_attachment.dart';
import 'chat_image_source.dart';
import 'chat_transcript_row.dart';

/// Pane-local previews of acknowledged uploads. No binary data goes into the
/// transcript, SQLite history, or a second RPC. Only match a newly appended
/// user message in the same conversation, never a matching historical prompt.
class ChatSentImages {
  final _rows = <String, List<ChatImageSource>>{};
  int _bytes = 0;
  String? _session;
  ({int start, String prompt, List<ChatImageSource> images, DateTime expiry})?
  _pending;

  List<ChatImageSource>? operator [](String id) => _rows[id];

  void clear() {
    _pending = null;
    _rows.clear();
    _session = null;
    _bytes = 0;
  }

  void sent(
    String text,
    List<ChatAttachment> files,
    int start,
    String? session,
  ) {
    _pending = null;
    final images = [
      for (final file in files)
        if (ChatImageSource.fromAttachment(file) case final source?) source,
    ];
    if (images.isEmpty) return;
    final prompt = StringBuffer(text);
    for (final file in files.where((f) => f.mime == null)) {
      prompt.write('\n\n[${file.name}]\n${utf8.decode(file.bytes)}');
    }
    _session = session;
    _pending = (
      start: start,
      prompt: prompt.toString().trim().isEmpty
          ? images.map((f) => '[${f.name}]').join(' ')
          : prompt.toString().trim(),
      images: images,
      expiry: DateTime.now().add(const Duration(seconds: 30)),
    );
  }

  void sync(ChatTranscriptSnapshot snapshot) {
    if (snapshot.borrowed || snapshot.sessionId != _session) {
      clear();
      _session = snapshot.sessionId;
      return;
    }
    final batch = _pending;
    if (batch == null) return;
    if (batch.start > snapshot.rows.length ||
        DateTime.now().isAfter(batch.expiry)) {
      _pending = null;
      return;
    }
    for (var i = batch.start; i < snapshot.rows.length; i++) {
      final row = snapshot.rows[i];
      if (row.kind != ChatTranscriptRowKind.user) continue;
      _pending = null;
      if (row.text.trim() != batch.prompt || _rows.containsKey(row.id)) return;
      _rows[row.id] = batch.images;
      _bytes += _size(batch.images);
      while (_rows.length > 8 || _bytes > 4 * ChatAttachment.maxBytes) {
        _bytes -= _size(_rows.remove(_rows.keys.first)!);
      }
      break;
    }
  }

  int _size(List<ChatImageSource> images) =>
      images.fold(0, (n, img) => n + img.byteLength);
}
