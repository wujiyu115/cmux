import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_attachment.dart';
import '../../../../services/chat/chat_attachment_import.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import '../../../../services/chat/pending_chat_prompt.dart';
import '../../../../widgets/workspace_dnd/external_file_drop_region.dart';
import '../../../../widgets/workspace_dnd/workspace_file_drop_region.dart';
import 'chat_agent_controls.dart';
import 'chat_attachment_input.dart';
import 'chat_markdown.dart';
import 'chat_transcript_type.dart';

/// Shared transcript and composer for terminal-backed and native conversations.
class ChatTranscriptPane extends StatefulWidget {
  const ChatTranscriptPane({
    required this.transcript,
    this.onSend,
    required this.canSend,
    this.onAction,
    this.agentStarting = false,
    this.background,
    this.foreground,
    this.composerFocusNode,
    this.attachmentImport = const ChatAttachmentImport(),
    super.key,
  }) : assert(onAction != null || onSend != null);

  /// Live rows plus the reason a pane has none.
  final ValueListenable<ChatTranscriptSnapshot> transcript;

  /// Plain PTY fallback for older hosts without chat.action support.
  final ValueChanged<String>? onSend;
  final FutureOr<bool> Function(String action, String value, String? requestId)?
  onAction;

  /// False while the PTY cannot take input (connecting, exited).
  final bool canSend;

  /// True while this pane's agent has been started but has not written a
  /// session yet (the first few seconds, or before its first message). The
  /// prompt still has somewhere to land, so the composer stays usable.
  final bool agentStarting;

  final Color? background;
  final Color? foreground;
  final FocusNode? composerFocusNode;
  final ChatAttachmentImport attachmentImport;

  @override
  State<ChatTranscriptPane> createState() => _ChatTranscriptPaneState();
}

class _ChatTranscriptPaneState extends State<ChatTranscriptPane> {
  final _scroll = ScrollController();
  final _composer = TextEditingController();
  final _fallbackFocus = FocusNode();
  FocusNode get _focus => widget.composerFocusNode ?? _fallbackFocus;
  List<ChatAttachment> _files = const [];
  bool _badFile = false;
  bool _picking = false;
  bool _sendingFiles = false;
  int _paneGeneration = 0;

  bool _canAttach(ChatTranscriptSnapshot snapshot) =>
      _canType(snapshot) &&
      snapshot.controls?.files == true &&
      !_picking &&
      !_sendingFiles;

  void _paste(VoidCallback pasteText) {
    unawaited(
      _importFiles(widget.attachmentImport.paste, pasteText: pasteText),
    );
  }

  Future<int> _importFiles(
    Future<List<ChatAttachment>?> Function(List<ChatAttachment>) load, {
    VoidCallback? pasteText,
  }) async {
    if (!mounted || !_canAttach(widget.transcript.value)) return 0;
    final pane = _paneGeneration;
    setState(() => _picking = true);
    try {
      final files = await load(_files);
      if (!mounted || pane != _paneGeneration) return 0;
      final snapshot = widget.transcript.value;
      if (!_canType(snapshot) || snapshot.controls?.files != true) return 0;
      if (files == null) {
        pasteText?.call();
        return 0;
      }
      if (snapshot.controls?.images != true &&
          files.any((file) => file.mime != null)) {
        throw const FormatException();
      }
      final added = files.length - _files.length;
      _badFile = false;
      _files = files;
      return added;
    } on Object {
      if (mounted && pane == _paneGeneration) _badFile = true;
      return 0;
    } finally {
      if (mounted && pane == _paneGeneration) setState(() => _picking = false);
    }
  }

  final _expanded = <String>{};

  /// A prompt that never showed up in the store — the pane's agent may not be
  /// running, or it may be a different session than the one being read.
  bool _undelivered = false;
  bool _actionFailed = false;
  int _actionGeneration = 0;
  Timer? _deliveryCheck;
  PendingChatPrompt? _pending;
  bool _restored = false;

  @override
  void initState() {
    super.initState();
    widget.transcript.addListener(_onTranscriptChanged);
    _followBottom();
  }

