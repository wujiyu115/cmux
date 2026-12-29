import 'package:flutter/material.dart';

import '../../../cubits/pairing_client_cubit.dart';
import '../../../l10n/l10n_extensions.dart';
import '../mobile_layout.dart';
import 'mobile_git_client.dart';
import 'mobile_git_diff_view.dart';
import 'mobile_git_history.dart';
import 'mobile_git_models.dart';

/// One commit: metadata header plus the files it changed. Read-only, bound to
/// the same ticket as the history list it was opened from.
class MobileGitCommitPage extends StatefulWidget {
  const MobileGitCommitPage({
    super.key,
    required this.cubit,
    required this.catalogId,
    required this.generation,
    required this.ticket,
    required this.commit,
  });

  final PairingClientCubit cubit;
  final String catalogId;
  final int generation;
  final String ticket;
  final MobileGitCommit commit;

  @override
  State<MobileGitCommitPage> createState() => _MobileGitCommitPageState();
}

class _MobileGitCommitPageState extends State<MobileGitCommitPage> {
  List<MobileGitCommitFile>? _files;
  bool _more = false;
  bool _loading = true;
  bool _failed = false;
  bool _stale = false;
  bool _inactive = false;

  MobileGitClient get _client => MobileGitClient(
    cubit: widget.cubit,
    catalogId: widget.catalogId,
    generation: widget.generation,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _stale = false;
      _inactive = false;
    });
    try {
      final page = await _client.commitFiles(
        ticket: widget.ticket,
        sha: widget.commit.sha,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _files = page.items;
        _more = page.more;
      });
    } on MobileGitStaleException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _stale = true;
      });
    } on MobileGitInactiveException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _inactive = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _openDiff(MobileGitCommitFile file) {
    final l = context.l10n;
    final client = _client;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MobileGitDiffPage(
          title: _basename(file.path),
          scopeLabel: l.scmPCommitDiffScope,
          load: () => client.commitDiff(
            ticket: widget.ticket,
            sha: widget.commit.sha,
            path: file.path,
          ),
        ),
      ),
    );
  }

  static String _basename(String path) {
    final cut = path.lastIndexOf('/');
    return cut < 0 ? path : path.substring(cut + 1);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final commit = widget.commit;
    return Scaffold(
      appBar: AppBar(
        title: Text(commit.shortSha),
        actions: [
          IconButton(
            tooltip: l.gitRefresh,
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MobileLayout.gutter,
                    MobileLayout.gap,
                    MobileLayout.gutter,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        commit.subject,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (commit.author.isNotEmpty) commit.author,
                          if (commit.date != null)
                            mobileGitFormatDate(commit.date),
                        ].join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: MobileLayout.gap),
                      Text(
                        l.scmPCommitFiles,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (_more)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            l.scmPTruncatedList,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(child: _body(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l = context.l10n;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_inactive) return _message(l.mobileRefreshNeeded);
    if (_stale) return _message(l.scmPStaleRead, action: _load);
    if (_failed) return _message(l.mobileWorkbenchFailed, action: _load);
    final files = _files ?? const <MobileGitCommitFile>[];
    if (files.isEmpty) return _message(l.scmPCommitFilesEmpty);
    return ListView.builder(
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        return ListTile(
          minTileHeight: MobileLayout.row,
          leading: Text(file.badge),
          title: Text(file.path, maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: () => _openDiff(file),
        );
      },
    );
  }

  Widget _message(String text, {VoidCallback? action}) {
    final l = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MobileLayout.sectionGap),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: MobileLayout.gap),
              TextButton(onPressed: action, child: Text(l.gitRefresh)),
            ],
          ],
        ),
      ),
    );
  }
}
