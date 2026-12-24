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
  bool _offline = false, _building = false, _indexError = false;
  int _indexed = 0;

  Iterable<ChatHistoryFolder> get _folders =>
      _all ? widget.folders : widget.folders.take(1);
  Map<String, ChatHistoryFolder> get _scopes => {
    for (final folder in _folders)
      ChatHistoryIndex.scope(widget.target, widget.service, folder.directory):
          folder,
  };

  Future<void> _updateIndex({bool clear = false}) async {
    if (_loading || _building || _searching) return;
    final id = ++_scanId;
    bool cancelled() => !mounted || _scanId != id;
    setState(() {
      _building = true;
      _indexed = 0;
      _indexError = _listPartial = false;
    });
    try {
      final index = await ChatHistoryIndex.local();
      if (cancelled()) return;
      if (clear) {
        index.clear(_scopes.keys);
      } else {
        final partial = await index.rebuild(
          widget.service,
          widget.target,
          _folders.map((f) => f.directory).toList(),
          cancelled,
          (count) {
            if (!cancelled()) setState(() => _indexed = count);
          },
        );
        if (cancelled()) return;
        _listPartial = partial;
      }
      _reload(keepPartial: true);
    } on Object {
      if (!cancelled()) {
        setState(() {
          _building = false;
          _indexError = true;
        });
      }
    }
  }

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
    _all = all;
    _reload();
  }

  void _reload({bool keepPartial = false}) {
    setState(() {
      _building = _indexError = false;
      _resetText();
      _entries.clear();
      _loading = true;
      if (!keepPartial) _listPartial = false;
    });
    _scanDone = _scan();
  }

  Future<void> _scan() async {
    final id = ++_scanId;
    bool cancelled() => !mounted || id != _scanId;
    final folders = {for (final folder in _folders) folder.directory: folder};
    try {
      if (_offline) {
        final searchId = _searchId;
        final index = await ChatHistoryIndex.local();
        if (cancelled()) return;
        final result = await index.search(_scopes, _query);
        if (cancelled()) return;
        _entries.addAll(result.entries);
        if (searchId == _searchId) _snippets.addAll(result.snippets);
        return;
      }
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
      if (!cancelled()) {
        if (_offline) {
          _indexError = true;
        } else {
          _listPartial = true;
        }
      }
    } finally {
      if (!cancelled()) setState(() => _loading = false);
    }
  }

  Future<void> _searchText() async {
    if (_query.trim().isEmpty || _searching || _building) return;
    if (_offline) {
      _reload(keepPartial: true);
      return;
    }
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
      child: CustomScrollView(
        shrinkWrap: true,
        slivers: [
          SliverToBoxAdapter(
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
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      label: Text(l.chatOffline),
                      selected: _offline,
                      onSelected: (v) {
                        _offline = v;
                        _reload();
                      },
                    ),
                    if (_offline) ...[
                      TpButton(
                        onPressed: _building
                            ? _reload
                            : _loading
                            ? null
                            : () => _updateIndex(),
                        child: Text(
                          _building ? l.chatIndexStop : l.chatIndexRefresh,
                        ),
                      ),
                      if (!_building)
                        TpButton(
                          onPressed: _loading
                              ? null
                              : () => _updateIndex(clear: true),
                          child: Text(l.chatIndexRemove),
                        ),
                    ],
                  ],
                ),
                if (_offline) ...[
                  Text(
                    l.chatIndexHint,
                    style: TpTextStyles.of(context).mutedMd,
                  ),
                  if (_indexError)
                    Text(l.chatIndexFailed)
                  else if (!_loading)
                    Text(
                      l.chatIndexCount(_building ? _indexed : _entries.length),
                    ),
                ],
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
                    onPressed: _building
                        ? null
                        : _searching
                        ? () => setState(() {
                            _searchId++;
                            _searching = false;
                            _textPartial = true;
                          })
                        : _searchText,
                    child: Text(
                      _searching
                          ? l.chatHistoryStop
                          : _offline
                          ? l.chatOfflineSearch
                          : l.agentSearchHistory,
                    ),
                  ),
                if (_loading || _searching || _building)
                  const LinearProgressIndicator(),
                if (_listPartial || _textPartial) Text(l.agentSearchPartial),
                if (visible.isEmpty &&
                    !_loading &&
                    !_searching &&
                    !_building &&
                    !_indexError)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _query.trim().isEmpty
                          ? l.workspaceTerminalResumeSessionsEmpty
                          : l.chatPaneNoResults,
                    ),
                  ),
              ],
            ),
          ),
          SliverList.builder(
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
        ],
      ),
    );
  }
}