  @override
  void didUpdateWidget(ChatTranscriptPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transcript != widget.transcript) {
      oldWidget.transcript.removeListener(_onTranscriptChanged);
      _deliveryCheck?.cancel();
      _pending = null;
      _restored = false;
      _actionGeneration++;
      _actionFailed = false;
      _undelivered = false;
      _composer.clear();
      _paneGeneration++;
      _files = const [];
      _sendingFiles = _picking = _badFile = false;
      _expanded.clear();
      widget.transcript.addListener(_onTranscriptChanged);
      _followBottom();
    }
  }

  @override
  void dispose() {
    _deliveryCheck?.cancel();
    widget.transcript.removeListener(_onTranscriptChanged);
    _scroll.dispose();
    _fallbackFocus.dispose();
    _composer.dispose();
    super.dispose();
  }

  /// Follows new rows only when the reader is already at the bottom, so a
  /// scroll-back is never yanked away by the next poll.
  void _onTranscriptChanged() {
    if (_pending?.landed(widget.transcript.value) ?? false) {
      _deliveryCheck?.cancel();
      _pending = null;
      if (_undelivered) {
        if (_restored) _composer.clear();
        setState(() => _undelivered = false);
      }
    }
    // Check the *previous* extent. A long reply changes it during layout.
    if (!_scroll.hasClients || _scroll.position.extentAfter < 120) {
      _followBottom();
    }
  }

  void _followBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (position.isScrollingNotifier.value || position.extentAfter == 0) {
        return;
      }
      _scroll.jumpTo(position.maxScrollExtent);
    });
  }

  Future<void> _act(String action, String value, String? requestId) async {
    final callback = widget.onAction;
    if (callback == null) return;
    final generation = ++_actionGeneration;
    if (_actionFailed) setState(() => _actionFailed = false);
    bool ok;
    try {
      ok = await callback(action, value, requestId);
    } on Object {
      ok = false;
    }
    if (!mounted || ok || generation != _actionGeneration) return;
    setState(() {
      _actionFailed = true;
      if (action == 'send') {
        _deliveryCheck?.cancel();
        _pending = null;
        if (_composer.text.isEmpty) _composer.text = value;
      }
    });
  }

  // Keep the whole draft until the host acknowledges this batch.
  Future<void> _sendFiles(String text) async {
    final pane = _paneGeneration;
    setState(() {
      _sendingFiles = true;
      _badFile = _actionFailed = false;
    });
    var accepted = false;
    try {
      accepted = await widget.onAction!(
        'attach',
        ChatAttachment.encodeAll(text, _files),
        null,
      );
    } on Exception {
      accepted = false;
    }
    if (!mounted || pane != _paneGeneration) return;
    setState(() {
      _sendingFiles = false;
      _actionFailed = !accepted;
      if (accepted) {
        _files = const [];
        _composer.clear();
      }
    });
  }

  bool get _emptyDraft =>
      _composer.text.isEmpty && _files.isEmpty && !_picking && !_sendingFiles;

  void _reuse(String text, {bool send = false}) {
    final snapshot = widget.transcript.value;
    if (!_emptyDraft || !_canType(snapshot) || (send && snapshot.busy)) return;
    _restored = false;
    _composer.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focus.requestFocus();
    if (send) _send();
  }

  void _send() {
    final text = _composer.text.trim();
    final snapshot = widget.transcript.value;
    if (_picking ||
        _sendingFiles ||
        (text.isEmpty && _files.isEmpty) ||
        (_files.isNotEmpty && snapshot.controls?.files != true) ||
        !_canType(snapshot) ||
        (snapshot.controls != null && snapshot.busy)) {
      return;
    }
    _deliveryCheck?.cancel();
    _pending = null;
    if (_files.isNotEmpty) {
      unawaited(_sendFiles(text));
      return;
    }
    _badFile = false;
    _composer.clear();
    _restored = false;
    setState(() => _undelivered = false);
    if (snapshot.controls == null && !text.startsWith('/')) {
      _pending = PendingChatPrompt(text, snapshot);
      _deliveryCheck = Timer(const Duration(seconds: 5), () {
        if (!mounted || _pending == null) return;
        setState(() {
          _undelivered = true;
          if (_composer.text.isEmpty) {
            _composer.text = text;
            _restored = true;
          }
        });
      });
    }
    if (widget.onAction != null) {
      unawaited(_act('send', text, null));
    } else if (snapshot.controls == null) {
      widget.onSend?.call(text);
    }
  }

  /// Composing needs a live PTY *and* a session store to read the answer back
  /// from. Without one the prompt would land in a bare shell and vanish — no
  /// bubble, no error — so the composer states why instead.
  bool _canType(ChatTranscriptSnapshot snapshot) {
    if (!widget.canSend) return false;
    final controls = snapshot.controls;
    if (controls != null) {
      // Keep the draft editable while the agent is streaming. Send waits for idle.
      return widget.onAction != null &&
          controls.ready &&
          controls.dialog == null;
    }
    return switch (snapshot.unavailable) {
      // Pi may create its store only after the first prompt.
      ChatTranscriptUnavailable.noSessionFile => widget.agentStarting,
      ChatTranscriptUnavailable.noDirectory ||
      ChatTranscriptUnavailable.unsupportedFamily => false,
      // A failed read is a snapshot problem, not proof the agent is gone.
      ChatTranscriptUnavailable.readFailed || null => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final foreground =
        widget.foreground ?? Theme.of(context).colorScheme.onSurface;
    return ColoredBox(
      color: widget.background ?? Colors.transparent,
      child: ValueListenableBuilder<ChatTranscriptSnapshot>(
        valueListenable: widget.transcript,
        builder: (context, snapshot, _) {
          final pane = Column(
            children: [
              Expanded(child: _buildBody(context, snapshot, foreground)),
              // Another window's conversation is a real possibility here; say
              // so before the user types into it.
              if (snapshot.borrowed && !_undelivered)
                _buildNotice(
                  context,
                  context.l10n.chatPaneForeignSession,
                  Icons.info_outline,
                ),
              if (_undelivered)
                _buildNotice(
                  context,
                  // A pane that launched its own agent is not looking at another
                  // window's session; more likely its agent is stuck on a
                  // prompt or an error the conversation view cannot show.
                  widget.agentStarting
                      ? context.l10n.chatPanePromptUndeliveredAgent
                      : context.l10n.chatPanePromptUndelivered,
                  Icons.error_outline,
                ),
              if (_actionFailed)
                _buildNotice(
                  context,
                  context.l10n.chatPaneSendFailed,
                  Icons.error_outline,
                ),
              if (snapshot.controls case final controls?)
                ChatAgentControls(
                  controls: controls,
                  busy: snapshot.busy,
                  foreground: foreground,
                  onAction: _act,
                  onCommand: (command) {
                    final draft = _composer.text;
                    final text = '$command $draft';
                    _composer.value = TextEditingValue(
                      text: text,
                      selection: TextSelection.collapsed(offset: text.length),
                    );
                    widget.composerFocusNode?.requestFocus();
                  },
                ),
              TpSeparator(color: foreground.withValues(alpha: 0.12)),
              if (_badFile)
                _buildNotice(
                  context,
                  context.l10n.chatFileError,
                  Icons.warning_amber,
                ),
              if (_files.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 96),
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      children: [
                        for (final file in _files)
                          Row(
                            children: [
                              if (file.mime != null)
                                Image.memory(
                                  file.bytes,
                                  width: 44,
                                  height: 44,
                                  cacheWidth: 96,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(Icons.broken_image_outlined),
                                ),
                              Expanded(
                                child: Text(
                                  file.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: foreground),
                                ),
                              ),
                              TpIconButton(
                                icon: Icons.close,
                                tooltip: context.l10n.chatPaneCancel,
                                enabled: !_sendingFiles && !_picking,
                                onTap: () => setState(() {
                                  _files = [..._files]..remove(file);
                                  _badFile = false;
                                }),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              _buildComposer(context, foreground, snapshot),
            ],
          );
          if (snapshot.controls?.files != true) return pane;
          final target = ChatAttachmentDropTarget(
            _canAttach(snapshot) && TickerMode.valuesOf(context).enabled
                ? (payload) => _importFiles(
                    (files) => widget.attachmentImport.drop(files, payload),
                  )
                : null,
          );
          return ExternalFileDropRegion(
            target: target,
            child: WorkspaceFileDropRegion(target: target, child: pane),
          );
        },
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ChatTranscriptSnapshot snapshot,
    Color foreground,
  ) {
    final type = ChatTranscriptType.of(context);
    final l10n = context.l10n;
    final unavailable = snapshot.unavailable;
    if (snapshot.rows.isEmpty) {
      final String message = switch (unavailable) {
        null when snapshot.controls?.failed == true => '',
        null when snapshot.controls?.ready == false => l10n.chatPaneStartingRpc,
        null => l10n.chatPaneEmpty,
        ChatTranscriptUnavailable.noDirectory =>
          l10n.chatPaneUnavailableNoDirectory,
        ChatTranscriptUnavailable.noSessionFile when widget.agentStarting =>
          l10n.chatPaneAgentStarting,
        ChatTranscriptUnavailable.noSessionFile =>
          l10n.chatPaneUnavailableNoSession,
        ChatTranscriptUnavailable.unsupportedFamily =>
          l10n.chatPaneUnavailableUnsupported,
        ChatTranscriptUnavailable.readFailed => l10n.chatPaneUnavailableRead,
      };
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: type.bodyIn(foreground.withValues(alpha: 0.6)),
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: snapshot.rows.length,
      itemBuilder: (context, index) {
        final row = snapshot.rows[index];
        return Padding(
          key: ValueKey(row.id),
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildRow(context, row, foreground),
        );
      },
    );
  }

  Widget _buildRow(BuildContext context, ChatTranscriptRow row, Color fg) {
    final type = ChatTranscriptType.of(context);
    final l10n = context.l10n;
    switch (row.kind) {
      case ChatTranscriptRowKind.user:
      case ChatTranscriptRowKind.assistant:
        final user = row.kind == ChatTranscriptRowKind.user;
        final snapshot = widget.transcript.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (user)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(row.text, style: type.bodyIn(fg)),
              )
            else
              ChatMarkdown(source: row.text, style: type.bodyIn(fg)),
            if (row.text.trim().isNotEmpty)
              ValueListenableBuilder(
                valueListenable: _composer,
                builder: (context, _, _) {
                  final canReuse = _emptyDraft && _canType(snapshot);
                  return Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      TpIconButton(
                        icon: Icons.copy_outlined,
                        tooltip: l10n.editorCopy,
                        onTap: () =>
                            Clipboard.setData(ClipboardData(text: row.text)),
                      ),
                      if (user) ...[
                        TpIconButton(
                          icon: Icons.edit_outlined,
                          tooltip: l10n.chatEditText,
                          enabled: canReuse,
                          onTap: () => _reuse(row.text),
                        ),
                        TpIconButton(
                          icon: Icons.replay,
                          tooltip: l10n.chatResendText,
                          enabled: canReuse && !snapshot.busy,
                          onTap: () => _reuse(row.text, send: true),
                        ),
                      ] else
                        TpIconButton(
                          icon: Icons.format_quote,
                          tooltip: l10n.chatQuoteText,
                          enabled: canReuse,
                          onTap: () => _reuse(
                            '${row.text.split('\n').map((line) => '> $line').join('\n')}\n\n',
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        );
      case ChatTranscriptRowKind.thought:
        return _CollapsibleRow(
          label: l10n.chatPaneThoughts,
          body: row.text,
          expanded: _expanded.contains(row.id),
          foreground: fg,
          onToggle: () => _toggle(row.id),
          italic: true,
        );
      case ChatTranscriptRowKind.tool:
        final header = [
          row.toolName,
          if (row.detail.isNotEmpty) row.detail,
        ].join('  ');
        return _ToolRow(
          header: header,
          body: row.text,
          running: row.running,
          expanded: _expanded.contains(row.id),
          foreground: fg,
          onToggle: () => _toggle(row.id),
        );
      case ChatTranscriptRowKind.notice:
        return Center(
          child: Text(
            l10n.chatPaneCompacted,
            style: type.metaIn(fg.withValues(alpha: 0.45)),
          ),
        );
    }
  }

  void _toggle(String id) {
    setState(() {
      if (!_expanded.remove(id)) _expanded.add(id);
    });
  }

  Widget _buildNotice(BuildContext context, String text, IconData icon) {
    final type = ChatTranscriptType.of(context);
    final color = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: type.metaIn(color))),
        ],
      ),
    );
  }

  Widget _buildComposer(
    BuildContext context,
    Color foreground,
    ChatTranscriptSnapshot snapshot,
  ) {
    final l10n = context.l10n;
    final type = ChatTranscriptType.of(context);
    final enabled = _canType(snapshot) && !_sendingFiles;
    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      _ => false,
    };
    final pasteImages =
        snapshot.controls?.files == true &&
        (desktop || defaultTargetPlatform == TargetPlatform.android);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (snapshot.controls?.files == true)
            TpIconButton(
              icon: Icons.attach_file,
              tooltip: desktop && snapshot.controls?.images == true
                  ? l10n.chatAttachDesktop
                  : l10n.chatAttach,
              enabled:
                  _canAttach(snapshot) &&
                  _files.length < ChatAttachment.maxFiles,
              onTap: () => unawaited(_importFiles(ChatAttachment.pickMore)),
            ),
          Expanded(
            // Enter sends, Shift+Enter breaks the line. The field is multiline
            // (`maxLines: 6`), so on its own it treats every Enter as a newline
            // — the soft keyboard's send action is then the only way out, and a
            // hardware keyboard (desktop, emulator, adb) has no such key.
            child: Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.enter): _SendIntent(),
                SingleActivator(LogicalKeyboardKey.arrowUp, control: true):
                    _EditLastIntent(),
                SingleActivator(LogicalKeyboardKey.arrowUp, meta: true):
                    _EditLastIntent(),
              },
              child: Actions(
                actions: {
                  if (pasteImages) PasteTextIntent: ChatPasteAction(_paste),
                  _EditLastIntent: CallbackAction<_EditLastIntent>(
                    onInvoke: (_) {
                      final last = snapshot.rows
                          .where(
                            (row) => row.kind == ChatTranscriptRowKind.user,
                          )
                          .lastOrNull;
                      if (last != null) _reuse(last.text);
                      return null;
                    },
                  ),
                  _SendIntent: CallbackAction<_SendIntent>(
                    onInvoke: (_) {
                      _send();
                      return null;
                    },
                  ),
                },
                child: TextField(
                  controller: _composer,
                  contextMenuBuilder: (context, editor) => pasteImages
                      ? chatPasteMenu(editor, _paste)
                      : AdaptiveTextSelectionToolbar.editableText(
                          editableTextState: editor,
                        ),
                  onChanged: (_) => _restored = false,
                  focusNode: _focus,
                  enabled: enabled,
                  minLines: 1,
                  maxLines: 6,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  style: type.bodyIn(foreground),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: enabled || snapshot.controls != null
                        ? l10n.chatPaneComposerHint
                        : l10n.chatPaneComposerNeedsAgent,
                    hintStyle: type.bodyIn(foreground.withValues(alpha: 0.4)),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: foreground.withValues(alpha: 0.15),
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (snapshot.busy && widget.onAction != null)
            TpIconButton(
              icon: Icons.stop_circle_outlined,
              tooltip: l10n.chatPaneStop,
              enabled: widget.canSend,
              onTap: () => unawaited(_act('stop', '', null)),
            ),
          // Terminal stores can omit an interruption marker. Keep send
          // available when the last user record has no reply.
          if (snapshot.controls == null || !snapshot.busy)
            TpIconButton(
              icon: Icons.arrow_upward,
              tooltip: l10n.chatPaneSend,
              enabled: enabled && !_picking,
              onTap: _send,
            ),
        ],
      ),
    );
  }
}

