import 'package:flutter/foundation.dart';

import 'chat_transcript_row.dart';

/// One occurrence of the find query inside a transcript row's visible text.
@immutable
class ChatFindHit {
  const ChatFindHit({
    required this.rowId,
    required this.rowIndex,
    required this.start,
    required this.end,
    required this.collapsed,
  });

  /// Row that holds the match.
  final String rowId;

  /// Index of [rowId] in the rows the hit was built from. Kept so a jump can
  /// estimate a scroll offset before the row has ever been built.
  final int rowIndex;

  /// Offsets of the match inside the field that matched (the message body, the
  /// tool header, or the tool body).
  final int start;
  final int end;

  /// True when the match sits inside a body that stays collapsed until the row
  /// is expanded, so revealing the hit has to expand the row first.
  final bool collapsed;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatFindHit &&
          other.rowId == rowId &&
          other.rowIndex == rowIndex &&
          other.start == start &&
          other.end == end &&
          other.collapsed == collapsed;

  @override
  int get hashCode => Object.hash(rowId, rowIndex, start, end, collapsed);
}

/// One match inside a single row, before the row's index is known.
@immutable
class _RawHit {
  const _RawHit(this.start, this.end, this.collapsed);

  final int start;
  final int end;
  final bool collapsed;
}

/// Cached state for one row: the row it was matched from plus its hits.
class _IndexedRow {
  _IndexedRow(this.row);

  ChatTranscriptRow row;

  /// Raw matches for [row] under the active query, or null when the row has
  /// not been matched yet.
  List<_RawHit>? raw;

  /// Visit stamp of the last [ChatTranscriptFindIndex.update] that saw this
  /// row, used to drop rows that disappeared without allocating a set of ids.
  int stamp = 0;

  int _hitIndex = -1;
  List<ChatFindHit> _hitView = const [];

  /// Drops the matches without touching the row itself.
  void clearHits() {
    raw = null;
    _hitIndex = -1;
    _hitView = const [];
  }

  void setRaw(List<_RawHit> hits) {
    raw = hits;
    _hitIndex = -1;
    _hitView = const [];
  }

  /// [ChatFindHit]s for this row at [index].
  ///
  /// Cached per position so publishing a slice does not allocate one object
  /// per hit again; only rows whose position moved are rebuilt.
  List<ChatFindHit> hitsAt(int index) {
    if (_hitIndex == index) return _hitView;
    final hits = raw;
    _hitIndex = index;
    if (hits == null || hits.isEmpty) {
      _hitView = const [];
      return _hitView;
    }
    final id = row.id;
    _hitView = [
      for (final hit in hits)
        ChatFindHit(
          rowId: id,
          rowIndex: index,
          start: hit.start,
          end: hit.end,
          collapsed: hit.collapsed,
        ),
    ];
    return _hitView;
  }
}

/// Incremental, cancellable text index over the rows a chat pane already shows.
///
/// It never reads the disk and never re-matches a row whose visible text did
/// not change, so a streaming poll only pays for the rows that poll replaced.
/// A query change or a large transcript is matched in [rowsPerSlice]-row
/// slices: each [step] call is bounded, so the caller can yield to the frame
/// loop between slices and simply stop calling [step] to cancel.
class ChatTranscriptFindIndex {
  ChatTranscriptFindIndex({this.rowsPerSlice = 200}) : assert(rowsPerSlice > 0);

  /// Rows matched per [step] call.
  final int rowsPerSlice;

  /// Matches kept per row. Tool output can repeat a word thousands of times;
  /// the rest of the document still navigates fine.
  static const int maxHitsPerRow = 200;

  final Map<String, _IndexedRow> _entries = <String, _IndexedRow>{};
  final Set<String> _dirty = <String>{};
  int _visit = 0;

  List<ChatTranscriptRow> _source = const [];
  String _query = '';
  String _needle = '';
  List<ChatFindHit> _hits = const [];

  /// Rows matched since construction. Lets tests assert that an unchanged
  /// transcript costs nothing and an append costs one row.
  int debugMatchedRows = 0;

  /// The query the cached hits belong to.
  String get query => _query;

  /// Hits in transcript order, as far as the finished slices know them.
  List<ChatFindHit> get hits => _hits;

  /// True while rows are still waiting for a [step].
  bool get isSearching => _dirty.isNotEmpty;

  /// Rows still waiting for a [step].
  int get pendingRows => _dirty.length;

  /// Points the index at [rows] without matching anything (empty query).
  ///
  /// With an active query this is [update].
  void track(List<ChatTranscriptRow> rows) {
    if (identical(rows, _source)) return;
    if (_needle.isNotEmpty) {
      // Must not assign [_source] first: [update] short-circuits on an
      // identical list, which would drop the whole streaming update.
      update(rows);
      return;
    }
    _source = rows;
    _entries.clear();
    _dirty.clear();
    _hits = const [];
  }

