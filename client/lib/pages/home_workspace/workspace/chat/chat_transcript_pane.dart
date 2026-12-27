import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_attachment.dart';
import '../../../../services/chat/mobile_chat_drafts.dart';
import '../../../../services/chat/mobile_chat_disclosures.dart';
import '../../../../services/chat/chat_attachment_import.dart';
import '../../../../services/chat/chat_find_controller.dart';
import '../../../../services/chat/chat_find_index.dart';
import '../../../../services/chat/chat_image_source.dart';
import '../../../../services/chat/chat_sent_images.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import '../../../../services/chat/pending_chat_prompt.dart';
import '../../../../widgets/workspace_dnd/external_file_drop_region.dart';
import '../../../../widgets/workspace_dnd/workspace_file_drop_region.dart';
import 'chat_agent_controls.dart';
import 'chat_attachment_input.dart';
import 'chat_find_bar.dart';
import 'chat_image_gallery.dart';
import 'chat_workflow_strip.dart';
import 'chat_markdown.dart';
import 'chat_transcript_type.dart';
import 'pi_queue_controls.dart';
import 'pi_outbox.dart';
import 'chat_annotation_scope.dart';
import 'chat_composer_assist.dart';
import '../../../../services/chat/chat_selection.dart';
import '../../../../services/chat/chat_review.dart';
import '../../../../services/chat/pi_idle.dart';
import '../../../../services/chat/pi_branch.dart';
import 'chat_fork_history_sheet.dart';
import 'chat_side_question.dart';
import 'chat_composer_assist_trigger.dart';
import 'mobile_chat_menu.dart';
import 'mobile_agent_settings.dart';
import 'mobile_chat_progress.dart';
import 'mobile_chat_row.dart';
import 'mobile_chat_tool_run.dart';
import 'mobile_chat_workflow.dart';

part 'mobile_chat_composer.dart';

/// Shared transcript and composer for terminal-backed and native conversations.
class ChatTranscriptPane extends StatefulWidget {
  const ChatTranscriptPane({
    required this.transcript,
    this.onSend,
    this.mobile = false,
    this.mobileVoice,
    this.onShowTerminal,
    this.loadAgentOptions,
    this.switchAgent,
    this.mobileDrafts,
    this.mobileDisclosures,
    required this.canSend,
    this.onAction,
    this.agentStarting = false,
    this.changes,
    this.workspaceId,
    this.label,
    this.searchFiles,
    this.listTemplates,
    this.saveTemplate,
    this.onTemplateUsed,
    this.sideQuestion,
    this.fork,
    this.listForkMessages,
    this.forkFrom,
    this.idle,
    this.background,
    this.foreground,
    this.composerFocusNode,
    this.attachmentImport = const ChatAttachmentImport(),
    super.key,
  }) : assert(onAction != null || onSend != null);

  /// Live rows plus the reason a pane has none.
  final ValueListenable<ChatTranscriptSnapshot> transcript;
  final bool mobile;
  final Widget Function(TextEditingController, bool, Color)? mobileVoice;
  final VoidCallback? onShowTerminal;
  final Future<Map<String, Object?>> Function()? loadAgentOptions;
  final Future<bool> Function(MobileAgentChoice)? switchAgent;
  final MobileChatDrafts? mobileDrafts;
  final MobileChatDisclosures? mobileDisclosures;
  final Widget? changes;
  final String? workspaceId, label;
  final Future<List<String>> Function(String)? searchFiles;
  final Future<List<Map<String, String>>> Function()? listTemplates;
  final Future<bool> Function(Map<String, String>)? saveTemplate;
  final Future<void> Function(String scope, String id)? onTemplateUsed;
  final Future<bool> Function(String sessionId, String ticket, String question)?
  sideQuestion;
  final Future<bool> Function()? fork;

  /// User messages of the current Pi session that a branch can start from.
  ///
  /// Null means the host cannot list history; the branch-from-history button
  /// is only rendered when both this and [forkFrom] are provided.
  final Future<List<PiForkMessage>?> Function()? listForkMessages;

  /// Clones the current Pi session up to [entryId] into a new session.
  final Future<bool> Function(String entryId)? forkFrom;
  final PiIdle? idle;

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
  final _assistKey = GlobalKey<ChatComposerAssistState>();
  bool _changingAgent = false;
  bool _changingSetting = false;

  Future<bool> _changeAgentSetting(String action, String value) async {
    final current = widget.transcript.value;
    final controls = current.controls;
    final change = widget.onAction;
    final model = action == 'model';
    if (controls == null ||
        change == null ||
        current.busy ||
        !_visible ||
        !_canType(current) ||
        !(model ? controls.models : controls.efforts).contains(value)) {
      return false;
    }
    if ((model ? controls.model : controls.effort) == value) return true;
    setState(() => _changingSetting = true);
    try {
      return await change(action, value, null);
    } on Object {
      return false;
    } finally {
      if (mounted) setState(() => _changingSetting = false);
    }
  }

