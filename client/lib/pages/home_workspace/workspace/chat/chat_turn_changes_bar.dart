import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../models/git_status.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import '../../../../services/chat/chat_turn_changes.dart';
import '../../../../services/chat/chat_turn_changes_controller.dart';

/// Feeds turn boundaries from a live transcript into one
/// [ChatTurnChangesController] and renders its [ChatTurnChangesBar].
///
/// This is the only piece a chat pane has to mount: the controller itself
/// lives as long as the pane does (pass the same instance across rebuilds).
class ChatTurnChangesHost extends StatefulWidget {
  const ChatTurnChangesHost({
    required this.controller,
    required this.transcript,
    this.onOpenEntry,
    this.onOpenSourceControl,
    this.foreground,
    this.background,
    this.maxRows = 8,
    this.refreshOnMount = true,
    super.key,
  });

  final ChatTurnChangesController controller;
  final ValueListenable<ChatTranscriptSnapshot> transcript;
  final ValueChanged<ChatTurnChangeEntry>? onOpenEntry;
  final VoidCallback? onOpenSourceControl;
  final Color? foreground;
  final Color? background;
  final int maxRows;

  /// Reads the current work-tree state once, after the first frame. Entering a
  /// workspace therefore never waits for git, not even on a slow SSH host.
  final bool refreshOnMount;

  @override
  State<ChatTurnChangesHost> createState() => _ChatTurnChangesHostState();
}

class _ChatTurnChangesHostState extends State<ChatTurnChangesHost> {
  @override
  void initState() {
    super.initState();
    widget.transcript.addListener(_onTranscript);
    _onTranscript();
    if (widget.refreshOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        WidgetsBinding.instance.scheduleFrameCallback((_) {
          if (!mounted) return;
          final controller = widget.controller;
          if (controller.isReady && !controller.turnActive) {
            unawaited(controller.refresh());
          }
        });
      });
    }
  }

  @override
  void didUpdateWidget(ChatTurnChangesHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transcript != widget.transcript) {
      oldWidget.transcript.removeListener(_onTranscript);
      widget.transcript.addListener(_onTranscript);
    }
    if (oldWidget.controller != widget.controller) {
      _onTranscript();
    }
  }

  @override
  void dispose() {
    widget.transcript.removeListener(_onTranscript);
    super.dispose();
  }

  void _onTranscript() {
    widget.controller.handleTranscript(widget.transcript.value);
  }

  @override
  Widget build(BuildContext context) => ChatTurnChangesBar(
    state: widget.controller.state,
    onOpenEntry: widget.onOpenEntry,
    onOpenSourceControl: widget.onOpenSourceControl,
    onRefresh: widget.controller.refresh,
    foreground: widget.foreground,
    background: widget.background,
    maxRows: widget.maxRows,
  );
}

/// Working-tree changes reported after a chat turn.
///
/// Drop it next to `ChatTranscriptPane` (a `Column` child or a bottom bar) and
/// point [state] at a `ChatTurnChangesController`. It never triggers git work
/// itself: it only renders what the controller already resolved, so a slow SSH
/// host can not stall the terminal.
class ChatTurnChangesBar extends StatefulWidget {
  const ChatTurnChangesBar({
    required this.state,
    this.onOpenEntry,
    this.onOpenSourceControl,
    this.onRefresh,
    this.foreground,
    this.background,
    this.maxRows = 8,
    super.key,
  });

  final ValueListenable<ChatTurnChangesState> state;
  final ValueChanged<ChatTurnChangeEntry>? onOpenEntry;
  final VoidCallback? onOpenSourceControl;
  final VoidCallback? onRefresh;
  final Color? foreground;
  final Color? background;

  /// Collapsed height budget: rows shown before "+N more".
  final int maxRows;

  @override
  State<ChatTurnChangesBar> createState() => _ChatTurnChangesBarState();
}

