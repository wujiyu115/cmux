import 'package:flutter/foundation.dart';

import '../../models/runtime_target.dart';
import '../storage/runtime_context.dart';
import 'chat_transcript_row.dart';
import 'chat_turn_changes.dart';
import 'chat_turn_changes_controller.dart';

/// The reader owns the monitor, so a hidden pane can finish its turn without
/// keeping a widget alive. Resolving a runtime is deferred until Git is needed.
class ChatTurnMonitor {
  ChatTurnMonitor(this.transcript, this.target, this.directory, this.resolve) {
    final runtime = target();
    controller = ChatTurnChangesController(
      targetId: runtime.id,
      directory: directory(),
      loader: _LazyGit(runtime, resolve),
    );
    transcript.addListener(_update);
    _update();
  }

  final ValueListenable<ChatTranscriptSnapshot> transcript;
  final RuntimeTarget Function() target;
  final String Function() directory;
  final Future<RuntimeContext> Function(RuntimeTarget) resolve;
  late final ChatTurnChangesController controller;

  String? _sessionId;
  bool _unavailable = false;

  void _update() {
    final state = transcript.value;
    final unavailable =
        state.borrowed ||
        state.controls?.failed == true ||
        state.unavailable != null;
    final sessionChanged = state.sessionId != _sessionId;
    if (state.busy == controller.turnActive &&
        unavailable == _unavailable &&
        !sessionChanged) {
      return;
    }
    _sessionId = state.sessionId;
    _unavailable = unavailable;
    final runtime = target();
    final path = directory();
    if (runtime.id != controller.targetId ||
        path != controller.directory ||
        unavailable ||
        sessionChanged) {
      controller.retarget(
        targetId: runtime.id,
        directory: path,
        loader: _LazyGit(runtime, resolve),
      );
    }
    if (!unavailable && path.isNotEmpty) {
      controller.handleTranscript(state);
    }
  }

  void dispose() {
    transcript.removeListener(_update);
    controller.dispose();
  }
}

class _LazyGit implements GitTurnChangesLoader {
  const _LazyGit(this.target, this.resolve);
  final RuntimeTarget target;
  final Future<RuntimeContext> Function(RuntimeTarget) resolve;

  Future<CommandGitTurnChangesLoader> _loader() async =>
      CommandGitTurnChangesLoader.forContext(await resolve(target));

  @override
  Future<String?> repoRoot(String directory) async =>
      (await _loader()).repoRoot(directory);
  @override
  Future<String> statusPorcelain(String root) async =>
      (await _loader()).statusPorcelain(root);
}
