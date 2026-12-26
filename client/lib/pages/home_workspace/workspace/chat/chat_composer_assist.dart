import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import 'chat_composer_assist_strip.dart';
import 'chat_composer_assist_templates.dart';
import 'chat_composer_assist_trigger.dart';
import 'mobile_chat_menu.dart';

/// Max width of the assist row so it stays readable on wide desktop panes.
const double chatComposerAssistMaxWidth = 620;

/// Prompt-template + `@file` / `/command` assist strip shown above a chat
/// composer input.
///
/// The strip only renders tap targets: it never requests keyboard focus and
/// never intercepts key events, so typing keeps flowing into the composer.
class ChatComposerAssist extends StatefulWidget {
  const ChatComposerAssist({
    super.key,
    required this.controller,
    required this.focus,
    required this.commands,
    required this.foreground,
    this.searchFiles,
    this.mobileShortcuts,
    this.mobileFamily,
    this.onOpenCommands,
    this.listTemplates,
    this.saveTemplate,
    this.onTemplateUsed,
    this.debounceDuration = const Duration(milliseconds: 140),
  });

  final TextEditingController controller;
  final FocusNode focus;

  /// Slash commands, Pi skills included. Leading `/` optional.
  final List<String> commands;
  final Map<String, ChatShortcut>? mobileShortcuts;
  final String? mobileFamily;
  final VoidCallback? onOpenCommands;

  /// Text/icon color supplied by the composer.
  final Color foreground;

  /// Relative-path search for the `@` mention query. Null disables mentions.
  final Future<List<String>> Function(String query)? searchFiles;

  /// Loads prompt templates (`id, title, body, scope`). Null hides the entry.
  final Future<List<Map<String, String>>> Function()? listTemplates;

  /// Persists a template; an empty `body` deletes it.
  final Future<bool> Function(Map<String, String> template)? saveTemplate;

  /// Fired asynchronously after a template is successfully filled into the
  /// draft. Never blocks insertion and never sends the message.
  final Future<void> Function(String scope, String id)? onTemplateUsed;

  final Duration debounceDuration;

  @override
  State<ChatComposerAssist> createState() => ChatComposerAssistState();
}

class ChatComposerAssistState extends State<ChatComposerAssist> {
  void toggleTemplates() => unawaited(_toggleTemplates());
  Timer? _debounce;
  int _generation = 0;
  ChatComposerTriggerKind? _candidateKind;
  List<String> _candidates = const [];

