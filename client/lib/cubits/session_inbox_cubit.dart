import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/session_inbox_item.dart';

/// Upper bound on remembered keys per set (`readKeys` / `dismissedKeys`).
///
/// The oldest inserted keys are evicted first so the inbox can never grow
/// without bound over a long session.
const int kSessionInboxMaxKeys = 512;

/// In-memory read/dismissed bookkeeping for the session inbox.
///
/// Nothing here is persisted: the state lives only for the lifetime of the
/// connection that created the cubit.
class SessionInboxState extends Equatable {
  SessionInboxState({
    Set<String> readKeys = const <String>{},
    Set<String> dismissedKeys = const <String>{},
  }) : readKeys = Set<String>.unmodifiable(readKeys),
       dismissedKeys = Set<String>.unmodifiable(dismissedKeys);

  /// Event keys the user marked as read.
  final Set<String> readKeys;

  /// Event keys the user cleared away (dismissed).
  final Set<String> dismissedKeys;

  /// Whether [item] belongs to an event that was already cleared.
  bool isDismissed(SessionInboxItem item) =>
      dismissedKeys.contains(item.eventKey);

  /// Whether [item] should be surfaced as unread.
  ///
  /// * needs-input events (pending / waiting) are always unread and can never
  ///   be marked or dismissed.
  /// * running events are neither unread nor dismissible.
  /// * every other event is unread until its event key is marked read.
  bool isUnread(SessionInboxItem item) {
    if (isDismissed(item)) return false;
    if (item.needsInput) return true;
    if (item.running) return false;
    return !readKeys.contains(item.eventKey);
  }

  /// Items that should currently be shown in the inbox, in input order.
  List<SessionInboxItem> visible(Iterable<SessionInboxItem> items) {
    final result = <SessionInboxItem>[];
    for (final item in items) {
      if (!isDismissed(item)) result.add(item);
    }
    return result;
  }

  /// Number of unread items, excluding dismissed ones.
  int unreadCount(Iterable<SessionInboxItem> items) {
    var count = 0;
    for (final item in items) {
      if (isUnread(item)) count++;
    }
    return count;
  }

  @override
  List<Object?> get props => [readKeys, dismissedKeys];
}

class SessionInboxCubit extends Cubit<SessionInboxState> {
  SessionInboxCubit() : super(SessionInboxState());

  /// Needs-input and running events never accept a read mark.
  static bool _isMarkable(SessionInboxItem item) =>
      !item.needsInput && !item.running;

  /// Toggles the read mark of [item]. No-op for needs-input, running or
  /// already-dismissed events.
  void toggleRead(SessionInboxItem item) {
    if (!_isMarkable(item) || state.isDismissed(item)) return;
    final key = item.eventKey;
    if (state.readKeys.contains(key)) {
      _emit(
        readKeys: _copyWithout(state.readKeys, key),
        dismissedKeys: state.dismissedKeys,
      );
    } else {
      _emit(
        readKeys: _boundedAdd(state.readKeys, key),
        dismissedKeys: state.dismissedKeys,
      );
    }
  }

  /// Marks [item] as read. No-op for needs-input, running or already-dismissed
  /// events, and when the event key is already read.
  void markRead(SessionInboxItem item) {
    if (!_isMarkable(item) || state.isDismissed(item)) return;
    final key = item.eventKey;
    if (state.readKeys.contains(key)) return;
    _emit(
      readKeys: _boundedAdd(state.readKeys, key),
      dismissedKeys: state.dismissedKeys,
    );
  }

  /// Marks every markable item in [items] as read in one emission.
  void markAllRead(Iterable<SessionInboxItem> items) {
    var next = state.readKeys;
    var changed = false;
    for (final item in items) {
      if (!_isMarkable(item) || state.isDismissed(item)) continue;
      final key = item.eventKey;
      if (next.contains(key)) continue;
      next = _boundedAdd(next, key);
      changed = true;
    }
    if (!changed) return;
    _emit(readKeys: next, dismissedKeys: state.dismissedKeys);
  }

  /// Clears read items out of the inbox by dismissing them.
  ///
  /// Only items that are already read can be cleared; needs-input and running
  /// events are never dismissible, and unread items stay visible.
  void clearRead(Iterable<SessionInboxItem> items) {
    var readKeys = state.readKeys;
    var dismissedKeys = state.dismissedKeys;
    var changed = false;
    for (final item in items) {
      if (!_isMarkable(item)) continue;
      final key = item.eventKey;
      if (dismissedKeys.contains(key)) continue;
      if (!readKeys.contains(key)) continue;
      readKeys = _copyWithout(readKeys, key);
      dismissedKeys = _boundedAdd(dismissedKeys, key);
      changed = true;
    }
    if (!changed) return;
    _emit(readKeys: readKeys, dismissedKeys: dismissedKeys);
  }

  /// Drops all read/dismissed memory.
  void reset() {
    _emit(readKeys: const <String>{}, dismissedKeys: const <String>{});
  }

  void _emit({
    required Set<String> readKeys,
    required Set<String> dismissedKeys,
  }) {
    final next = SessionInboxState(
      readKeys: readKeys,
      dismissedKeys: dismissedKeys,
    );
    if (next == state) return;
    emit(next);
  }

  static Set<String> _copyWithout(Set<String> keys, String key) =>
      <String>{...keys}..remove(key);

  static Set<String> _boundedAdd(Set<String> keys, String key) {
    final next = <String>{...keys}
      ..remove(key)
      ..add(key);
    while (next.length > kSessionInboxMaxKeys) {
      next.remove(next.first);
    }
    return next;
  }
}
