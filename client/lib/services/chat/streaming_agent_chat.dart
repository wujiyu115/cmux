import 'package:flutter/foundation.dart';

import 'chat_transcript_row.dart';
import 'rpc_chat.dart';

/// Common presentation state for agents with server-initiated tool approvals.
abstract class StreamingAgentChat extends RpcChat {
  StreamingAgentChat(
    this.family, {
    required super.target,
    required super.directory,
    required super.spawn,
  });
  final String family;
  late final _state = ValueNotifier(
    ChatTranscriptSnapshot(family: family, controls: const ChatControls()),
  );
  @override
  ValueListenable<ChatTranscriptSnapshot> get transcript => _state;
  final rows = <String, ChatTranscriptRow>{};
  final models = <String>{};
  final commands = <String>{};
  String? session, model, error;
  bool ready = false, busy = false;
  int sequence = 0;
  final _pending =
      <Object, ({Map<String, Object?> dialog, void Function(bool) answer})>{};

  void ask(Object id, String name, String detail, void Function(bool) answer) {
    if (!busy || detail.isEmpty || detail.length > 16000) {
      answer(false);
      return;
    }
    _pending.putIfAbsent(
      id,
      () => (
        dialog: <String, Object?>{
          'method': 'confirm',
          'id': '$family-$session-${++sequence}',
          'title': name,
          'message': detail,
        },
        answer: answer,
      ),
    );
  }

  void withdraw(Object? id) => _pending.remove(id);
  void finish() {
    busy = false;
    _pending.clear();
    // A tool still marked running when the turn ends, aborts or disconnects
    // never reported a result. Finished (failed or successful) rows stay put.
    rows.updateAll(
      (_, r) => r.running ? r.copyWith(running: false, interrupted: true) : r,
    );
  }

  void append(String id, ChatTranscriptRowKind kind, String text) {
    if (text.isEmpty) return;
    rows[id] = ChatTranscriptRow(
      id: id,
      kind: kind,
      text: '${rows[id]?.text ?? ''}$text',
    );
  }

  void send(String text);
  void stop();
  void select(String model);

  /// Extra control state only some families publish (Claude's subagent
  /// workflow). Null keeps the phone payload unchanged for everyone else.
  @protected
  ChatWorkflowState? get workflowState => null;

  /// Called once before a new prompt joins the transcript, while the rows still
  /// end on the previous turn. A family that keeps per-turn state that outlives
  /// the turn (Claude's subagent workflow) freezes it into those rows here; the
  /// default keeps nothing, so other families are unaffected.
  @protected
  void preserveTurnHistory() {}

  @override
  bool act(String action, String value, {String? requestId}) {
    if (!connected || !ready) return false;
    switch (action) {
      case 'send':
        if (busy || value.trim().isEmpty) return false;
        busy = true;
        error = null;
        // Freeze the previous turn while its rows are still the tail of the
        // transcript, so its history stays attached to the turn that made it.
        preserveTurnHistory();
        append('user-${++sequence}', ChatTranscriptRowKind.user, value);
        send(value);
      case 'stop':
        if (!busy) return false;
        stop();
      case 'model':
        if (busy || !models.contains(value)) return false;
        select(value);
      case 'cancel':
      case 'answer':
        final current = _pending.entries.firstOrNull;
        if (current == null || requestId != current.value.dialog['id']) {
          return false;
        }
        if (action == 'answer' && value != 'true' && value != 'false') {
          return false;
        }
        withdraw(current.key);
        current.value.answer(action == 'answer' && value == 'true');
      default:
        return false;
    }
    refresh();
    return !failed;
  }

  @override
  void publish() {
    _state.value = ChatTranscriptSnapshot(
      family: family,
      sessionId: session,
      rows: rows.values.toList(),
      busy: busy,
      controls: ChatControls(
        files: true,
        images: supportsImages,
        ready: ready,
        failed: failed,
        remote: remote,
        model: model,
        models: models.toList(),
        commands: commands.toList(),
        dialog: _pending.values.firstOrNull?.dialog,
        error: error,
        workflow: workflowState,
      ),
    );
  }

  @override
  void onDisconnect() {
    ready = false;
    finish();
  }

  @override
  void dispose() {
    super.dispose();
    _state.dispose();
  }
}