class _ChatTurnChangesBarState extends State<ChatTurnChangesBar> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final foreground = widget.foreground ?? scheme.onSurface;
    final muted = foreground.withValues(alpha: 0.68);
    return ValueListenableBuilder<ChatTurnChangesState>(
      valueListenable: widget.state,
      builder: (context, state, _) {
        final checking = state.phase == ChatTurnChangesPhase.checking;
        final failed = state.phase == ChatTurnChangesPhase.failed;
        if (state.phase == ChatTurnChangesPhase.idle) {
          return const SizedBox.shrink();
        }
        if (failed && state.entries.isEmpty) {
          return _strip(
            context,
            foreground: foreground,
            children: [
              Flexible(
                child: Text(
                  l.chatTurnChangesFailed,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
              if (widget.onRefresh != null)
                TpButton(
                  variant: TpButtonVariant.ghost,
                  size: TpControlSize.small,
                  onPressed: widget.onRefresh,
                  child: Text(l.chatTurnChangesRetry),
                ),
            ],
          );
        }
        final head = <Widget>[
          if (checking)
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: muted),
            )
          else
            Icon(Icons.difference_outlined, size: 14, color: muted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              _headline(l, state),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: state.hasChanges ? foreground : muted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (state.slow) ...[
            const SizedBox(width: 6),
            Text(
              l.chatTurnChangesSlow,
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ],
          if (state.hasChanges)
            TpButton(
              variant: TpButtonVariant.ghost,
              size: TpControlSize.small,
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(
                _expanded ? l.chatTurnChangesHide : l.chatTurnChangesShow,
              ),
            ),
          if (state.hasChanges) ...[
            const SizedBox(width: 8),
            _chip(l.chatTurnChangesStagedCount(state.stagedCount), muted),
            if (state.unstagedCount > 0)
              _chip(l.chatTurnChangesUnstagedCount(state.unstagedCount), muted),
            if (state.untrackedCount > 0)
              _chip(
                l.chatTurnChangesUntrackedCount(state.untrackedCount),
                muted,
              ),
            if (state.submoduleCount > 0)
              _chip(
                l.chatTurnChangesSubmoduleCount(state.submoduleCount),
                muted,
              ),
          ],
          const SizedBox(width: 6),
          if (state.scope == ChatTurnChangesScope.worktree && state.hasChanges)
            Tooltip(
              message: l.chatTurnChangesWorktreeHint,
              child: Icon(Icons.info_outline, size: 13, color: muted),
            ),
          if (widget.onOpenSourceControl != null && state.hasChanges)
            TpButton(
              variant: TpButtonVariant.ghost,
              size: TpControlSize.small,
              onPressed: widget.onOpenSourceControl,
              child: Text(l.chatTurnChangesOpen),
            ),
          if (widget.onRefresh != null)
            TpButton(
              variant: TpButtonVariant.ghost,
              size: TpControlSize.small,
              onPressed: widget.onRefresh,
              child: Text(l.chatTurnChangesRefresh),
            ),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _strip(context, foreground: foreground, children: head),
            if (_expanded && state.hasChanges)
              _list(context, state, foreground, muted),
          ],
        );
      },
    );
  }

  String _headline(AppLocalizations l, ChatTurnChangesState state) {
    if (!state.hasChanges) {
      if (state.phase == ChatTurnChangesPhase.checking) {
        return l.chatTurnChangesChecking;
      }
      if (state.slow) return l.chatTurnChangesSlow;
      return l.chatTurnChangesEmpty;
    }
    return state.scope == ChatTurnChangesScope.turn
        ? l.chatTurnChangesTurnCount(state.total)
        : l.chatTurnChangesWorktreeCount(state.total);
  }

  Widget _strip(
    BuildContext context, {
    required Color foreground,
    required List<Widget> children,
  }) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: widget.background ?? Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: foreground.withValues(alpha: 0.08)),
        ),
      ),
      child: SingleChildScrollView(
        primary: false,
        scrollDirection: Axis.horizontal,
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _chip(String label, Color color) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: Text(label, style: TextStyle(color: color, fontSize: 11)),
  );

  Widget _list(
    BuildContext context,
    ChatTurnChangesState state,
    Color foreground,
    Color muted,
  ) {
    final l = context.l10n;
    final rows = state.entries.take(widget.maxRows).toList();
    final hidden = state.total - rows.length;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 180),
      child: ListView(
        primary: false,
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 4),
        children: [
          for (final entry in rows)
            InkWell(
              onTap: widget.onOpenEntry == null
                  ? null
                  : () => widget.onOpenEntry!(entry),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14,
                      child: Text(
                        entry.badge,
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        entry.originalPath == null
                            ? entry.path
                            : '${entry.originalPath} → ${entry.path}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: foreground, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _areaLabel(l, entry),
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(
                l.chatTurnChangesMore(hidden),
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  String _areaLabel(AppLocalizations l, ChatTurnChangeEntry entry) {
    if (entry.submodule) return l.chatTurnChangesSubmodule;
    if (entry.staged && entry.unstaged) return l.chatTurnChangesPartial;
    if (entry.staged) return l.chatTurnChangesStaged;
    if (entry.kind == GitChangeKind.untracked) {
      return l.chatTurnChangesUntracked;
    }
    return l.chatTurnChangesUnstaged;
  }
}