  /// Starts (or restarts) the search for [query].
  ///
  /// Cached hits are dropped and every row is queued again; nothing is matched
  /// here — call [step] for the first slice.
  void setQuery(String query) {
    if (query == _query) return;
    _query = query;
    _needle = query.toLowerCase();
    _dirty.clear();
    _hits = const [];
    for (final entry in _entries.values) {
      entry.clearHits();
    }
    if (_needle.isEmpty) return;
    if (_entries.isEmpty && _source.isNotEmpty) {
      // The rows were only tracked (no search has run yet): index them now.
      for (final row in _source) {
        _entries[row.id] = _IndexedRow(row);
      }
    }
    for (final row in _source) {
      _dirty.add(row.id);
    }
  }

  /// Follows [rows] while a query is active: only new or replaced rows are
  /// queued for matching. Returns true when rows are waiting.
  bool update(List<ChatTranscriptRow> rows) {
    if (identical(rows, _source)) return isSearching;
    _source = rows;
    final stamp = ++_visit;
    var visited = 0;
    var changed = false;
    for (final row in rows) {
      visited++;
      final previous = _entries[row.id];
      if (previous != null) {
        previous.stamp = stamp;
        if (_sameVisibleText(previous.row, row)) {
          previous.row = row;
          continue;
        }
      }
      _entries[row.id] = _IndexedRow(row)..stamp = stamp;
      if (_needle.isNotEmpty) _dirty.add(row.id);
      changed = true;
    }
    if (visited != _entries.length) {
      _entries.removeWhere((id, entry) {
        if (entry.stamp == stamp) return false;
        _dirty.remove(id);
        return true;
      });
      changed = true;
    }
    if (changed) _publish();
    return isSearching;
  }

  /// Matches at most [rowsPerSlice] queued rows. Returns true when more remain.
  bool step() {
    if (_needle.isEmpty || _dirty.isEmpty) return false;
    final done = <String>[];
    var matched = 0;
    var changed = false;
    for (final id in _dirty) {
      if (matched >= rowsPerSlice) break;
      done.add(id);
      final entry = _entries[id];
      if (entry == null) continue;
      entry.setRaw(_matchRow(entry.row, _needle, _query));
      debugMatchedRows++;
      matched++;
      changed = true;
    }
    _dirty.removeAll(done);
    if (changed) _publish();
    return _dirty.isNotEmpty;
  }

  void _publish() {
    if (_needle.isEmpty) {
      _hits = const [];
      return;
    }
    final hits = <ChatFindHit>[];
    final rows = _source;
    for (var i = 0; i < rows.length; i++) {
      final entry = _entries[rows[i].id];
      if (entry == null || entry.raw == null) continue;
      final rowHits = entry.hitsAt(i);
      if (rowHits.isEmpty) continue;
      hits.addAll(rowHits);
    }
    _hits = hits;
  }

  /// True when [b] would render the same text as [a].
  static bool _sameVisibleText(ChatTranscriptRow a, ChatTranscriptRow b) =>
      identical(a, b) ||
      (a.kind == b.kind &&
          a.text == b.text &&
          a.toolName == b.toolName &&
          a.detail == b.detail);

  static List<_RawHit> _matchRow(
    ChatTranscriptRow row,
    String needle,
    String query,
  ) {
    switch (row.kind) {
      // The pane draws a fixed "compacted" label for notices and never the row
      // text, so a hit there could not be shown or revealed.
      case ChatTranscriptRowKind.notice:
        return const [];
      case ChatTranscriptRowKind.thought:
        // The whole thought is behind the collapsed header.
        return _scan(row.text, needle, query, collapsed: true);
      case ChatTranscriptRowKind.tool:
        final header = [
          row.toolName,
          row.detail,
        ].where((part) => part.isNotEmpty).join('  ');
        final body = _scan(row.text, needle, query, collapsed: true);
        // The header is always visible: a hit there needs no expansion.
        final head = _scan(header, needle, query, collapsed: false);
        if (head.isEmpty) return body;
        if (body.isEmpty) return head;
        return [...head, ...body];
      case ChatTranscriptRowKind.user:
      case ChatTranscriptRowKind.assistant:
        return _scan(row.text, needle, query, collapsed: false);
    }
  }

  static List<_RawHit> _scan(
    String haystack,
    String needle,
    String query, {
    required bool collapsed,
  }) {
    if (haystack.isEmpty || needle.isEmpty) return const [];
    final lower = haystack.toLowerCase();
    // Lower-casing can change the length for a few scripts. Fall back to a
    // case-sensitive scan then, so offsets still describe [haystack] itself.
    if (lower.length != haystack.length) {
      return _scanExact(haystack, query, collapsed: collapsed);
    }
    final hits = <_RawHit>[];
    var from = 0;
    while (hits.length < maxHitsPerRow) {
      final at = lower.indexOf(needle, from);
      if (at < 0) break;
      hits.add(_RawHit(at, at + needle.length, collapsed));
      from = at + needle.length;
    }
    return hits;
  }

  static List<_RawHit> _scanExact(
    String haystack,
    String query, {
    required bool collapsed,
  }) {
    if (query.isEmpty) return const [];
    final hits = <_RawHit>[];
    var from = 0;
    while (hits.length < maxHitsPerRow) {
      final at = haystack.indexOf(query, from);
      if (at < 0) break;
      hits.add(_RawHit(at, at + query.length, collapsed));
      from = at + query.length;
    }
    return hits;
  }
}