  Future<void> _changeAgent(MobileAgentChoice choice) async {
    final change = widget.switchAgent;
    if (change == null ||
        !_visible ||
        !widget.canSend ||
        _changingAgent ||
        _changingSetting ||
        _picking ||
        _sendingFiles ||
        _queuing) {
      return;
    }
    setState(() => _changingAgent = true);
    var ok = false;
    try {
      ok = await change(choice);
    } on Object {
      ok = false;
    } finally {
      if (mounted) {
        setState(() => _changingAgent = false);
        if (!ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.mobileWorkbenchFailed)),
          );
        }
      }
    }
  }

  final _sentImages = ChatSentImages();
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
  var _localDisclosures = MobileChatDisclosures();
  MobileChatDisclosures get _disclosures =>
      widget.mobileDisclosures ?? _localDisclosures;

  // In-transcript find. The query field and the find state outlive the bar so
  // closing it keeps both the user's query and the composer draft.
  final _findQuery = TextEditingController();
  final _findFocus = FocusNode();
  final _find = ChatFindController();

  /// Keys handed to rows that have been a search target, so a hit can be
  /// located once its row is built. One key per row id keeps every key unique
  /// while the target moves.
  final _revealKeys = <String, GlobalKey>{};
  bool _findOpen = false;
  int _findRevealHandled = -1;
  int _revealGeneration = 0;
  bool _revealing = false;

  /// Row indexes the list built most recently, bracketing the next jump.
  int _builtFirst = 0;
  int _builtLast = -1;

  /// A prompt that never showed up in the store — the pane's agent may not be
  /// running, or it may be a different session than the one being read.
  bool _undelivered = false;
  bool _actionFailed = false;
  int _actionGeneration = 0;

  /// A Pi steer / follow-up request is on the wire. Both queue buttons wait for
  /// it, so one draft can never be submitted twice.
  bool _queuing = false;
  bool _forking = false;

  /// The message list of the branch-from-history picker is being fetched.
  bool _forkHistoryLoading = false;

  bool _insertDraft(String text) {
    if (!mounted || !_visible || _sendingFiles || _queuing || text.isEmpty) {
      return false;
    }
    final next = _composer.text.isEmpty ? text : '${_composer.text}\n\n$text';
    _composer.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    return true;
  }

  bool _annotated(ChatAttachment image, String notes) {
    if (!mounted ||
        !_canAttach(widget.transcript.value) ||
        widget.transcript.value.controls?.images != true ||
        _files.length >= ChatAttachment.maxFiles ||
        _files.fold<int>(image.bytes.length, (n, f) => n + f.bytes.length) >
            ChatAttachment.maxBytes) {
      return false;
    }
    setState(() {
      _files = [..._files, image];
      if (notes.isNotEmpty) _insertDraft(notes);
    });
    return true;
  }

  late final String _reviewId = 'pane-${identityHashCode(this)}';
  bool _visible = false;
  void _registerDraft() {
    if (!_visible) return;
    if (widget.workspaceId case final id?) {
      ChatSelection.register(this, id, widget.label ?? id, _insertDraft);
      ChatReviewDrafts.instance.register(
        ChatReviewTarget(
          workspaceId: id,
          paneId: _reviewId,
          label: widget.label ?? id,
          isCurrent: id.startsWith('mirror:'),
          applyDraft: (text) {
            if (!_insertDraft(text)) throw StateError('Draft unavailable');
          },
        ),
      );
    }
  }

  bool _askingSide = false;
  ({String session, String text})? _failedSideDraft;

  Future<void> _askSide({String? shortcut}) async {
    final state = widget.transcript.value;
    final sid = state.sessionId;
    final ticket = state.controls?.sideTicket;
    if (_askingSide ||
        sid == null ||
        ticket == null ||
        !widget.canSend ||
        widget.sideQuestion == null ||
        !state.busy) {
      return;
    }
    final pane = _paneGeneration;
    final draft = _composer.text;
    setState(() => _askingSide = true);
    String? question;
    try {
      question = await showChatSideQuestion(
        context,
        initialText:
            shortcut ??
            (_failedSideDraft?.session == sid ? _failedSideDraft!.text : ''),
      );
      if (question == null || !mounted || pane != _paneGeneration) return;
      final latest = widget.transcript.value;
      final ask = widget.sideQuestion;
      final ok =
          latest.sessionId == sid &&
          latest.controls?.sideTicket == ticket &&
          widget.canSend &&
          ask != null &&
          await ask(sid, ticket, question);
      if (!mounted || pane != _paneGeneration) return;
      _failedSideDraft = ok ? null : (session: sid, text: question);
      if (ok && shortcut != null && _composer.text == draft) _composer.clear();
    } on Object {
      if (mounted && pane == _paneGeneration && question != null) {
        _failedSideDraft = (session: sid, text: question);
      }
    } finally {
      if (mounted && pane == _paneGeneration) {
        setState(() => _askingSide = false);
      }
    }
  }

  Future<void> _fork() async {
    final fork = widget.fork;
    if (fork == null || _forking) return;
    final pane = _paneGeneration;
    setState(() => _forking = true);
    bool ok;
    try {
      ok = await fork();
    } on Object {
      ok = false;
    }
    if (!mounted || _paneGeneration != pane) return;
    setState(() {
      _forking = false;
      _actionFailed = !ok;
    });
  }

  /// Lists the session's user messages, lets the user pick one, then branches
  /// the Pi session up to it. Every await re-checks the pane so a closed
  /// dialog, a swapped transcript, or a disposed pane can never write state.
  Future<void> _forkFromHistory() async {
    final list = widget.listForkMessages;
    if (list == null || _forking || _forkHistoryLoading) return;
    final pane = _paneGeneration;
    setState(() => _forkHistoryLoading = true);
    List<PiForkMessage>? messages;
    try {
      messages = await list();
    } on Object {
      messages = null;
    }
    if (!mounted || _paneGeneration != pane) return;
    setState(() => _forkHistoryLoading = false);
    final entryId = await showChatForkHistoryDialog(
      context,
      messages: messages,
    );
    if (!mounted || _paneGeneration != pane) return;
    final forkFrom = widget.forkFrom;
    if (entryId == null || entryId.isEmpty || forkFrom == null) return;
    if (_forking) return;
    setState(() => _forking = true);
    bool ok;
    try {
      ok = await forkFrom(entryId);
    } on Object {
      ok = false;
    }
    if (!mounted || _paneGeneration != pane) return;
    setState(() {
      _forking = false;
      _actionFailed = !ok;
    });
  }

  Timer? _deliveryCheck;
  PendingChatPrompt? _pending;
  bool _restored = false;

  @override
  void initState() {
    super.initState();
    if (widget.label case final id?) {
      final draft = widget.mobileDrafts?.take(id);
      if (draft != null) {
        _composer.text = draft.text;
        _files = draft.files;
      }
    }
    widget.transcript.addListener(_onTranscriptChanged);
    _find.addListener(_onFindChanged);
    _find.updateRows(widget.transcript.value.rows);
    _followBottom();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible != _visible) {
      _visible = visible;
      if (visible) {
        _registerDraft();
      } else {
        ChatSelection.unregister(this);
        ChatReviewDrafts.instance.unregister(_reviewId);
      }
    }
    if (widget.idle != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.idle?.visible(visible);
      });
    }
  }

  @override
  void didUpdateWidget(ChatTranscriptPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != widget.workspaceId ||
        oldWidget.label != widget.label ||
        oldWidget.transcript != widget.transcript) {
      ChatSelection.unregister(this);
      ChatReviewDrafts.instance.unregister(_reviewId);
      _registerDraft();
    }
    if (oldWidget.transcript != widget.transcript) {
      _forking = false;
      _forkHistoryLoading = false;
      _askingSide = false;
      _failedSideDraft = null;
      oldWidget.transcript.removeListener(_onTranscriptChanged);
      _deliveryCheck?.cancel();
      _pending = null;
      _restored = false;
      _actionGeneration++;
      _actionFailed = false;
      _undelivered = false;
      _queuing = false;
      _composer.clear();
      _paneGeneration++;
      _files = const [];
      _sendingFiles = _picking = _badFile = false;
      _expanded.clear();
      _localDisclosures = MobileChatDisclosures();
      _sentImages.clear();
      _resetFind();
      widget.transcript.addListener(_onTranscriptChanged);
      _find.updateRows(widget.transcript.value.rows);
      _followBottom();
    }
  }

  @override
  void dispose() {
    if (widget.label case final id?) {
      widget.mobileDrafts?.save(id, (text: _composer.text, files: _files));
    }
    ChatSelection.unregister(this);
    ChatReviewDrafts.instance.unregister(_reviewId);
    widget.idle?.visible(false);
    _deliveryCheck?.cancel();
    _revealGeneration++;
    widget.transcript.removeListener(_onTranscriptChanged);
    _find.removeListener(_onFindChanged);
    _find.dispose();
    _findQuery.dispose();
    _findFocus.dispose();
    _scroll.dispose();
    _fallbackFocus.dispose();
    _composer.dispose();
    super.dispose();
  }

  /// Follows new rows only when the reader is already at the bottom, so a
  /// scroll-back is never yanked away by the next poll.
  void _onTranscriptChanged() {
    _sentImages.sync(widget.transcript.value);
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
    // Only new or replaced rows are matched; an unchanged transcript costs
    // nothing.
    _find.updateRows(widget.transcript.value.rows);
  }

  void _followBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _revealing) return;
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

  /// Pi only acknowledges acceptance in its response. Keep the current draft
  /// until then, including for an ordinary idle prompt.
  Future<void> _submitPi(String action) async {
    final callback = widget.onAction;
    final snapshot = widget.transcript.value;
    final controls = snapshot.controls;
    final text = _composer.text.trim();
    if (callback == null ||
        _queuing ||
        _picking ||
        _sendingFiles ||
        _files.isNotEmpty ||
        text.isEmpty ||
        controls == null ||
        (action != 'send' &&
            !piQueueActionsAvailable(
              snapshot,
              canSend: widget.canSend,
              hasOnAction: true,
            ))) {
      return;
    }
    final pane = _paneGeneration;
    setState(() {
      _queuing = true;
      _actionFailed = false;
    });
    bool ok;
    try {
      ok = await callback(
        action,
        action == 'outbox'
            ? jsonEncode({
                'op': 'add',
                'version': controls.outboxRevision,
                'text': text,
              })
            : text,
        null,
      );
    } on Object {
      ok = false;
    }
    if (!mounted || pane != _paneGeneration) return;
    setState(() {
      _queuing = false;
      _actionFailed = !ok;
      // Only drop what was actually queued: anything typed while the request
      // was in flight is a new draft and belongs to the user.
      if (ok && _composer.text.trim() == text) {
        _composer.clear();
        _restored = false;
      }
    });
  }

  // Keep the whole draft until the host acknowledges this batch.
  Future<void> _sendFiles(String text) async {
    final pane = _paneGeneration;
    final start = widget.transcript.value.rows.length;
    final session = widget.transcript.value.sessionId;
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
        _sentImages.sent(text, _files, start, session);
        _sentImages.sync(widget.transcript.value);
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
    if (snapshot.busy &&
        snapshot.controls?.sideTicket != null &&
        _files.isEmpty &&
        widget.sideQuestion != null &&
        _canType(snapshot)) {
      final shortcut = RegExp(r'^/(?:btw|side)(?:\s+|$)').firstMatch(text);
      if (shortcut != null) {
        unawaited(_askSide(shortcut: text.substring(shortcut.end)));
        return;
      }
    }
    if (_queuing ||
        _picking ||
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
    if (snapshot.family == 'pi' && snapshot.controls != null) {
      unawaited(_submitPi('send'));
      return;
    }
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
    if (!widget.canSend || _changingAgent || _changingSetting) return false;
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
    final content = ColoredBox(
      color: widget.background ?? Colors.transparent,
      child: ValueListenableBuilder<ChatTranscriptSnapshot>(
        valueListenable: widget.transcript,
        builder: (context, snapshot, _) {
          final pane = Column(
            children: [
              if (_findOpen) ...[
                ChatFindBar(
                  controller: _findQuery,
                  focusNode: _findFocus,
                  foreground: foreground,
                  matchCount: _find.hits.length,
                  selectedIndex: _find.selectedIndex,
                  onChanged: _find.setQuery,
                  onPrevious: _find.selectPrevious,
                  onNext: _find.selectNext,
                  onClose: _closeFind,
                ),
                TpSeparator(color: foreground.withValues(alpha: 0.08)),
              ],
              Expanded(
                child: widget.mobile
                    ? MobileChatHistory(
                        controller: _scroll,
                        child: _buildBody(context, snapshot, foreground),
                      )
                    : _buildBody(context, snapshot, foreground),
              ),
              if (snapshot.controls?.dialog == null &&
                  !_findOpen &&
                  ((!widget.mobile &&
                          snapshot.controls?.workflow?.isNotEmpty == true) ||
                      widget.changes != null))
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight:
                        (MediaQuery.sizeOf(context).height -
                                MediaQuery.viewInsetsOf(context).bottom)
                            .clamp(120, 640) *
                        0.28,
                  ),
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!widget.mobile)
                          if (snapshot.controls?.workflow case final workflow?)
                            ChatWorkflowStrip(
                              workflow: workflow,
                              includesTools:
                                  snapshot.family == 'pi' &&
                                  workflow.agents.any(
                                    (item) => item.type.isEmpty,
                                  ),
                              foreground: foreground,
                            ),
                        if (widget.changes case final summary?) summary,
                      ],
                    ),
                  ),
                ),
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
              if (_failedSideDraft != null &&
                  _failedSideDraft?.session == snapshot.sessionId)
                _buildNotice(
                  context,
                  context.l10n.chatSideQuestionFailed,
                  Icons.error_outline,
                ),
              if (_actionFailed)
                _buildNotice(
                  context,
                  context.l10n.chatPaneSendFailed,
                  Icons.error_outline,
                ),
              if (snapshot.controls case final controls?
                  when !widget.mobile ||
                      controls.failed ||
                      controls.dialog != null ||
                      controls.error != null)
                ChatAgentControls(
                  showPickers: !widget.mobile,
                  controls: controls,
                  piOptionKeys:
                      snapshot.family == 'pi' &&
                      _desktopPlatform &&
                      !_findOpen &&
                      widget.canSend &&
                      TickerMode.valuesOf(context).enabled,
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
              if (!widget.mobile)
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
                              if (ChatImageSource.fromAttachment(file)
                                  case final image?)
                                ChatImageGallery(
                                  sources: [image],
                                  thumbnailSize: 44,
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
    // Ctrl+F / Cmd+F anywhere in the pane (composer included) opens the find
    // bar. Declared as a shortcut so it never eats the composer's Enter.
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _ChatFindIntent(),
        SingleActivator(LogicalKeyboardKey.keyF, meta: true): _ChatFindIntent(),
      },
      child: Actions(
        actions: {
          _ChatFindIntent: CallbackAction<_ChatFindIntent>(
            onInvoke: (_) {
              _openFind();
              return null;
            },
          ),
        },
        child: ChatAnnotationScope(onAdd: _annotated, child: content),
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
    final progress =
        widget.mobile &&
        snapshot.busy &&
        snapshot.controls?.dialog == null &&
        !_findOpen;
    final workflow = snapshot.controls?.workflow;
    final hasSubagents =
        workflow != null &&
        workflow.isNotEmpty &&
        (snapshot.family != 'pi' ||
            workflow.agents.any((agent) => agent.type.isNotEmpty));
    final showWorkflow = widget.mobile && !_findOpen && hasSubagents;

    if (snapshot.rows.isEmpty && !showWorkflow) {
      if (progress) {
        return Center(
          child: Text(
            l10n.mobileChatWorking,
            style: TextStyle(color: foreground.withValues(alpha: .6)),
          ),
        );
      }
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

    // On mobile, adjacent tool calls become one foldable run like Orca. Find
    // keeps rows flat so its reveal keys and index estimates stay exact.
    final scope = widget.mobile
        ? jsonEncode([widget.label, snapshot.family, snapshot.sessionId])
        : '';
    final entries = widget.mobile && !_findOpen
        ? mobileTranscriptEntries(snapshot.rows, scope)
        : snapshot.rows;
    final extra = (showWorkflow ? 1 : 0) + (progress ? 1 : 0);

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: entries.length + extra,
      itemBuilder: (context, index) {
        if (showWorkflow && index == entries.length) {
          return Padding(
            key: ValueKey('mobileWorkflow.${snapshot.sessionId}'),
            padding: const EdgeInsets.only(bottom: 12),
            child: MobileChatWorkflow(
              workflow: workflow,
              transcript: widget.transcript,
              disclosures: _disclosures,
              scope: scope,
              foreground: foreground,
              includesTools:
                  snapshot.family == 'pi' &&
                  workflow.agents.any((item) => item.type.isEmpty),
            ),
          );
        }
        if (index == entries.length + (showWorkflow ? 1 : 0)) {
          final started = snapshot.rows.reversed
              .where((r) => r.kind == ChatTranscriptRowKind.user)
              .firstOrNull
              ?.at;
          return MobileChatProgress(
            key: ValueKey((snapshot.sessionId, started)),
            started: started,
            foreground: foreground,
            activity: entries.lastOrNull is MobileToolRunData
                ? null
                : _mobileActivity(context, snapshot),
          );
        }
        final entry = entries[index];
        if (entry is MobileArchivedWorkflow) {
          final anchor = entry.anchor;
          return Padding(
            key: ValueKey('mobileArchivedWorkflow.$anchor'),
            padding: const EdgeInsets.only(bottom: 12),
            child: MobileChatWorkflow(
              workflow: entry.workflow,
              // An archived sheet is immutable. It must never start following
              // a similarly named agent in a later turn.
              disclosures: _disclosures,
              scope: entry.workflow.agents.first.startedAtMs == null
                  ? jsonEncode([scope, anchor])
                  : scope,
              foreground: foreground,
              includesTools: snapshot.family == 'pi',
            ),
          );
        }
        if (entry is MobileToolRunData) {
          final key = entry.identity;
          final expanded = _disclosures[key] ?? entry.rows.any((r) => r.failed);
          return Padding(
            key: ValueKey(key),
            padding: const EdgeInsets.only(bottom: 10),
            child: MobileChatToolRun(
              rows: entry.rows,
              expanded: expanded,
              identity: key,
              onToggle: () => setState(() => _disclosures[key] = !expanded),
              foreground: foreground,
              active:
                  progress &&
                  index == entries.length - 1 &&
                  !(showWorkflow &&
                      workflow.agents.any((agent) => agent.phase.working)),
              rowBuilder: (context, row, i) => _buildRow(
                context,
                row,
                foreground,
                memberId: entry.memberIds[i],
              ),
            ),
          );
        }
        final row = entry as ChatTranscriptRow;
        // Which rows this frame built, so a jump that lands short of its target
        // can bracket the next estimate instead of guessing again.
        if (index < _builtFirst) _builtFirst = index;
        if (index > _builtLast) _builtLast = index;
        return Padding(
          // Rows that have been a search target keep their key so a hit can be
          // located once the row is built at any scroll offset.
          key: _revealKeys[row.id] ?? ValueKey(row.id),
          padding: EdgeInsets.only(
            bottom:
                widget.mobile &&
                    (row.kind == ChatTranscriptRowKind.user ||
                        row.kind == ChatTranscriptRowKind.assistant)
                ? 20
                : 10,
          ),
          child: _findOpen && _find.selected?.rowId == row.id
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        width: 3,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    color: foreground.withValues(alpha: 0.08),
                  ),
                  child: _buildRow(context, row, foreground),
                )
              : _buildRow(context, row, foreground),
        );
      },
    );
  }

  String? _mobileActivity(
    BuildContext context,
    ChatTranscriptSnapshot snapshot,
  ) {
    final l = context.l10n;
    final tool = snapshot.rows
        .where((row) => row.kind == ChatTranscriptRowKind.tool && row.running)
        .lastOrNull;
    if (tool != null) {
      final name = tool.toolName.trim().isNotEmpty
          ? tool.toolName.trim()
          : tool.detail.trim();
      return name.isEmpty
          ? l.mobileToolRunRunningGeneric
          : l.mobileToolRunRunning(name);
    }
    final workflow = snapshot.controls?.workflow;
    if (workflow == null) return null;
    final workingAgent = workflow.agents
        .where(
          (agent) =>
              agent.phase.working &&
              (snapshot.family != 'pi' || agent.type.isNotEmpty),
        )
        .lastOrNull;
    // The roster already names the active subagent immediately above this
    // footer. Leave the footer for the elapsed time of the whole turn.
    if (workingAgent != null) return null;
    final workingTool = workflow.agents
        .where((agent) => agent.phase.working)
        .lastOrNull;
    if (workingTool != null) {
      final label = workingTool.title.trim().isNotEmpty
          ? workingTool.title.trim()
          : workingTool.lastTool.trim();
      return label.isEmpty
          ? l.mobileToolRunRunningGeneric
          : l.mobileToolRunRunning(label);
    }
    return null;
  }

  Widget _buildRow(
    BuildContext context,
    ChatTranscriptRow row,
    Color fg, {
    String? memberId,
  }) {
    if (widget.mobile) {
      final user = row.kind == ChatTranscriptRowKind.user;
      final images = _sentImages[row.id];
      return ValueListenableBuilder(
        valueListenable: _composer,
        builder: (context, _, _) {
          final snapshot = widget.transcript.value;
          final reuse = _emptyDraft && _canType(snapshot);
          return MobileChatRow(
            row: row,
            foreground: fg,
            expanded: memberId == null
                ? _expanded.contains(row.id)
                : _disclosures[memberId] ?? false,
            onToggle: () {
              if (memberId == null) return _toggle(row.id);
              setState(
                () =>
                    _disclosures[memberId] = !(_disclosures[memberId] ?? false),
              );
            },
            onReuse: !reuse
                ? null
                : () => _reuse(
                    user
                        ? row.text
                        : '${row.text.split('\n').map((line) => '> $line').join('\n')}\n\n',
                  ),
            onReplay: user && reuse && !snapshot.busy
                ? () => _reuse(row.text, send: true)
                : null,
            gallery: user && images != null
                ? ChatImageGallery(sources: images)
                : null,
          );
        },
      );
    }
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
            if (user && _sentImages[row.id] != null)
              ChatImageGallery(sources: _sentImages[row.id]!),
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

  static bool get _desktopPlatform => switch (defaultTargetPlatform) {
    TargetPlatform.linux ||
    TargetPlatform.macOS ||
    TargetPlatform.windows => true,
    _ => false,
  };

  /// Where the selected hit lands vertically in the viewport.
  static const double _findRevealAlignment = 0.35;

  /// Drops the find state for a different transcript. Called from
  /// [didUpdateWidget], so it must not [setState].
  void _resetFind() {
    _revealGeneration++;
    _revealing = false;
    _findRevealHandled = -1;
    _findOpen = false;
    _findQuery.clear();
    _find.clear();
    _revealKeys.clear();
  }

  void _openFind() {
    final opening = !_findOpen;
    if (opening) setState(() => _findOpen = true);
    final query = _findQuery.text;
    if (query.isNotEmpty) {
      _findQuery.selection = TextSelection(
        baseOffset: 0,
        extentOffset: query.length,
      );
      _find.setQuery(query);
    }
    if (!opening) {
      _findFocus.requestFocus();
      return;
    }
    // The field only gets a focus scope once the bar is built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _findOpen) _findFocus.requestFocus();
    });
  }

  void _closeFind() {
    if (!_findOpen) return;
    _revealGeneration++; // cancels a jump that is still stepping
    _revealing = false;
    _findRevealHandled = -1;
    // Cleared before the controller notifies, so the listener does not rebuild
    // for a bar that is going away.
    _findOpen = false;
    _find.clear(); // cancels queued slices and drops the hits
    if (!mounted) return;
    setState(() {});
    // The draft is untouched: only the focus comes back.
    if (_desktopPlatform) _focus.requestFocus();
  }

  void _onFindChanged() {
    if (!mounted) return;
    if (_find.revealSerial != _findRevealHandled) {
      _findRevealHandled = _find.revealSerial;
      final hit = _find.selected;
      if (hit != null) unawaited(_revealHit(hit));
    }
    if (_findOpen) setState(() {});
  }

  /// Expands the row holding [hit] when the match is in its collapsed body, then
  /// scrolls the variable-height list until the row is on screen.
  Future<void> _revealHit(ChatFindHit hit) async {
    final generation = ++_revealGeneration;
    _revealing = true;
    final keyed = _revealKeyFor(hit.rowId);
    final expanded = hit.collapsed && _expanded.add(hit.rowId);
    if (keyed || expanded) setState(() {});
    // Let the row mount (and an expanded body take its real height).
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || generation != _revealGeneration) return;
    final rows = widget.transcript.value.rows;
    var index = hit.rowIndex;
    if (index < 0 || index >= rows.length || rows[index].id != hit.rowId) {
      index = rows.indexWhere((row) => row.id == hit.rowId);
    }
    if (index < 0) {
      _revealing = false;
      return;
    }
    double? hiOffset;
    var loOffset = 0.0;
    var loIndex = 0;
    var hiIndex = rows.length - 1;
    for (var attempt = 0; attempt < 12; attempt++) {
      if (!mounted || generation != _revealGeneration) return;
      if (!_scroll.hasClients) {
        await WidgetsBinding.instance.endOfFrame;
        continue;
      }
      final position = _scroll.position;
      hiOffset ??= position.maxScrollExtent;
      final target = _revealKeys[hit.rowId]?.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(
          target,
          alignment: _findRevealAlignment,
          duration: Duration.zero,
        );
        if (!mounted || generation != _revealGeneration) return;
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || generation != _revealGeneration) return;
        // The row survived the jump, so it is built and on screen.
        if (_revealKeys[hit.rowId]?.currentContext != null) break;
        continue;
      }
      // Not built yet: jump to an estimate, then bracket with the built window.
      // A long variable-height list converges in a couple of frames this way
      // and never has to build or measure rows outside the viewport.
      final first = _builtFirst;
      final last = _builtLast;
      if (last >= 0 && index > last) {
        loOffset = position.pixels;
        loIndex = last;
      } else if (last >= 0 && index < first) {
        hiOffset = position.pixels;
        hiIndex = first;
      }
      final span = hiIndex - loIndex;
      final fraction = span <= 0
          ? 0.0
          : ((index - loIndex) / span).clamp(0.0, 1.0);
      var next = loOffset + (hiOffset - loOffset) * fraction;
      if ((next - position.pixels).abs() < 1) {
        // The bracket no longer narrows: step one viewport towards the row.
        final step = position.viewportDimension * 0.8;
        next = index > (last < 0 ? index : last)
            ? position.pixels + step
            : position.pixels - step;
      }
      _builtFirst = rows.length;
      _builtLast = -1;
      _scroll.jumpTo(next.clamp(0.0, position.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted && generation == _revealGeneration) _revealing = false;
  }

  /// Gives [rowId] a key it keeps, so a later reveal can find the row wherever
  /// the list ends up scrolled. Returns true when a key had to be created.
  bool _revealKeyFor(String rowId) {
    if (_revealKeys.containsKey(rowId)) return false;
    _revealKeys[rowId] = GlobalKey(debugLabel: 'chat-find-target');
    if (_revealKeys.length > 64) _revealKeys.remove(_revealKeys.keys.first);
    return true;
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
    if (widget.mobile) {
      final c = snapshot.controls;
      final queue = _buildPiQueueRows(snapshot, foreground);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (snapshot.busy || queue.isNotEmpty || c?.outbox.isNotEmpty == true)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (MediaQuery.sizeOf(context).height -
                            MediaQuery.viewInsetsOf(context).bottom)
                        .clamp(160, 700) *
                    .2,
              ),
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  children: [
                    if (widget.sideQuestion != null &&
                        widget.canSend &&
                        snapshot.busy &&
                        c?.sideTicket != null)
                      TpButton(
                        variant: TpButtonVariant.secondary,
                        size: TpControlSize.small,
                        onPressed: _askingSide ? null : () => _askSide(),
                        child: Text(l10n.chatSideQuestion),
                      ),
                    if (c != null &&
                        c.outbox.isNotEmpty &&
                        widget.onAction != null)
                      PiOutbox(
                        controls: c,
                        foreground: foreground,
                        enabled: widget.canSend && c.ready && !c.outboxSending,
                        onAction: (action, value, id) async =>
                            await widget.onAction!(action, value, id),
                      ),
                    ...queue,
                  ],
                ),
              ),
            ),
          _buildMobileComposer(context, foreground, snapshot),
        ],
      );
    }
    final desktop = _desktopPlatform;
    final pasteImages =
        snapshot.controls?.files == true &&
        (desktop || defaultTargetPlatform == TargetPlatform.android);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.searchFiles != null ||
              widget.listTemplates != null ||
              snapshot.controls?.outboxSupported == true)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (MediaQuery.sizeOf(context).height -
                            MediaQuery.viewInsetsOf(context).bottom)
                        .clamp(120, 700) *
                    0.32,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (enabled &&
                        (widget.searchFiles != null ||
                            widget.listTemplates != null))
                      ChatComposerAssist(
                        controller: _composer,
                        focus: _focus,
                        commands: snapshot.controls?.commands ?? const [],
                        searchFiles: widget.searchFiles,
                        listTemplates: widget.listTemplates,
                        saveTemplate: widget.saveTemplate,
                        onTemplateUsed: widget.onTemplateUsed,
                        foreground: foreground,
                      ),
                    if (widget.sideQuestion != null &&
                        widget.canSend &&
                        snapshot.busy &&
                        snapshot.controls?.sideTicket != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TpButton(
                          variant: TpButtonVariant.secondary,
                          size: TpControlSize.small,
                          onPressed: _askingSide
                              ? null
                              : () => unawaited(_askSide()),
                          child: Text(l10n.chatSideQuestion),
                        ),
                      ),
                    if (snapshot.controls case final c?
                        when c.outbox.isNotEmpty && widget.onAction != null)
                      PiOutbox(
                        controls: c,
                        foreground: foreground,
                        enabled: widget.canSend && c.ready && !c.outboxSending,
                        onAction: (action, value, id) async =>
                            await widget.onAction!(action, value, id),
                      ),
                    ..._buildPiQueueRows(snapshot, foreground),
                  ],
                ),
              ),
            )
          else
            ..._buildPiQueueRows(snapshot, foreground),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Phones and tablets have no Ctrl+F, so the pane carries a button.
              if (!desktop)
                TpIconButton(
                  icon: Icons.search,
                  tooltip: l10n.chatPaneSearch,
                  onTap: _openFind,
                ),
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
                        hintStyle: type.bodyIn(
                          foreground.withValues(alpha: 0.4),
                        ),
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
              if (widget.idle case final idle?
                  when !snapshot.busy && snapshot.controls?.ready == true)
                TpIconButton(
                  icon: idle.enabled ? Icons.bedtime : Icons.bedtime_outlined,
                  tooltip: idle.enabled
                      ? l10n.chatPiSleepOff
                      : l10n.chatPiSleepOn,
                  onTap: () => idle.setEnabled(!idle.enabled),
                ),
              if (!snapshot.busy &&
                  widget.fork != null &&
                  snapshot.family == 'pi' &&
                  snapshot.controls?.ready == true &&
                  snapshot.rows.isNotEmpty)
                TpIconButton(
                  icon: Icons.call_split,
                  tooltip: l10n.chatPiFork,
                  enabled: enabled && !_forking,
                  onTap: () => unawaited(_fork()),
                ),
              if (!snapshot.busy &&
                  widget.listForkMessages != null &&
                  widget.forkFrom != null &&
                  snapshot.family == 'pi' &&
                  snapshot.controls?.ready == true &&
                  snapshot.rows.isNotEmpty)
                TpIconButton(
                  key: chatForkHistoryButtonKey,
                  icon: Icons.account_tree_outlined,
                  iconWidget: _forkHistoryLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 1.6),
                        )
                      : null,
                  tooltip: l10n.chatPiForkHistory,
                  enabled: enabled && !_forking && !_forkHistoryLoading,
                  onTap: () => unawaited(_forkFromHistory()),
                ),
              if (snapshot.busy &&
                  snapshot.controls?.outboxSupported == true &&
                  snapshot.controls?.dialog == null &&
                  widget.onAction != null)
                TpIconButton(
                  icon: Icons.playlist_add,
                  tooltip: l10n.chatPiQueueDraft,
                  enabled:
                      enabled &&
                      !_queuing &&
                      _files.isEmpty &&
                      snapshot.controls?.outboxSending != true,
                  onTap: () => unawaited(_submitPi('outbox')),
                ),
              if (snapshot.busy && widget.onAction != null)
                TpIconButton(
                  icon: Icons.stop_circle_outlined,
                  tooltip:
                      snapshot.controls?.outboxSupported == true &&
                          ((snapshot.controls?.pendingSteers ?? 0) +
                                  (snapshot.controls?.pendingFollowUps ?? 0) >
                              0)
                      ? l10n.chatPiStopCurrent
                      : l10n.chatPaneStop,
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
        ],
      ),
    );
  }

  /// Pi-only rows above the composer: what is queued (or which phase the agent
  /// is in) and, while a turn is running, the deliberate steer / follow-up
  /// choice for the draft. Everything here is opt-in: nothing is rendered for
  /// other families, other snapshots, or empty values.
  List<Widget> _buildPiQueueRows(
    ChatTranscriptSnapshot snapshot,
    Color foreground,
  ) {
    final controls = snapshot.controls;
    if (controls == null ||
        snapshot.family != 'pi' ||
        controls.dialog != null) {
      return const [];
    }
    final rows = <Widget>[];
    if (piQueueStatusVisible(snapshot)) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: PiQueueStatusStrip(
                  controls: controls,
                  foreground: foreground,
                ),
              ),
              if (controls.outboxSupported &&
                  controls.pendingSteers + controls.pendingFollowUps > 0)
                TpIconButton(
                  icon: Icons.restore_page_outlined,
                  tooltip: context.l10n.chatPiStopRecover,
                  enabled: widget.canSend && !controls.outboxSending,
                  onTap: () => unawaited(_act('stopRecover', '', null)),
                ),
            ],
          ),
        ),
      );
    }
    if (piQueueActionsAvailable(
      snapshot,
      canSend: widget.canSend,
      hasOnAction: widget.onAction != null,
    )) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          // The draft decides whether there is anything to queue, and typing
          // does not rebuild the pane on its own.
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _composer,
            builder: (context, value, _) =>
                widget.mobile && value.text.trim().isEmpty && !_queuing
                ? const SizedBox.shrink()
                : PiQueueActionBar(
                    enabled:
                        !_queuing &&
                        !_picking &&
                        !_sendingFiles &&
                        _files.isEmpty &&
                        value.text.trim().isNotEmpty,
                    inFlight: _queuing,
                    onSteer: () => unawaited(_submitPi('steer')),
                    onFollowUp: () => unawaited(_submitPi('followUp')),
                  ),
          ),
        ),
      );
    }
    return rows;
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

/// Ctrl+F / Cmd+F inside the pane.
class _ChatFindIntent extends Intent {
  const _ChatFindIntent();
}
