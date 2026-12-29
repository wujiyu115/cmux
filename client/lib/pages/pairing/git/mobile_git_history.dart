import 'package:flutter/material.dart';

import '../../../cubits/pairing_client_cubit.dart';
import '../../../l10n/l10n_extensions.dart';
import '../../../widgets/git/git_graph_painter.dart';
import '../../../widgets/git/git_graph_refs.dart';
import '../mobile_layout.dart';
import 'mobile_git_client.dart';
import 'mobile_git_commit_page.dart';
import 'mobile_git_graph.dart';
import 'mobile_git_models.dart';

/// `yyyy-MM-dd HH:mm` in local time; commit history is a separate list from
/// the pane's agent session history and uses its own timestamp format.
String mobileGitFormatDate(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Commit history for the mirrored repository, paged explicitly (`skip`).
/// Read-only: no refs, no commands, only the ticket-bound `scmHistory` action.
class MobileGitHistoryView extends StatefulWidget {
  const MobileGitHistoryView({
    super.key,
    required this.cubit,
    required this.catalogId,
    required this.generation,
    required this.ticket,
    this.hasGraph = false,
  });

  final PairingClientCubit cubit;
  final String catalogId;
  final int generation;
  final String ticket;

  /// Host advertises `hasGraph`: rows carry `parents` / `refs`, so the desktop
  /// lane layout is drawn beside every commit, continuing across pages.
  final bool hasGraph;

  @override
  State<MobileGitHistoryView> createState() => _MobileGitHistoryViewState();
}

class _MobileGitHistoryViewState extends State<MobileGitHistoryView> {
  final _items = <MobileGitCommit>[];
  final _graph = MobileGitGraphBuilder();
  bool _loading = true;
  bool _loadingMore = false;
  bool _more = false;
  bool _failed = false;
  bool _stale = false;
  bool _inactive = false;
  int _epoch = 0;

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

  @override
  void didUpdateWidget(covariant MobileGitHistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.generation != widget.generation ||
        oldWidget.ticket != widget.ticket ||
        oldWidget.hasGraph != widget.hasGraph) {
      _load();
    }
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loadingMore || !_more)) return;
    final epoch = ++_epoch;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _failed = false;
        _stale = false;
        _inactive = false;
      }
    });
    try {
      final page = await _client.history(
        ticket: widget.ticket,
        skip: more ? _items.length : 0,
      );
      if (!mounted || epoch != _epoch) return;
      setState(() {
        if (!more) {
          _items.clear();
          _graph.reset();
        }
        _items.addAll(page.items);
        _more = page.more;
        _loading = false;
        _loadingMore = false;
        _syncGraph(page.items);
      });
    } on MobileGitStaleException {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _stale = true;
      });
    } on MobileGitInactiveException {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _inactive = true;
      });
    } on Object {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _failed = true;
      });
    }
  }

  /// Continues the lane layout with the page that was just appended. If the
  /// rows ever fall out of step with the commits, the whole list is laid out
  /// again in one pass so the columns cannot drift.
  void _syncGraph(List<MobileGitCommit> page) {
    if (!widget.hasGraph) return;
    _graph.append(page);
    if (_graph.length != _items.length) {
      _graph.reset();
      _graph.append(_items);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_inactive) return _message(l.mobileRefreshNeeded);
    if (_stale) return _message(l.scmPStaleRead, action: _load);
    if (_failed) return _message(l.mobileWorkbenchFailed, action: _load);
    if (_items.isEmpty) return _message(l.scmPHistoryEmpty, action: _load);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + (_more ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _items.length) {
            return Padding(
              padding: const EdgeInsets.all(MobileLayout.gap),
              child: Center(
                child: _loadingMore
                    ? const CircularProgressIndicator()
                    : TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            MobileLayout.touch,
                          ),
                        ),
                        onPressed: () => _load(more: true),
                        child: Text(l.scmPHistoryMore),
                      ),
              ),
            );
          }
          final commit = _items[index];
          final subtitle = [
            commit.shortSha,
            if (commit.author.isNotEmpty) commit.author,
            if (commit.date != null) mobileGitFormatDate(commit.date),
          ].join(' · ');
          final tile = ListTile(
            minTileHeight: MobileLayout.row,
            leading: widget.hasGraph
                ? null
                : const Icon(Icons.commit, size: 22),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  commit.subject,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (commit.refs.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  GitGraphRefChips(refs: commit.refs),
                ],
              ],
            ),
            subtitle: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => MobileGitCommitPage(
                  cubit: widget.cubit,
                  catalogId: widget.catalogId,
                  generation: widget.generation,
                  ticket: widget.ticket,
                  commit: commit,
                ),
              ),
            ),
          );
          final row = widget.hasGraph ? _graph.rowAt(index) : null;
          if (row == null) return tile;
          final lanes = _graph.visibleLaneCount;
          final width = GitGraphRowView.widthFor(lanes);
          return Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(left: width),
                child: tile,
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: width,
                child: IgnorePointer(
                  child: GitGraphRowView(row: row, laneCount: lanes),
                ),
              ),
            ],
          );
        },
      ),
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