  bool _templatesOpen = false;
  bool _loadingTemplates = false;
  List<Map<String, String>> _templates = const [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onDraftChanged);
    widget.focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant ChatComposerAssist oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onDraftChanged);
      widget.controller.addListener(_onDraftChanged);
    }
    if (oldWidget.focus != widget.focus) {
      oldWidget.focus.removeListener(_onFocusChanged);
      widget.focus.addListener(_onFocusChanged);
    }
    if (!_sameList(oldWidget.commands, widget.commands) ||
        !_sameList(
          oldWidget.mobileShortcuts?.keys.toList() ?? const [],
          widget.mobileShortcuts?.keys.toList() ?? const [],
        )) {
      _onDraftChanged();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_onDraftChanged);
    widget.focus.removeListener(_onFocusChanged);
    super.dispose();
  }

  ChatComposerTrigger? _triggerAtCaret() {
    final text = widget.controller.text;
    final selection = widget.controller.selection;
    final caret = selection.isValid ? selection.end : text.length;
    return chatComposerTriggerAt(text, caret);
  }

  void _onFocusChanged() {
    if (!widget.focus.hasFocus) {
      _debounce?.cancel();
      _generation++;
      if (_candidates.isNotEmpty) {
        setState(() {
          _candidates = const [];
          _candidateKind = null;
        });
      }
      return;
    }
    _onDraftChanged();
  }

  void _onDraftChanged() {
    if (!widget.focus.hasFocus) return;
    final trigger = _triggerAtCaret();
    if (trigger == null) {
      _clearCandidates();
      return;
    }
    if (trigger.kind == ChatComposerTriggerKind.command) {
      if (_candidateKind != ChatComposerTriggerKind.command) {
        widget.onOpenCommands?.call();
      }
      _debounce?.cancel();
      _generation++;
      final next = chatComposerFilterCandidates(
        widget.mobileShortcuts == null
            ? widget.commands
            : <String>{
                ...widget.commands.map(chatComposerCommandText),
                if (trigger.start == 0) ...widget.mobileShortcuts!.keys,
              }.toList(),
        trigger.query,
        limit: widget.mobileShortcuts == null
            ? chatComposerAssistMaxCandidates
            : widget.commands.length + widget.mobileShortcuts!.length,
        commands: true,
      );
      _publishCandidates(ChatComposerTriggerKind.command, next);
      return;
    }
    final searchFiles = widget.searchFiles;
    if (searchFiles == null) {
      _clearCandidates();
      return;
    }
    _debounce?.cancel();
    final generation = ++_generation;
    _debounce = Timer(widget.debounceDuration, () {
      _searchMentions(searchFiles, trigger, generation);
    });
  }

  Future<void> _searchMentions(
    Future<List<String>> Function(String query) searchFiles,
    ChatComposerTrigger trigger,
    int generation,
  ) async {
    List<String> paths;
    try {
      paths = await searchFiles(trigger.query);
    } catch (_) {
      if (mounted && generation == _generation) _clearCandidates();
      return;
    }
    if (!mounted || generation != _generation) return;
    final current = _triggerAtCaret();
    if (current == null ||
        current.kind != ChatComposerTriggerKind.mention ||
        !current.sameQuery(trigger)) {
      return;
    }
    _publishCandidates(
      ChatComposerTriggerKind.mention,
      chatComposerFilterCandidates(paths, trigger.query),
    );
  }

  void _publishCandidates(ChatComposerTriggerKind kind, List<String> next) {
    if (!mounted) return;
    if (_candidateKind == kind && _sameList(_candidates, next)) return;
    setState(() {
      _candidateKind = kind;
      _candidates = next;
    });
  }

  void _clearCandidates() {
    _debounce?.cancel();
    _generation++;
    if (_candidates.isEmpty && _candidateKind == null) return;
    if (!mounted) return;
    setState(() {
      _candidates = const [];
      _candidateKind = null;
    });
  }

  bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _insertAtRange(int start, int end, String replacement) {
    final edit = chatComposerApplyInsertion(
      text: widget.controller.text,
      selection: TextSelection(baseOffset: start, extentOffset: end),
      replacement: replacement,
    );
    widget.controller.value = TextEditingValue(
      text: edit.text,
      selection: TextSelection.collapsed(offset: edit.offset),
    );
    _clearCandidates();
    _returnFocusToComposer();
  }

  void _insertAtSelection(String replacement) {
    final edit = chatComposerApplyInsertion(
      text: widget.controller.text,
      selection: widget.controller.selection,
      replacement: replacement,
    );
    widget.controller.value = TextEditingValue(
      text: edit.text,
      selection: TextSelection.collapsed(offset: edit.offset),
    );
    _returnFocusToComposer();
  }

  void _returnFocusToComposer() {
    if (widget.focus.canRequestFocus && !widget.focus.hasFocus) {
      widget.focus.requestFocus();
    }
  }

  void _pickCandidate(String candidate) {
    final trigger = _triggerAtCaret();
    final shortcut = widget.mobileShortcuts?[candidate];
    if (shortcut != null &&
        trigger?.start == 0 &&
        _candidateKind == ChatComposerTriggerKind.command) {
      _insertAtRange(0, trigger!.end, '');
      shortcut.run();
      return;
    }
    final text = _candidateKind == ChatComposerTriggerKind.command
        ? '${chatComposerCommandText(candidate)} '
        : '@$candidate ';
    if (trigger != null && _candidateKind != null) {
      _insertAtRange(trigger.start, trigger.end, text);
      return;
    }
    _insertAtSelection(text);
  }

  bool get _canUseTemplates =>
      widget.listTemplates != null || widget.saveTemplate != null;

  Future<void> _toggleTemplates() async {
    if (_templatesOpen) {
      setState(() => _templatesOpen = false);
      return;
    }
    setState(() => _templatesOpen = true);
    await _reloadTemplates();
  }

  Future<void> _reloadTemplates() async {
    final loader = widget.listTemplates;
    if (loader == null) return;
    setState(() => _loadingTemplates = true);
    List<Map<String, String>> loaded;
    try {
      loaded = await loader();
    } catch (_) {
      loaded = const [];
    }
    if (!mounted || !_templatesOpen) return;
    setState(() {
      _templates = loaded;
      _loadingTemplates = false;
    });
  }

  void _insertTemplate(Map<String, String> template) {
    final body = template['body'] ?? '';
    final selection = widget.controller.selection;
    final collapsed = !selection.isValid || selection.isCollapsed;
    final text = widget.controller.text;
    if (chatComposerTemplateUsesInput(body) && collapsed) {
      _insertAtRange(
        0,
        text.length,
        chatComposerRenderTemplate(body, input: text),
      );
    } else {
      _insertAtSelection(
        chatComposerRenderTemplate(body, input: _selectedDraftText()),
      );
    }
    if (_templatesOpen) setState(() => _templatesOpen = false);
    final id = (template['id'] ?? '').trim();
    final onUsed = widget.onTemplateUsed;
    if (id.isNotEmpty && onUsed != null) {
      final scope = chatComposerTemplateScope(template);
      unawaited(() async {
        try {
          await onUsed(scope, id);
        } catch (_) {
          // Recency bookkeeping failures never affect the inserted draft.
        }
      }());
    }
  }

  String _selectedDraftText() {
    final selection = widget.controller.selection;
    if (!selection.isValid || selection.isCollapsed) return '';
    final text = widget.controller.text;
    final start = selection.start.clamp(0, text.length);
    final end = selection.end.clamp(0, text.length);
    return start <= end
        ? text.substring(start, end)
        : text.substring(end, start);
  }

  Future<void> _deleteTemplate(Map<String, String> template) async {
    final save = widget.saveTemplate;
    if (save == null) return;
    final id = (template['id'] ?? '').trim();
    if (id.isEmpty) return;
    final ok = await save({...template, 'body': ''});
    if (!mounted || !ok) return;
    setState(() {
      _templates = [
        for (final item in _templates)
          if ((item['id'] ?? '').trim() != id) item,
      ];
    });
  }

  Future<void> _createTemplate() async {
    final save = widget.saveTemplate;
    if (save == null) return;
    final created = await showChatComposerTemplateEditor(context);
    if (created == null || !mounted) return;
    final ok = await save(created);
    if (!mounted || !ok) return;
    await _reloadTemplates();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final foreground = widget.foreground;
    final showCandidates = _candidates.isNotEmpty && _candidateKind != null;
    if (!showCandidates && !_templatesOpen && !_canUseTemplates) {
      return const SizedBox.shrink();
    }
    if (widget.mobileShortcuts case final shortcuts? when !_templatesOpen) {
      if (!showCandidates) return const SizedBox.shrink();
      return MobileChatSuggestions(
        candidates: _candidates,
        commands: _candidateKind == ChatComposerTriggerKind.command,
        shortcuts: shortcuts,
        family: widget.mobileFamily,
        foreground: foreground,
        onPick: _pickCandidate,
      );
    }
    final templateEntry = _canUseTemplates && widget.mobileShortcuts == null
        ? ChatComposerAssistChip(
            key: chatComposerAssistTemplatesToggleKey,
            icon: Icons.auto_awesome,
            label: l.chatComposerAssistTemplatesToggle,
            tooltip: l.chatComposerAssistTemplatesToggle,
            foreground: foreground,
            onTap: _toggleTemplates,
          )
        : null;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      descendantsAreFocusable: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : chatComposerAssistMaxWidth;
          final maxWidth = width < chatComposerAssistMaxWidth
              ? width
              : chatComposerAssistMaxWidth;
          return Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_templatesOpen)
                      ChatComposerTemplatePanel(
                        templates: _templates,
                        draft: _selectedDraftText(),
                        foreground: foreground,
                        onInsert: _insertTemplate,
                        onClose: () => setState(() => _templatesOpen = false),
                        onCreate: widget.saveTemplate == null
                            ? null
                            : _createTemplate,
                        onDelete: widget.saveTemplate == null
                            ? null
                            : _deleteTemplate,
                      ),
                    if (showCandidates)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: ChatComposerAssistStrip(
                          candidates: _candidates,
                          foreground: foreground,
                          onPick: _pickCandidate,
                          leading: _leadingIcon(_candidateKind!, foreground),
                          trailing: templateEntry,
                        ),
                      )
                    else if (templateEntry != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: templateEntry,
                        ),
                      ),
                    if (_loadingTemplates)
                      SizedBox(
                        height: 2,
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          backgroundColor: Colors.transparent,
                          color: foreground.withValues(alpha: 0.4),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _leadingIcon(ChatComposerTriggerKind kind, Color foreground) {
    final icon = kind == ChatComposerTriggerKind.mention
        ? Icons.alternate_email
        : Icons.bolt;
    return Padding(
      padding: const EdgeInsets.only(right: 5),
      child: Icon(icon, size: 13, color: foreground.withValues(alpha: 0.6)),
    );
  }
}
