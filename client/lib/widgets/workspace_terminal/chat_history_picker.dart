part of 'workspace_terminal_resume_menu.dart';

/// Return both the record and the working directory needed to resume it.
Future<ChatHistoryChoice?> pickChatHistory(
  BuildContext context, {
  required List<ChatHistoryFolder> folders,
  required AgentCliSessionService service,
  required RuntimeTarget target,
  String? profile,
}) => showTpDialog<ChatHistoryChoice>(
  context: context,
  builder: (_) => _HistoryPicker(folders, service, target, profile),
);

class _HistoryPicker extends StatefulWidget {
  const _HistoryPicker(this.folders, this.service, this.target, this.profile);
  final List<ChatHistoryFolder> folders;
  final AgentCliSessionService service;
  final RuntimeTarget target;
  final String? profile;

  @override
  State<_HistoryPicker> createState() => _HistoryPickerState();
}

class _HistoryPickerState extends State<_HistoryPicker> {
  final _entries = <ChatHistoryChoice>[];
  final _snippets = <AgentCliSessionRecord, String>{};
  String _query = '';
  bool _all = false, _loading = true, _searching = false;
  bool _listPartial = false, _textPartial = false;
  int _scanId = 0, _searchId = 0;
  late Future<void> _scanDone;

  @override
  void initState() {
    super.initState();
    _scanDone = _scan();
  }

  void _resetText() {
    _searchId++;
    _snippets.clear();
    _searching = _textPartial = false;
  }

  void _changeScope(bool all) {
    if (_all == all) return;
    setState(() {
      _all = all;
      _resetText();
      _entries.clear();
      _loading = true;
      _listPartial = false;
    });
    _scanDone = _scan();
  }

  Future<void> _scan() async {
    final id = ++_scanId;
    bool cancelled() => !mounted || id != _scanId;
    final folders = {
      for (final folder in _all ? widget.folders : widget.folders.take(1))
        folder.directory: folder,
    };
    try {
      await for (final batch in widget.service.scanHistory(
        widget.target,
        folders.keys,
        cancelled,
      )) {
        if (cancelled()) return;
        setState(() {
          _listPartial |= batch.partial;
          final folder = folders[batch.directory]!;
          for (final record in batch.records) {
            _entries.add((folder: folder, record: record));
          }
        });
      }
    } on Object {
      if (!cancelled()) _listPartial = true;
    } finally {
      if (!cancelled()) setState(() => _loading = false);
    }
  }

  Future<void> _searchText() async {
    if (_query.trim().isEmpty || _searching) return;
    final id = ++_searchId;
    bool cancelled() => !mounted || id != _searchId;
    setState(() {
      _searching = true;
      _textPartial = false;
    });
    try {
      // Enter can arrive before the first directory finishes. A changed
      // query or scope cancels this request while it waits for the list.
      await _scanDone;
      if (cancelled()) return;
      final records = visibleChatHistory(
        _entries,
        '',
        const {},
      ).map((e) => e.record).toList();
      final result = await searchChatHistory(
        widget.service,
        widget.target,
        records,
        _query,
        cancelled,
        onMatch: (record, snippet) {
          if (!cancelled()) setState(() => _snippets[record] = snippet);
        },
      );
      if (!cancelled()) _textPartial = result.partial;
    } on Object {
      if (!cancelled()) _textPartial = true;
    } finally {
      if (!cancelled()) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final visible = visibleChatHistory(_entries, _query, _snippets);
    final target = widget.target;
    return TpDialog(
      maxWidth: 650,
      maxHeight: 570,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TpDialogHeader(title: l.workspaceTerminalResumeSessions),
          TpSegmentedPicker<bool>(
            selected: _all,
            alignment: Alignment.centerLeft,
            mobileBreakpoint: 420,
            segments: [
              TpSegmentedOption(
                value: false,
                label: l.chatHistoryCurrent,
                icon: Icons.folder_outlined,
              ),
              TpSegmentedOption(
                value: true,
                label: l.chatHistoryAll,
                icon: Icons.workspaces_outline,
              ),
            ],
            onChanged: _changeScope,
          ),
          if (_all)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                l.chatHistoryScope(
                  widget.profile ?? l.agentProfileDefault,
                  target.id,
                ),
                style: TpTextStyles.of(context).mutedMd,
              ),
            ),
          TpInput(
            autofocus: true,
            decoration: InputDecoration(
              hintText: l.chatHistoryHint,
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (text) => setState(() {
              _query = text;
              _resetText();
            }),
            onSubmitted: (_) => _searchText(),
          ),
          if (_query.trim().isNotEmpty)
            TpButton(
              onPressed: _searching
                  ? () => setState(() {
                      _searchId++;
                      _searching = false;
                      _textPartial = true;
                    })
                  : _searchText,
              child: Text(
                _searching ? l.chatHistoryStop : l.agentSearchHistory,
              ),
            ),
          if (_loading || _searching) const LinearProgressIndicator(),
          if (_listPartial || _textPartial) Text(l.agentSearchPartial),
          if (visible.isEmpty && !_loading && !_searching)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                _query.trim().isEmpty
                    ? l.workspaceTerminalResumeSessionsEmpty
                    : l.chatPaneNoResults,
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final entry = visible[i];
                  final item = entry.record;
                  final subtitle = [
                    if (_all) ...entry.folder.workspaces,
                    if (_all) entry.folder.directory,
                    _familyLabel(l, item.family),
                    item.sessionId,
                  ].join(' · ');
                  return ListTile(
                    leading: Icon(_familyIcon(item.family)),
                    title: Text(
                      _sessionLabel(item),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Tooltip(
                          message: subtitle,
                          child: Text(
                            subtitle,
                            maxLines: _all ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_snippets[item] case final snippet?)
                          Text(
                            snippet,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TpTextStyles.of(context).sm,
                          ),
                      ],
                    ),
                    trailing: item.updatedAt == null
                        ? null
                        : Text(formatCoarseRelativeTime(l, item.updatedAt!)),
                    onTap: () => Navigator.of(context).pop(entry),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
