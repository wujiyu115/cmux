import 'dart:collection';

import '../chat/chat_transcript_row.dart';

/// Version 1 replaces a bounded suffix. A different session, reordered row IDs
/// or a long rewrite always gets a fresh snapshot. No pending update queue.
abstract final class PairingChatDelta {
  static const maxTail = 64;

  static Map<String, Object?>? encode(
    ChatTranscriptSnapshot previous,
    ChatTranscriptSnapshot next,
    int baseRevision,
  ) {
    if (previous.sessionId != next.sessionId ||
        previous.family != next.family ||
        previous.borrowed != next.borrowed ||
        previous.unavailable != next.unavailable) {
      return null;
    }
    final before = previous.rows;
    final after = next.rows;
    final overlap = before.length < after.length ? before.length : after.length;
    if (overlap == 0 || (before.length - after.length).abs() > maxTail) {
      return null;
    }
    var keep = 0;
    while (keep < overlap && before[keep] == after[keep]) {
      keep++;
    }
    if (before.length - keep > maxTail || after.length - keep > maxTail) {
      return null;
    }
    for (var i = keep; i < overlap; i++) {
      if (before[i].id != after[i].id || before[i].kind != after[i].kind) {
        return null;
      }
    }
    // A growing final assistant message can dwarf the rest of a delta. Send
    // only appended text and keep metadata in the normal row format.
    final tail = <Map<String, Object?>>[];
    for (var i = keep; i < after.length; i++) {
      final row = after[i];
      final json = row.toJson();
      if (i < overlap) {
        final oldText = before[i].text;
        if (oldText.length >= 32 && row.text.startsWith(oldText)) {
          json.remove('text');
          json['appendText'] = row.text.substring(oldText.length);
        }
      }
      tail.add(json);
    }
    return {
      'baseRevision': baseRevision,
      'baseLength': before.length,
      'keep': keep,
      'rows': tail,
      ...next.toJson(includeRows: false),
    };
  }

  static List<ChatTranscriptRow> apply(
    ChatTranscriptSnapshot previous,
    int revision,
    Map<String, Object?> delta,
  ) {
    final old = previous.rows;
    final keep = delta['keep'];
    final tail = delta['rows'];
    if (delta['baseRevision'] != revision ||
        delta['baseLength'] != old.length ||
        delta['family'] != previous.family ||
        delta['sessionId'] != previous.sessionId ||
        (delta['borrowed'] == true) != previous.borrowed ||
        delta['unavailable'] != previous.unavailable?.name ||
        keep is! int ||
        keep < 0 ||
        keep > old.length ||
        old.length - keep > maxTail ||
        tail is! List ||
        tail.length > maxTail) {
      throw const FormatException('Chat delta has no matching base');
    }
    if (keep == old.length && tail.isEmpty) return old;
    final changed = <ChatTranscriptRow>[];
    for (final item in tail) {
      if (item is! Map || item['id'] is! String || item['kind'] is! String) {
        throw const FormatException('Invalid chat delta row');
      }
      final index = keep + changed.length;
      final base = index < old.length ? old[index] : null;
      if (base != null &&
          (base.id != item['id'] || base.kind.name != item['kind'])) {
        throw const FormatException('Reordered chat delta');
      }
      final json = item.cast<String, Object?>();
      final suffix = json['appendText'];
      if (suffix is String && base != null && !json.containsKey('text')) {
        changed.add(
          ChatTranscriptRow.fromJson({...json, 'text': base.text + suffix}),
        );
      } else if (suffix == null && json['text'] is String) {
        changed.add(ChatTranscriptRow.fromJson(json));
      } else {
        throw const FormatException('Invalid chat delta text');
      }
    }
    return _Rows.replace(old, keep, changed);
  }
}

/// Share the immutable prefix without building a chain of list views that
/// would retain every prior streaming response. Only the final page is copied.
class _Rows extends ListBase<ChatTranscriptRow> {
  _Rows(this._pages, this.length);
  static const _size = 128;
  final List<List<ChatTranscriptRow>> _pages;
  @override
  final int length;

  static _Rows replace(
    List<ChatTranscriptRow> old,
    int keep,
    List<ChatTranscriptRow> tail,
  ) {
    final full = keep ~/ _size;
    final pages = old is _Rows
        ? old._pages.sublist(0, full)
        : [
            for (var i = 0; i < full; i++)
              old.sublist(i * _size, (i + 1) * _size),
          ];
    final end = [...old.getRange(full * _size, keep), ...tail];
    if (end.length > _size) {
      pages.add(end.sublist(0, _size));
      pages.add(end.sublist(_size));
    } else if (end.isNotEmpty) {
      pages.add(end);
    }
    return _Rows(pages, keep + tail.length);
  }

  @override
  ChatTranscriptRow operator [](int index) {
    RangeError.checkValidIndex(index, this);
    return _pages[index ~/ _size][index % _size];
  }

  @override
  set length(int value) => throw UnsupportedError('Immutable chat snapshot');
  @override
  void operator []=(int index, ChatTranscriptRow value) =>
      throw UnsupportedError('Immutable chat snapshot');
}
