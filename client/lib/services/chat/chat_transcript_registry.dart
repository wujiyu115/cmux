import 'dart:async';

import 'package:flutter/foundation.dart';

import 'agent_activity.dart';
import 'agent_activity_inbox.dart';
import 'agent_task_board.dart';
import 'chat_transcript_session.dart';

/// The live transcript behind each chat pane.
///
/// The *mode* is not here: it is a launch option carried by the pane itself
/// (`WorkspaceTerminalEntry.mode`), because a chat pane starts an agent and a
/// terminal pane does not. This registry only holds the readers, keyed by pane,
/// for panes that have one — created on first paint and dropped when the pane
/// goes away.
///
/// The paired phone reads the same readers, so the mirror never needs a second
/// source of truth about what a pane is.
class ChatTranscriptRegistry {
  ChatTranscriptRegistry();

  late final tasks = AgentTaskBoard((id) => _byPane[id]?.rpc);

  /// Cross-pane run state and recent outcomes, driven by the same transcript
  /// edges as [pendingPanes] — nothing polls a pane separately.
  final activity = AgentActivityInbox();
  final _byPane = <String, ChatTranscriptSession>{};
  final _changes = StreamController<void>.broadcast();
  final _pending = ValueNotifier<Set<String>>(const {});
  final _watchers = <String, VoidCallback>{};

  /// One actionable dialog per native pane. Replacing the dialog does not
  /// change the badge, and only chat.read ever carries request details.
  ValueListenable<Set<String>> get pendingPanes => _pending;

  void _markPending(String id, bool waiting) {
    if (_pending.value.contains(id) == waiting) return;
    final ids = {..._pending.value};
    if (waiting) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
    _pending.value = Set.unmodifiable(ids);
  }

  void _unwatch(String id, ChatTranscriptSession session) {
    final listener = _watchers.remove(id);
    if (listener != null) session.transcript.removeListener(listener);
  }

  /// Fires when a pane enters or leaves chat mode, so hosts can re-publish the
  /// session list to paired clients.
  Stream<void> get changes => _changes.stream;

  /// Live transcript registered for [paneId], or null when the pane shows the
  /// terminal.
  ChatTranscriptSession? operator [](String paneId) => _byPane[paneId];

  /// Panes currently in chat mode.
  Iterable<String> get chatPaneIds => _byPane.keys;

  /// Adds [session] for [paneId], replacing (and disposing) a previous one.
  /// The caller owns [session]'s lifecycle up to this point.
  void register(String paneId, ChatTranscriptSession session) {
    final previous = _byPane[paneId];
    if (identical(previous, session)) return;
    _byPane[paneId] = session;
    if (previous != null) {
      _unwatch(paneId, previous);
      tasks.workerGone(paneId);
      tasks.remove(paneId);
      previous.dispose();
    }
    void update() {
      final snapshot = session.transcript.value;
      final controls = snapshot.controls;
      final waiting =
          controls != null &&
          controls.ready &&
          !controls.failed &&
          controls.dialog?['id'] is String;
      _markPending(paneId, waiting);
      activity.publish(
        paneId,
        waiting
            ? null
            : snapshot.busy
            ? AgentActivityKind.running
            : AgentActivityKind.fromOutcome(controls?.turnOutcome),
      );
    }

    _watchers[paneId] = update;
    session.transcript.addListener(update);
    update();
    _notify();
  }

  /// Drops [paneId] from chat mode. The session is disposed unless
  /// [dispose] is false (a caller that keeps it for another pane).
  void unregister(String paneId, {bool dispose = true, bool shutdown = false}) {
    final session = _byPane.remove(paneId);
    if (session == null) return;
    _unwatch(paneId, session);
    _markPending(paneId, false);
    activity.remove(paneId);
    tasks.workerGone(paneId);
    tasks.remove(paneId, preserve: shutdown);
    if (dispose) session.dispose();
    _notify();
  }

  void dispose() {
    tasks.dispose();
    for (final session in _byPane.values) {
      session.dispose();
    }
    _byPane.clear();
    _watchers.clear();
    activity.dispose();
    _pending.dispose();
    unawaited(_changes.close());
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }
}
