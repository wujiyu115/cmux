import 'dart:async';

import 'package:flutter/foundation.dart';

import 'chat_find_index.dart';
import 'chat_transcript_row.dart';

/// Drives the in-transcript find bar.
///
/// The actual matching lives in [ChatTranscriptFindIndex]; this class runs it
/// in slices that yield to the event loop between them, so searching a
/// 10 000-row transcript never stalls a frame and a new keystroke cancels the
/// slices still queued for the previous query.
///
/// It also owns the selected hit. [revealSerial] bumps whenever the pane should
/// scroll to [selected] (a new query's first result, or the user stepping
/// through the hits).
class ChatFindController extends ChangeNotifier {
  ChatFindController({int rowsPerSlice = 200})
    : _index = ChatTranscriptFindIndex(rowsPerSlice: rowsPerSlice);

  final ChatTranscriptFindIndex _index;

  String _query = '';
  List<ChatTranscriptRow> _rows = const [];
  List<ChatFindHit> _hits = const [];
  int _selected = -1;
  int _revealSerial = 0;
  int _generation = 0;
  int _scheduledFor = -1;
  bool _disposed = false;

  /// The active query, exactly as typed.
  String get query => _query;

  /// Hits found so far, in transcript order.
  List<ChatFindHit> get hits => _hits;

  /// Index into [hits], or -1 while nothing matches.
  int get selectedIndex => _selected;

  /// The hit the pane should show, if any.
  ChatFindHit? get selected {
    final hits = _hits;
    if (_selected < 0 || _selected >= hits.length) return null;
    return hits[_selected];
  }

  /// True while slices are still queued (a long transcript is only partly
  /// searched). Results found so far are already usable.
  bool get searching => _index.isSearching;

  /// Bumped whenever [selected] has to be scrolled into view.
  int get revealSerial => _revealSerial;

  /// Rows matched since the controller was created; lets tests assert that an
  /// unchanged transcript costs nothing and an appended row costs one row.
  @visibleForTesting
  int get debugMatchedRows => _index.debugMatchedRows;

  /// Sets the query. Restarts the search, cancelling slices queued for the
  /// previous query.
  void setQuery(String query) {
    if (_disposed || query == _query) return;
    _query = query;
    _generation++;
    _selected = -1;
    _hits = const [];
    _index.setQuery(query);
    _advance();
    notifyListeners();
  }

  /// Hands the controller the rows the pane shows now. Unchanged rows are not
  /// matched again.
  void updateRows(List<ChatTranscriptRow> rows) {
    if (_disposed || identical(rows, _rows)) return;
    _rows = rows;
    _index.track(rows);
    if (_query.isEmpty) return;
    final before = _hits;
    final beforeSelected = _selected;
    _advance();
    if (!identical(before, _hits) || beforeSelected != _selected) {
      notifyListeners();
    }
  }

  void selectNext() => _move(1);

  void selectPrevious() => _move(-1);

  /// Cancels pending slices and drops the results. The next [setQuery] starts
  /// from scratch.
  void clear() {
    if (_disposed) return;
    _generation++;
    _query = '';
    _hits = const [];
    _selected = -1;
    _index.setQuery('');
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }

  void _move(int delta) {
    final hits = _hits;
    if (hits.isEmpty) return;
    _selected = _selected < 0 ? 0 : (_selected + delta) % hits.length;
    _revealSerial++;
    notifyListeners();
  }

  /// Runs one bounded slice, publishes it, and queues the next one.
  void _advance() {
    if (_disposed) return;
    _index.step();
    _publish();
    if (_index.isSearching) _schedule();
  }

  void _publish() {
    _hits = _index.hits;
    if (_hits.isEmpty) {
      _selected = -1;
      return;
    }
    if (_selected < 0 || _selected >= _hits.length) {
      // First results of a query: land on the earliest match.
      _selected = 0;
      _revealSerial++;
    }
  }

  void _schedule() {
    if (_disposed || _scheduledFor == _generation) return;
    _scheduledFor = _generation;
    final generation = _generation;
    unawaited(
      Future<void>.delayed(Duration.zero, () {
        if (_scheduledFor == generation) _scheduledFor = -1;
        // A new query, [clear], or dispose cancels what is left of this one.
        if (_disposed || generation != _generation) return;
        if (!_index.isSearching) return;
        _advance();
        notifyListeners();
      }),
    );
  }
}
