import 'dart:async';

import '../../utils/logging/logger.dart';
import '../workspace_dnd/terminal_text_sink.dart';
import 'chat_review.dart';

/// Stable, collision-free [ChatReviewTarget.paneId] for a terminal pane.
///
/// Chat panes use `pane-<hash>`; terminals are prefixed so the two families can
/// never collide inside the shared [ChatReviewDrafts] channel.
String terminalReviewPaneId({required Object owner, String? entryId}) {
  final base = 'terminal-${identityHashCode(owner)}';
  if (entryId == null || entryId.isEmpty) return base;
  return '$base-$entryId';
}

/// Makes a merged diff-review draft safe to insert into a terminal input line.
///
/// Line endings collapse to `\n` (a bracketed paste carries literal newlines,
/// never a submit `\r`), and every other control character — ESC, C0, DEL and
/// C1 — is dropped. Without this, a draft containing `ESC[201~` could close the
/// bracketed paste and let the remaining lines (or raw key sequences) be
/// interpreted by the shell.
String sanitizeTerminalReviewDraft(String text) {
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final out = StringBuffer();
  for (final rune in normalized.runes) {
    if (rune == 0x0A || rune == 0x09) {
      out.writeCharCode(rune);
      continue;
    }
    if (rune < 0x20 || (rune >= 0x7F && rune <= 0x9F)) continue;
    out.writeCharCode(rune);
  }
  return out.toString();
}

/// Registers one terminal pane as a [ChatReviewDrafts] destination.
///
/// The draft is staged into the terminal's input line through
/// [TerminalTextSink.pasteWithoutSubmit] (bracketed paste, no trailing CR), so
/// the user still reviews and submits it themselves. The pane stays a normal
/// terminal target alongside chat panes; a draft can never cross workspaces
/// because [ChatReviewDrafts.deliver] checks the registered workspace.
class TerminalReviewTargetRegistration {
  TerminalReviewTargetRegistration({
    required String workspaceId,
    required String paneId,
    required String label,
    required TerminalTextSink Function() sink,
    bool Function()? isAvailable,
    ChatReviewDrafts? drafts,
  }) : _workspaceId = workspaceId,
       _paneId = paneId,
       _label = label,
       _sink = sink,
       _isAvailable = isAvailable,
       _drafts = drafts ?? ChatReviewDrafts.instance;

  final String _paneId;
  final TerminalTextSink Function() _sink;
  final bool Function()? _isAvailable;
  final ChatReviewDrafts _drafts;

  String _workspaceId;
  String _label;
  bool _registered = false;
  ChatReviewTarget? _published;

  String get paneId => _paneId;
  String get workspaceId => _workspaceId;
  String get label => _label;

  /// Whether this handle currently holds a target in the channel.
  bool get isRegistered => _registered;

  /// Publishes the target. Idempotent: the channel keys targets by [paneId], so
  /// repeated calls update the single entry instead of adding duplicates.
  void register() {
    final target = ChatReviewTarget(
      workspaceId: _workspaceId,
      paneId: _paneId,
      label: _label,
      applyDraft: _applyDraft,
    );
    _published = target;
    _drafts.register(target);
    _registered = true;
  }

  /// Re-points the target after a workspace or label change — unregistering
  /// from the old workspace first so the pane never lingers in a workspace it
  /// left. No-op when nothing changed, and keeps the previous registration
  /// state (does not auto-register when disposed/unregistered).
  void update({String? workspaceId, String? label}) {
    final nextWorkspace = workspaceId ?? _workspaceId;
    final nextLabel = label ?? _label;
    if (nextWorkspace == _workspaceId && nextLabel == _label) return;
    final wasRegistered = _registered;
    _unpublish();
    _registered = false;
    _workspaceId = nextWorkspace;
    _label = nextLabel;
    if (wasRegistered) register();
  }

  /// Removes the target. Idempotent; a stale target reference captured before
  /// disposal rejects later deliveries with [StateError], which
  /// [ChatReviewDrafts.deliver] reports as `noTarget`.
  void dispose() {
    _registered = false;
    _unpublish();
  }

  /// Unregisters only the exact target this handle published, so a disposal
  /// can never remove a newer registration that reused the same pane id.
  void _unpublish() {
    final published = _published;
    _published = null;
    if (published == null) return;
    final owned = _drafts
        .targetsFor(published.workspaceId)
        .any((target) => identical(target, published));
    if (owned) _drafts.unregister(published.paneId);
  }

  void _applyDraft(String text) {
    if (!_registered) throw StateError('Terminal review target disposed');
    if (!(_isAvailable?.call() ?? true)) {
      throw StateError('Terminal review target unavailable');
    }
    final sink = _sink();
    final safe = sanitizeTerminalReviewDraft(text);
    if (safe.isEmpty) return;
    unawaited(
      Future<void>.sync(() => sink.pasteWithoutSubmit(safe)).catchError((
        Object error,
        StackTrace stack,
      ) {
        appLogger.w(
          '[terminal-review] paste failed pane=$_paneId',
          error: error,
          stackTrace: stack,
        );
      }),
    );
  }
}
