part of 'mobile_workbench.dart';

/// Only the selected panel loads. Keep the controls outside the scrollable
/// results so search and parent-folder navigation remain reachable.
class _WorkbenchBrowser extends StatefulWidget {
  const _WorkbenchBrowser({super.key, required this.host, required this.tab});
  final _MobileWorkbenchState host;
  final int tab;
  @override
  State<_WorkbenchBrowser> createState() => _WorkbenchBrowserState();
}

class _WorkbenchBrowserState extends State<_WorkbenchBrowser> {
  _MobileWorkbenchState get host => widget.host;
  _Data? _data;
  bool _error = false;
  List<String> _parts = const [];
  int _epoch = 0;
  String _filter = '';
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([List<String>? parts]) async {
    if (!mounted) return;
    final ticket = ++_epoch;
    setState(() {
      _data = null;
      _error = false;
      if (parts != null) {
        _parts = parts;
        _filter = '';
      }
    });
    try {
      final data = await switch (widget.tab) {
        1 => host.call('board'),
        2 => host.call('files', {'parts': _parts}),
        3 => host.call('git'),
        _ => host.call('history', {'query': host._history.text.trim()}),
      };
      if (mounted && ticket == _epoch) setState(() => _data = data);
    } on Object {
      if (mounted && ticket == _epoch) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final files = widget.tab == 2;
    final data = _data;
    final text = data?['text'] as String?;
    final items = (data?['items'] as List? ?? const [])
        .cast<_Data>()
        .where(
          (item) =>
              _filter.isEmpty ||
              (item['name'] as String).toLowerCase().contains(_filter),
        )
        .toList();
    return Column(
      children: [
        if (files && _parts.isNotEmpty)
          ListTile(
            dense: true,
            leading: IconButton(
              tooltip: l.mobileParent,
              icon: const Icon(Icons.arrow_upward),
              onPressed: () => _load(_parts.sublist(0, _parts.length - 1)),
            ),
            title: Text(
              _parts.join('/'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: text == null
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l.editorCopy,
                        icon: const Icon(Icons.copy, size: 20),
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: text)),
                      ),
                      if (data?['version'] case final int version)
                        IconButton(
                          tooltip: l.mobileEditFile,
                          icon: const Icon(Icons.edit_outlined, size: 22),
                          onPressed: () async {
                            final saved = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => _MobileFileEditor(
                                  host: host,
                                  name: _parts.last,
                                  text: text,
                                  version: version,
                                ),
                              ),
                            );
                            if (mounted && saved == true) await _load();
                          },
                        ),
                    ],
                  ),
          ),
        if (files && _parts.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l.mobileTransferHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        if (widget.tab == 4 || files && text == null && !_error)
          Padding(
            padding: const EdgeInsets.all(12),
            child: TpInput(
              key: ValueKey(_parts.join('/')),
              controller: files ? null : host._history,
              decoration: InputDecoration(
                hintText: files ? l.mobileFindFile : l.mobileHistorySearch,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: files
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.arrow_forward),
                        tooltip: l.chatPaneSearch,
                        onPressed: () => _load(),
                      ),
              ),
              onChanged: files
                  ? (value) => setState(() => _filter = value.toLowerCase())
                  : null,
              onSubmitted: files ? null : (_) => _load(),
            ),
          ),
        if (data?['partial'] == true || data?['more'] == true)
          PairingSheetSubtitle(
            data?['partial'] == true ? l.agentSearchPartial : l.mobileLimited,
          ),
        if (widget.tab == 3 && data?['repo'] == true)
          ListTile(
            leading: const Icon(Icons.account_tree_outlined),
            title: Text(
              '${data?['branch'] ?? 'HEAD'}   ↑${data?['ahead'] ?? 0}  ↓${data?['behind'] ?? 0}',
            ),
          ),
        Expanded(
          child: _error
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      files ? l.mobileFileFailed : l.mobileWorkbenchFailed,
                    ),
                  ),
                )
              : data == null
              ? const Center(child: CircularProgressIndicator())
              : text != null
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SelectableText(
                      text,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              : items.isEmpty
              ? Center(
                  child: Text(switch (widget.tab) {
                    1 => l.agentBoardEmpty,
                    2 => l.mobileNoFiles,
                    3 =>
                      data['repo'] == true
                          ? l.gitNoChanges
                          : l.gitNotARepository,
                    _ => l.chatPaneNoResults,
                  }),
                )
              : widget.tab == 1
              ? _MobileAgentBoard(
                  host: host,
                  items: items,
                  refresh: () => _load(),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(),
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[i];
                      if (files) {
                        final name = item['name'] as String;
                        return ListTile(
                          leading: Icon(
                            item['directory'] == true
                                ? Icons.folder_outlined
                                : Icons.description_outlined,
                          ),
                          title: Text(name),
                          trailing: item['directory'] == true
                              ? null
                              : IconButton(
                                  tooltip: l.mobileTransferDownload,
                                  icon: const Icon(Icons.download_outlined),
                                  onPressed: () => unawaited(
                                    host.client.transfers.download(
                                      host.widget.catalogId,
                                      [..._parts, name],
                                    ),
                                  ),
                                ),
                          onTap: () => _load([..._parts, name]),
                          onLongPress: () => Clipboard.setData(
                            ClipboardData(text: [..._parts, name].join('/')),
                          ),
                        );
                      }
                      if (widget.tab == 3) return _git(item);
                      return ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(
                          (item['title'] ?? item['id']) as String,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            item['family'],
                            item['id'],
                            item['excerpt'],
                          ].whereType<String>().join(' · '),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => host.perform(() async {
                          final result = await host.call('resume', {
                            'id': item['id'],
                            'family': item['family'],
                          });
                          await host.openPane(result['catalogId'] as String);
                        }),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _git(_Data item) {
    final l = context.l10n;
    final path = item['path'] as String;
    final staged = item['staged'] == true;
    final label = staged ? l.gitUnstage : l.gitStage;
    return ListTile(
      leading: Text(item['badge'] as String),
      title: Text(path),
      subtitle: Text(staged ? l.gitStagedChanges : l.gitChanges),
      onTap: () => host.perform(() async {
        // git.diff is authorized against the last git.changes response on this subscription.
        final changes = await host.client.gitChanges();
        if (!mounted || !host.current) return;
        if (changes == null ||
            !changes.files.any((file) => file.path == path)) {
          host.notify(l.pairingDiffFailed);
          return;
        }
        await showMirrorDiff(context, host.client, path: path);
      }),
      trailing: IconButton(
        tooltip: label,
        icon: Icon(
          staged ? Icons.remove_circle_outline : Icons.add_circle_outline,
        ),
        onPressed: () async {
          if (!await host.confirm(l.mobileGitConfirm(label), path) ||
              !mounted) {
            return;
          }
          await host.perform(() async {
            await host.call(staged ? 'unstage' : 'stage', {'path': path});
            await _load();
          });
        },
      ),
    );
  }
}
