// Read-only review sidebar panel: paginated commit history + commit details, or
// branch comparison against a base branch (defaults to main/master/upstream).
//
// Both modes list files on the left (or on top on narrow widths) and render the
// selected file's diff through the shared [GitReviewDiffPane]. Diffs load on
// demand and are cached per (revision, path); every async result is fenced to
// the repo root that started it so local / WSL / SSH sessions never mix.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/git_status.dart';
import '../../services/git/git_review_service.dart';
import '../../services/git/git_service.dart' show GitException;
import 'git_graph_layout.dart';
import 'git_graph_painter.dart';
import 'git_graph_refs.dart';
import 'git_review_diff_cache.dart';
import 'git_review_diff_pane.dart';
import 'git_revision_dialog.dart';

export 'git_combined_review_dialog.dart' show showGitCombinedDiff;

part 'git_review_tiles.dart';
part 'git_review_layout.dart';

/// Data the review panel needs. Implemented over [GitReviewService] and faked
/// in widget tests.
abstract class GitReviewDataSource {
  Future<List<GitReviewCommit>> history(
    String root, {
    int skip = 0,
    int limit = 40,
  });

  Future<List<GitFileChange>> changes(String root, {required String revision});

  Future<String> commitDiff(
    String root, {
    required String revision,
    required String path,
  });

  Future<GitBranchComparison> compare(String root, {required String base});

  Future<String> compareDiff(
    String root, {
    required String base,
    required String path,
  });
}

/// Optional extension of [GitReviewDataSource] for sources that can supply
/// parent + ref metadata for the history graph.
///
/// Deliberately a separate interface: data sources that only implement
/// [GitReviewDataSource] keep compiling and the panel simply renders the plain
/// commit list without lane/graph data.
abstract class GitReviewGraphDataSource implements GitReviewDataSource {
  /// One page of commits in `--topo-order` with parents and refs.
  Future<List<GitReviewGraphCommit>> historyGraph(
    String root, {
    int skip = 0,
    int limit = 40,
  });
}

/// Default [GitReviewDataSource] backed by the shared [GitReviewService].
class GitReviewServiceDataSource implements GitReviewGraphDataSource {
  GitReviewServiceDataSource(this._service);

  final GitReviewService _service;

  @override
  Future<List<GitReviewCommit>> history(
    String root, {
    int skip = 0,
    int limit = 40,
  }) => _service.history(root, skip: skip, limit: limit);

  @override
  Future<List<GitReviewGraphCommit>> historyGraph(
    String root, {
    int skip = 0,
    int limit = 40,
  }) => _service.historyGraph(root, skip: skip, limit: limit);

  @override
  Future<List<GitFileChange>> changes(
    String root, {
    required String revision,
  }) => _service.changes(root, revision: revision);

  @override
  Future<String> commitDiff(
    String root, {
    required String revision,
    required String path,
  }) => _service.commitDiff(root, revision: revision, path: path);

  @override
  Future<GitBranchComparison> compare(String root, {required String base}) =>
      _service.compare(root, base: base);

  @override
  Future<String> compareDiff(
    String root, {
    required String base,
    required String path,
  }) => _service.compareDiff(root, base: base, path: path);
}

/// Commit history / branch comparison panel. Set [history] to true for the
/// paginated commit list, false for branch comparison against a base branch.
class GitReviewPanel extends StatefulWidget {
  const GitReviewPanel({
    super.key,
    required this.cubit,
    required this.history,
    this.dataSource,
  });

  final GitCubit cubit;

  /// True: commit history + commit detail. False: branch comparison.
  final bool history;

  /// Injectable data source for tests; defaults to [GitReviewService] over the
  /// cubit's git runner.
  final GitReviewDataSource? dataSource;

  @override
  State<GitReviewPanel> createState() => _GitReviewPanelState();
}

class _GitReviewPanelState extends State<GitReviewPanel> {
  static const int _pageSize = 40;

  late GitReviewDataSource _source;
  late final GitDiffCache _cache;
  late AppLocalizations _strings;
  late String _root;
  late (String?, String?) _head;
  int _generation = 0;

  final ScrollController _scroll = ScrollController();

