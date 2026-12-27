part of 'chat_transcript_pane.dart';

extension _MobileComposer on _ChatTranscriptPaneState {
  void _insertTrigger(String token) {
    final text = _composer.text;
    final selection = _composer.selection;
    final start = selection.isValid ? selection.start : text.length;
    final prefix = start > 0 && !RegExp(r'\s').hasMatch(text[start - 1])
        ? ' '
        : '';
    final edit = chatComposerApplyInsertion(
      text: text,
      selection: selection,
      replacement: '$prefix$token',
    );
    _composer.value = TextEditingValue(
      text: edit.text,
      selection: TextSelection.collapsed(offset: edit.offset),
    );
    _focus.requestFocus();
  }

  Future<void> _showAgentSettings() async {
    if (_changingAgent || _changingSetting || !_visible) return;
    _focus.unfocus();
    final generation = _paneGeneration;
    final initial = widget.transcript.value;
    bool current() =>
        mounted &&
        _visible &&
        widget.canSend &&
        generation == _paneGeneration &&
        widget.transcript.value.sessionId == initial.sessionId &&
        widget.transcript.value.family == initial.family;
    final options = widget.loadAgentOptions?.call().catchError(
      (Object _) => <String, Object?>{},
    );
    final selected = await showModalBottomSheet<MobileAgentChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 540),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => MobileAgentSettings(
        transcript: widget.transcript,
        options: options,
        current: current,
        apply: _changeAgentSetting,
      ),
    );
    if (selected != null && current()) await _changeAgent(selected);
  }

  Future<void> _chooseSetting(String action) async {
    final s = widget.transcript.value;
    final c = s.controls;
    if (c == null || s.busy || !_canType(s)) return;
    final model = action == 'model';
    final choices = model ? c.models : c.efforts;
    final selected = model ? c.model : c.effort;
    final generation = _paneGeneration;
    final result = await pickMobileChatValue(
      context,
      model ? context.l10n.mobileChatModel : context.l10n.mobileChatEffort,
      choices,
      selected,
      display: model ? null : context.l10n.mobileEffortName,
    );
    if (!mounted ||
        generation != _paneGeneration ||
        !_visible ||
        result == null ||
        selected == result) {
      return;
    }
    final latest = widget.transcript.value;
    final now = latest.controls;
    if (!_canType(latest) ||
        latest.busy ||
        now == null ||
        latest.sessionId != s.sessionId ||
        !(model ? now.models : now.efforts).contains(result)) {
      return;
    }
    if (!model && now.model != c.model) return;
    final ok = await _changeAgentSetting(action, result);
    if (!ok && mounted && _visible && generation == _paneGeneration) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.mobileAgentUnconfirmed)),
      );
    }
  }

  Widget _buildMobileComposer(
    BuildContext context,
    Color fg,
    ChatTranscriptSnapshot s,
  ) {
    final l = context.l10n;
    final c = s.controls;
    final enabled = _canType(s) && !_sendingFiles;
    final idle = enabled && !s.busy && !_forking;
    final canPick = _canAttach(s) && _files.length < ChatAttachment.maxFiles;
    final canFork =
        idle && s.family == 'pi' && c?.ready == true && s.rows.isNotEmpty;
    final hasModels = idle && c?.models.isNotEmpty == true;
    final hasEfforts = idle && c?.efforts.isNotEmpty == true;
    final commands = (c?.commands ?? const <String>[])
        .where((v) => v.trim().isNotEmpty)
        .map(chatComposerCommandText)
        .toSet()
        .toList();
    final settings =
        widget.switchAgent != null ||
        c?.models.isNotEmpty == true ||
        c?.efforts.isNotEmpty == true;
    final skills = commands
        .where((v) => chatComposerCommandText(v).startsWith('/skill:'))
        .toList();
    void templates() => _assistKey.currentState?.toggleTemplates();
    void model() => unawaited(_chooseSetting('model'));
    void effort() => unawaited(_chooseSetting('effort'));
    final shortcuts = <String, ChatShortcut>{
      if (canFork && widget.fork != null)
        '/fork': (label: l.chatPiFork, run: _fork),
      if (hasModels) '/model': (label: l.mobileChatModel, run: model),
      if (hasEfforts) '/effort': (label: l.mobileChatEffort, run: effort),
      if (settings)
        '/agent': (label: l.mobileAgentSettings, run: _showAgentSettings),
      '/search': (label: l.chatPaneSearch, run: _openFind),
      if (widget.listTemplates != null)
        '/templates': (
          label: l.chatComposerAssistTemplatesToggle,
          run: templates,
        ),
      if (widget.searchFiles != null)
        '/file': (
          label: l.mobileChatWorkspaceFiles,
          run: () => _insertTrigger('@'),
        ),
      if (widget.onShowTerminal case final show?)
        '/terminal': (label: l.mobileToTerminal, run: show),
    }..removeWhere((name, _) => commands.contains(name));
    MobileChatOption option(
      IconData icon,
      String title,
      VoidCallback run, [
      String? detail,
    ]) => (icon: icon, title: title, run: run, detail: detail);
    Future<void> pickCommand(bool onlySkills) async {
      if (_composer.text.isEmpty && !onlySkills) {
        _insertTrigger('/');
        return;
      }
      final generation = _paneGeneration;
      final value = await pickMobileChatValue(
        context,
        onlySkills ? l.mobileChatSkills : l.mobileChatCommands,
        onlySkills
            ? skills
            : [
                ...{...commands, ...shortcuts.keys},
              ],
        null,
      );
      if (!mounted ||
          generation != _paneGeneration ||
          !_visible ||
          value == null ||
          !_canType(widget.transcript.value)) {
        return;
      }
      final latest = widget.transcript.value;
      if (latest.sessionId != s.sessionId ||
          latest.family != s.family ||
          !listEquals(latest.controls?.commands, c?.commands)) {
        return;
      }
      if (shortcuts[value] case final shortcut?) {
        shortcut.run();
      } else {
        _insertTrigger('${chatComposerCommandText(value)} ');
      }
    }

    void add() => showMobileChatMenu(
      context,
      l.mobileChatAdd,
      [
        [
          if (canPick && c?.images == true)
            option(
              Icons.image_outlined,
              l.mobileChatPhoto,
              () => _importFiles(ChatAttachment.pickPhotos),
            ),
          if (canPick)
            option(
              Icons.attach_file,
              l.mobileFiles,
              () => _importFiles(ChatAttachment.pickMore),
            ),
        ],
        [
          if (enabled && widget.searchFiles != null)
            option(
              Icons.alternate_email,
              l.mobileChatWorkspaceFiles,
              () => _insertTrigger('@'),
            ),
          if (enabled && skills.isNotEmpty)
            option(
              Icons.view_in_ar_outlined,
              l.mobileChatSkills,
              () => pickCommand(true),
              '${skills.length}',
            ),
          if (enabled)
            option(
              Icons.terminal,
              l.mobileChatCommands,
              () => pickCommand(false),
            ),
          if (enabled && widget.listTemplates != null)
            option(
              Icons.auto_awesome_outlined,
              l.chatComposerAssistTemplatesToggle,
              templates,
            ),
        ],
        [
          if (settings)
            option(Icons.tune, l.mobileAgentSettings, _showAgentSettings),
          if (canFork && widget.fork != null)
            option(Icons.call_split, l.chatPiFork, _fork),
          if (canFork &&
              widget.listForkMessages != null &&
              widget.forkFrom != null &&
              !_forkHistoryLoading)
            option(
              Icons.account_tree_outlined,
              l.chatPiForkHistory,
              _forkFromHistory,
            ),
          option(Icons.search, l.chatPaneSearch, _openFind),
        ],
      ],
      fileHint: canPick ? l.mobileChatFileLimit : null,
      usage: c?.totalTokens == null
          ? null
          : '${l.chatUsage} ${c!.totalTokens}${c.contextPercent == null ? '' : ' · ${c.contextPercent}%'}',
    );
    final busy = s.busy && widget.onAction != null;
    final paste =
        c?.files == true && defaultTargetPlatform == TargetPlatform.android;
    final room =
        (MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom)
            .clamp(160, 820);
    final style = TextStyle(fontSize: 16, height: 1.4, color: fg);
    final modelText = [
      if (c?.model case final name? when name.isNotEmpty)
        name
      else if (settings)
        mobileAgentName(context, s.family),
      if (c?.effort case final level? when level.isNotEmpty)
        l.mobileEffortName(level),
    ].join(' · ');
    Widget button(
      IconData icon,
      String tip,
      VoidCallback? tap, {
      bool primary = false,
    }) => IconButton(
      onPressed: tap,
      tooltip: tip,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        fixedSize: const Size.square(48),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: primary ? Theme.of(context).colorScheme.surface : fg,
        backgroundColor: primary ? fg : fg.withValues(alpha: .055),
        disabledBackgroundColor: fg.withValues(alpha: .06),
        disabledForegroundColor: fg.withValues(alpha: .34),
      ),
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (enabled)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: room * .39),
              child: ChatComposerAssist(
                key: _assistKey,
                controller: _composer,
                focus: _focus,
                commands: commands,
                mobileFamily: s.family,
                onOpenCommands:
                    s.family == 'pi' &&
                        c != null &&
                        widget.loadAgentOptions != null
                    ? () {
                        unawaited(
                          widget.loadAgentOptions!().then<void>(
                            (_) {},
                            onError: (Object _) {},
                          ),
                        );
                      }
                    : null,
                mobileShortcuts: shortcuts,
                searchFiles: widget.searchFiles,
                listTemplates: widget.listTemplates,
                saveTemplate: widget.saveTemplate,
                onTemplateUsed: widget.onTemplateUsed,
                foreground: fg,
              ),
            ),
          ListenableBuilder(
            listenable: Listenable.merge([_composer, _focus]),
            builder: (context, _) {
              final draft = _composer.value;
              final expanded =
                  draft.text.isNotEmpty ||
                  _files.isNotEmpty ||
                  (settings && _focus.hasFocus);
              final sendable =
                  enabled &&
                  !_picking &&
                  !_queuing &&
                  (_files.isNotEmpty || draft.text.trim().isNotEmpty);
              final send = !s.busy || c == null;
              return DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  color: fg.withValues(alpha: .052),
                  border: Border.all(color: fg.withValues(alpha: .11)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Padding(
                        padding: expanded
                            ? const EdgeInsets.fromLTRB(10, 4, 10, 56)
                            : EdgeInsets.fromLTRB(
                                56,
                                0,
                                widget.mobileVoice == null ? 56 : 112,
                                0,
                              ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Center(
                            heightFactor: 1,
                            child: Actions(
                              actions: {
                                if (paste)
                                  PasteTextIntent: ChatPasteAction(_paste),
                              },
                              child: TextField(
                                controller: _composer,
                                focusNode: _focus,
                                enabled: enabled,
                                maxLines: room < 360 ? 2 : 5,
                                minLines: 1,
                                keyboardType: TextInputType.multiline,
                                textInputAction: TextInputAction.newline,
                                contextMenuBuilder: (context, editor) => paste
                                    ? chatPasteMenu(editor, _paste)
                                    : AdaptiveTextSelectionToolbar.editableText(
                                        editableTextState: editor,
                                      ),
                                onChanged: (_) => _restored = false,
                                style: style,
                                decoration: InputDecoration(
                                  isCollapsed: true,
                                  constraints: const BoxConstraints(),
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                  hintText: enabled || c != null
                                      ? l.mobileChatDraft
                                      : l.chatPaneComposerNeedsAgent,
                                  hintStyle: style.copyWith(
                                    color: fg.withValues(alpha: .52),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          button(Icons.add, l.mobileChatAdd, add),
                          Expanded(
                            child: expanded && modelText.isNotEmpty
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: TextButton(
                                      key: const ValueKey(
                                        'mobile-agent-settings',
                                      ),
                                      onPressed:
                                          settings &&
                                              widget.canSend &&
                                              !_changingAgent &&
                                              !_changingSetting
                                          ? _showAgentSettings
                                          : null,
                                      style: TextButton.styleFrom(
                                        foregroundColor: fg,
                                        backgroundColor: fg.withValues(
                                          alpha: .045,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              modelText,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          if (settings)
                                            const Icon(
                                              Icons.expand_more,
                                              size: 18,
                                            ),
                                        ],
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                          if (expanded &&
                              busy &&
                              c?.outboxSupported == true &&
                              c?.dialog == null)
                            button(
                              Icons.playlist_add,
                              l.chatPiQueueDraft,
                              sendable &&
                                      _files.isEmpty &&
                                      c?.outboxSending != true
                                  ? () => _submitPi('outbox')
                                  : null,
                            ),
                          if (widget.mobileVoice case final voice?)
                            voice(_composer, enabled, fg),
                          const SizedBox(width: 8),
                          if (busy)
                            button(
                              Icons.stop_rounded,
                              l.chatPaneStop,
                              widget.canSend
                                  ? () => _act('stop', '', null)
                                  : null,
                            ),
                          if (!busy || (send && expanded))
                            button(
                              Icons.arrow_upward,
                              l.chatPaneSend,
                              sendable && send ? _send : null,
                              primary: sendable && send,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