class _CollapsibleRow extends StatelessWidget {
  const _CollapsibleRow({
    required this.label,
    required this.body,
    required this.expanded,
    required this.foreground,
    required this.onToggle,
    this.italic = false,
  });

  final String label;
  final String body;
  final bool expanded;
  final Color foreground;
  final VoidCallback onToggle;
  final bool italic;

  @override
  Widget build(BuildContext context) {
    final type = ChatTranscriptType.of(context);
    final dim = foreground.withValues(alpha: 0.55);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onToggle,
          child: Row(
            children: [
              Icon(
                expanded ? Icons.expand_more : Icons.chevron_right,
                size: 16,
                color: dim,
              ),
              Text(label, style: type.metaIn(dim)),
            ],
          ),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 4),
            child: Text(
              body,
              style: type
                  .bodyIn(dim)
                  .copyWith(fontStyle: italic ? FontStyle.italic : null),
            ),
          ),
      ],
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({
    required this.header,
    required this.body,
    required this.running,
    required this.expanded,
    required this.foreground,
    required this.onToggle,
  });

  final String header;
  final String body;
  final bool running;
  final bool expanded;
  final Color foreground;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final type = ChatTranscriptType.of(context);
    final dim = foreground.withValues(alpha: 0.7);
    return InkWell(
      onTap: body.isEmpty ? null : onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: running
                    ? CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : Icon(
                        body.isEmpty
                            ? Icons.circle_outlined
                            : expanded
                            ? Icons.expand_more
                            : Icons.chevron_right,
                        size: 16,
                        color: dim,
                      ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  header,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.metaIn(dim),
                ),
              ),
            ],
          ),
          if (expanded && body.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 20, top: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: foreground.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                body,
                style: type.toolIn(foreground.withValues(alpha: 0.8)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Enter in the composer: submit. Declared so the multiline field's own
/// newline handling does not swallow the key first.
class _SendIntent extends Intent {
  const _SendIntent();
}

class _EditLastIntent extends Intent {
  const _EditLastIntent();
}