  // ---- history state ----
  final List<GitReviewCommit> _commits = [];
  // Graph data (parallel to [_commits]): commits with parents/refs plus the
  // layout rows. Empty when the data source cannot supply graph metadata.
  final List<GitReviewGraphCommit> _graphCommits = [];
  List<GitGraphRow> _graphRows = const [];
  Map<String, List<GitReviewRef>> _graphRefs = const {};
  int _graphLaneCount = 0;
  bool _loadingPage = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _historyError;
  String? _moreError;
  String? _selectedSha;
  List<GitFileChange>? _commitFiles;
  String? _commitFilesError;
  bool _loadingCommitFiles = false;
  String? _selectedCommitPath;
  final Map<String, List<GitFileChange>> _commitFilesCache = {};

  // ---- compare state ----
  String? _base;
  List<String> _baseOptions = const [];
  GitBranchComparison? _comparison;
  String? _compareError;
  bool _loadingCompare = false;
  String? _selectedComparePath;

  GitCubit get _cubit => widget.cubit;

  @override
  void initState() {
    super.initState();
    _source = _resolveSource();
    _cache = GitDiffCache(onChanged: _onCacheChanged);
    _root = _cubit.state.repoRoot;
    _head = (_cubit.state.status.branch, _cubit.state.status.headOid);
    _scroll.addListener(_onScroll);
    if (widget.history) {
      unawaited(_loadFirstPage());
    } else {
      _primeBranches();
    }
  }

  /// Loads the branch list, then picks the default base.
  ///
  /// The `.then` path matters when branches resolve before the first build
  /// subscribes the bloc listener — otherwise no base would ever be chosen.
  void _primeBranches() {
    unawaited(
      _cubit.ensureBranches().then((_) {
        if (!mounted) return;
        _applyBaseCandidates(_cubit.state);
      }),
    );
    _applyBaseCandidates(_cubit.state);
  }

  @override
  void didUpdateWidget(covariant GitReviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cubit != widget.cubit ||
        oldWidget.history != widget.history ||
        oldWidget.dataSource != widget.dataSource) {
      _source = _resolveSource();
      _root = widget.cubit.state.repoRoot;
      _head = (_cubit.state.status.branch, _cubit.state.status.headOid);
      _resetForRoot();
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _cache.dispose();
    super.dispose();
  }

  GitReviewDataSource _resolveSource() {
    final injected = widget.dataSource;
    if (injected != null) return injected;
    return GitReviewServiceDataSource(GitReviewService(_cubit.service.runner));
  }

  /// The active source when it can also supply graph metadata.
  GitReviewGraphDataSource? get _graphSource {
    final source = _source;
    return source is GitReviewGraphDataSource ? source : null;
  }

  /// Recomputes lanes over every loaded commit.
  ///
  /// Runs from scratch on each page so the tail lanes of one page continue
  /// seamlessly into the next (the layout is deterministic in display order).
  void _rebuildGraph() {
    if (_graphCommits.isEmpty) {
      _graphRows = const [];
      _graphRefs = const {};
      _graphLaneCount = 0;
      return;
    }
    final layout = GitGraphLayout.build(_graphCommits);
    _graphRows = layout.rows;
    _graphRefs = {for (final commit in _graphCommits) commit.sha: commit.refs};
    _graphLaneCount = layout.laneCount;
  }

  void _onCacheChanged() {
    if (!mounted) return;
    setState(() {});
  }

  static String _describe(Object error) {
    if (error is GitException) return error.message;
    if (error is GitReviewDiffFailure) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }

  // ---------------------------------------------------------------- loading

  Future<void> _loadFirstPage() async {
    if (!mounted) return;
    final root = _root;
    if (root.isEmpty) {
      if (mounted) setState(() => _hasMore = false);
      return;
    }
    final gen = ++_generation;
    setState(() {
      _loadingPage = true;
      _loadingMore = false;
      _historyError = null;
      _moreError = null;
    });
    try {
      final graphSource = _graphSource;
      List<GitReviewGraphCommit>? graphPage;
      final List<GitReviewCommit> page;
      if (graphSource != null) {
        graphPage = await graphSource.historyGraph(
          root,
          skip: 0,
          limit: _pageSize,
        );
        page = [for (final entry in graphPage) entry.commit];
      } else {
        page = await _source.history(root, skip: 0, limit: _pageSize);
      }
      if (!mounted || !_stillCurrent(root, gen)) return;
      _cache.invalidateAll();
      _commitFilesCache.clear();
      setState(() {
        _graphCommits.clear();
        if (graphPage != null) _graphCommits.addAll(graphPage);
        _commits
          ..clear()
          ..addAll(page);
        _hasMore = page.length >= _pageSize;
        _loadingPage = false;
        if (_selectedSha != null &&
            !_commits.any((c) => c.sha == _selectedSha)) {
          _selectedSha = null;
          _commitFiles = null;
          _selectedCommitPath = null;
        }
        _rebuildGraph();
      });
    } catch (e) {
      if (!mounted || !_stillCurrent(root, gen)) return;
      setState(() {
        _historyError = _describe(e);
        _loadingPage = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (!mounted || _loadingPage || _loadingMore || !_hasMore) return;
    final root = _root;
    if (root.isEmpty) return;
    final gen = _generation;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final graphSource = _graphSource;
      List<GitReviewGraphCommit>? graphPage;
      final List<GitReviewCommit> page;
      if (graphSource != null) {
        graphPage = await graphSource.historyGraph(
          root,
          skip: _commits.length,
          limit: _pageSize,
        );
        page = [for (final entry in graphPage) entry.commit];
      } else {
        page = await _source.history(
          root,
          skip: _commits.length,
          limit: _pageSize,
        );
      }
      if (!mounted || !_stillCurrent(root, gen)) return;
      setState(() {
        // Guards against duplicates when git history rewrote between pages.
        if (graphPage != null) {
          for (final entry in graphPage) {
            if (_commits.any((c) => c.sha == entry.sha)) continue;
            _commits.add(entry.commit);
            _graphCommits.add(entry);
          }
        } else {
          for (final commit in page) {
            if (!_commits.any((c) => c.sha == commit.sha)) _commits.add(commit);
          }
        }
        _hasMore = page.length >= _pageSize;
        _loadingMore = false;
        _rebuildGraph();
      });
    } catch (e) {
      if (!mounted || !_stillCurrent(root, gen)) return;
      setState(() {
        _moreError = _describe(e);
        _loadingMore = false;
      });
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 160) {
      unawaited(_loadMore());
    }
  }

  void _selectCommit(GitReviewCommit commit) {
    if (_selectedSha == commit.sha) return;
    final cached = _commitFilesCache[commit.sha];
    setState(() {
      _selectedSha = commit.sha;
      _selectedCommitPath = null;
      _commitFilesError = null;
      _loadingCommitFiles = false;
      if (cached != null) {
        _commitFiles = cached;
        _selectedCommitPath = cached.isEmpty ? null : cached.first.path;
      } else {
        _commitFiles = null;
      }
    });
    if (cached == null) unawaited(_loadCommitFiles(commit.sha));
  }

  Future<void> _loadCommitFiles(String sha) async {
    final root = _root;
    setState(() {
      _loadingCommitFiles = true;
      _commitFilesError = null;
    });
    try {
      final files = await _source.changes(root, revision: sha);
      if (!mounted || root != _cubit.state.repoRoot) return;
      _commitFilesCache[sha] = files;
      if (_selectedSha != sha) return;
      setState(() {
        _commitFiles = files;
        _loadingCommitFiles = false;
        if (_selectedCommitPath == null && files.isNotEmpty) {
          _selectedCommitPath = files.first.path;
        }
      });
    } catch (e) {
      if (!mounted || _selectedSha != sha) return;
      setState(() {
        _commitFilesError = _describe(e);
        _loadingCommitFiles = false;
      });
    }
  }

  void _applyBaseCandidates(GitState state) {
    if (widget.history) return;
    final options = _baseOptionsFor(state);
    var changed = !_sameList(options, _baseOptions);
    var startLoad = false;
    if (changed) _baseOptions = options;
    if (_base == null) {
      final picked = _pickDefaultBase(state);
      if (picked != null) {
        _base = picked;
        changed = true;
        startLoad = true;
      }
    }
    if (changed && mounted) setState(() {});
    if (startLoad) unawaited(_loadComparison());
  }

  Future<void> _loadComparison() async {
    if (!mounted) return;
    final base = _base;
    final root = _root;
    if (base == null || root.isEmpty) return;
    final gen = ++_generation;
    _cache.invalidateAll();
    setState(() {
      _loadingCompare = true;
      _compareError = null;
      _comparison = null;
      _selectedComparePath = null;
    });
    try {
      final comparison = await _source.compare(root, base: base);
      if (!mounted || !_stillCurrent(root, gen)) return;
      setState(() {
        _comparison = comparison;
        _loadingCompare = false;
      });
    } catch (e) {
      if (!mounted || !_stillCurrent(root, gen)) return;
      setState(() {
        _compareError = _describe(e);
        _loadingCompare = false;
      });
    }
  }

  void _selectBase(String base) {
    if (_base == base) return;
    setState(() => _base = base);
    unawaited(_loadComparison());
  }

  bool _stillCurrent(String root, int generation) =>
      generation == _generation && root == _cubit.state.repoRoot;

  void _onCubitState(GitState state) {
    final head = (state.status.branch, state.status.headOid);
    if (state.repoRoot != _root || head != _head) {
      _root = state.repoRoot;
      _head = head;
      _resetForRoot();
      return;
    }
    if (!widget.history) _applyBaseCandidates(state);
  }

  void _resetForRoot() {
    _generation++;
    _cache.invalidateAll();
    _commitFilesCache.clear();
    _commits.clear();
    _graphCommits.clear();
    _graphRows = const [];
    _graphRefs = const {};
    _graphLaneCount = 0;
    _historyError = null;
    _moreError = null;
    _hasMore = true;
    _loadingPage = false;
    _loadingMore = false;
    _selectedSha = null;
    _commitFiles = null;
    _commitFilesError = null;
    _loadingCommitFiles = false;
    _selectedCommitPath = null;
    _base = null;
    _baseOptions = const [];
    _comparison = null;
    _compareError = null;
    _loadingCompare = false;
    _selectedComparePath = null;
    if (mounted) setState(() {});
    if (widget.history) {
      unawaited(_loadFirstPage());
    } else {
      _primeBranches();
    }
  }

  // ------------------------------------------------------------- diff loads

  Future<String> _loadCommitDiff(String sha, String path) async {
    final root = _root;
    final text = await _source.commitDiff(root, revision: sha, path: path);
    if (root != _cubit.state.repoRoot) {
      throw GitReviewDiffFailure(_strings.scmReviewDiffLoadFailed);
    }
    return text;
  }

  Future<String> _loadCompareDiff(String base, String path) async {
    final root = _root;
    final text = await _source.compareDiff(root, base: base, path: path);
    if (root != _cubit.state.repoRoot) {
      throw GitReviewDiffFailure(_strings.scmReviewDiffLoadFailed);
    }
    return text;
  }

  // ------------------------------------------------------------------- base

  static List<String> _baseOptionsFor(GitState state) {
    final out = <String>[];
    void add(String? name) {
      if (name == null) return;
      final trimmed = name.trim();
      if (trimmed.isEmpty || out.contains(trimmed)) return;
      out.add(trimmed);
    }

    add(state.status.upstream);
    for (final branch in state.branches) {
      add(branch);
    }
    return out;
  }

  static String? _pickDefaultBase(GitState state) {
    final branches = state.branches
        .map((b) => b.trim())
        .where((b) => b != state.status.branch)
        .toList();
    for (final preferred in const ['main', 'master']) {
      if (branches.contains(preferred)) return preferred;
    }
    final upstream = state.status.upstream?.trim();
    if (upstream != null && upstream.isNotEmpty) return upstream;
    for (final branch in branches) {
      final short = branch.contains('/')
          ? branch.substring(branch.lastIndexOf('/') + 1)
          : branch;
      if (short == 'main' || short == 'master') return branch;
    }
    final current = state.status.branch;
    for (final branch in branches) {
      if (branch != current) return branch;
    }
    return null;
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    _strings = context.l10n;
    return BlocConsumer<GitCubit, GitState>(
      bloc: _cubit,
      listener: (context, state) => _onCubitState(state),
      builder: (context, state) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildToolbar(context, state),
                const Divider(height: 1),
                Expanded(child: _buildBody(context)),
              ],
            );
            if (constraints.hasBoundedHeight) return content;
            // Unbounded parent (e.g. inside a scroll view): pin a sane height.
            return SizedBox(height: 360, child: content);
          },
        );
      },
    );
  }

  void _clearDetail() => setState(() {
    _selectedSha = null;
    _selectedComparePath = null;
    _selectedCommitPath = null;
  });

  void _showCompareFile(String path) =>
      setState(() => _selectedComparePath = path);
  void _showCommitFile(String path) =>
      setState(() => _selectedCommitPath = path);

  static String _shortSha(String sha) =>
      sha.length > 8 ? sha.substring(0, 8) : sha;

  static String _formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
