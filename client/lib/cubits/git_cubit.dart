import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/git_blame.dart';
import '../models/git_status.dart';
import '../services/git/git_changes_visible_rows.dart';
import '../services/git/git_service.dart';
import '../services/git/git_write_scope.dart';

export '../services/git/git_changes_visible_rows.dart'
    show GitChangesTreeViewData, GitChangesVisibleRow;

class GitState extends Equatable {
  const GitState({
    this.repoRoot = '',
    this.gitAvailable = true,
    this.isLoading = false,
    this.busy = false,
    this.status = GitRepoStatus.notARepository,
    this.commitMessage = '',
    this.branches = const [],
    this.errorMessage,
    this.expandedFolderPaths = const {},
    this.changesTreeView = const GitChangesTreeViewData(
      stagedRows: [],
      unstagedRows: [],
    ),
  });

  final String repoRoot;
  final bool gitAvailable;
  final bool isLoading;

  /// True while a mutating op (stage/commit/push/…) is running.
  final bool busy;
  final GitRepoStatus status;
  final String commitMessage;
  final List<String> branches;
  final String? errorMessage;
  final Set<String> expandedFolderPaths;

  /// Flattened staged/unstaged rows for the changes tree (recomputed in cubit).
  final GitChangesTreeViewData changesTreeView;

  bool get isRepository => status.isRepository;

  /// True when every folder in the changes tree is expanded.
  bool get allChangeFoldersExpanded {
    final all = gitChangesAllFolderPaths([
      ...status.staged,
      ...status.unstaged,
    ]);
    return all.isNotEmpty && all.every(expandedFolderPaths.contains);
  }

  GitState copyWith({
    String? repoRoot,
    bool? gitAvailable,
    bool? isLoading,
    bool? busy,
    GitRepoStatus? status,
    String? commitMessage,
    List<String>? branches,
    String? errorMessage,
    Set<String>? expandedFolderPaths,
    GitChangesTreeViewData? changesTreeView,
    bool clearError = false,
  }) {
    return GitState(
      repoRoot: repoRoot ?? this.repoRoot,
      gitAvailable: gitAvailable ?? this.gitAvailable,
      isLoading: isLoading ?? this.isLoading,
      busy: busy ?? this.busy,
      status: status ?? this.status,
      commitMessage: commitMessage ?? this.commitMessage,
      branches: branches ?? this.branches,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      expandedFolderPaths: expandedFolderPaths ?? this.expandedFolderPaths,
      changesTreeView: changesTreeView ?? this.changesTreeView,
    );
  }

  @override
  List<Object?> get props => [
    repoRoot,
    gitAvailable,
    isLoading,
    busy,
    status,
    commitMessage,
    branches,
    errorMessage,
    expandedFolderPaths,
    changesTreeView,
  ];
}

/// Drives the source control panel for a single repository root.
///
/// The root tracks the active session cwd (see `RightToolsPanel`); mutating
/// operations refresh status on success and surface failures via
/// [GitState.errorMessage]. Runs git on the active storage backend (local,
/// WSL, or SSH).
class GitCubit extends Cubit<GitState> {
  GitCubit({required GitService service})
    : _service = service,
      super(const GitState());

  final GitService _service;
  GitService get service => _service;
  static const staleStatus = 'git.statusChanged';
  int _rootGeneration = 0;

  /// Seeds [GitState.expandedFolderPaths] once after the first status load.
  bool _treeExpansionInitialized = false;

  @visibleForTesting
  void debugSetState(GitState next) => _publish(next, recomputeRows: false);

  void _publish(GitState next, {bool recomputeRows = true}) {
    var published = next;
    if (recomputeRows) {
      published = next.copyWith(
        changesTreeView: visibleGitChangesTreeViewData(
          staged: next.status.staged,
          unstaged: next.status.unstaged,
          expandedFolderPaths: next.expandedFolderPaths,
        ),
      );
    }
    if (published == state || isClosed) return;
    emit(published);
  }

  Future<void> setRepoRoot(String path) async {
    if (path == state.repoRoot) return;
    _rootGeneration++;
    _blameCache.clear();
    _treeExpansionInitialized = false;
    _branchesLoaded = false;
    _branchesInFlight = null;
    _publish(
      state.copyWith(
        repoRoot: path,
        status: GitRepoStatus.notARepository,
        busy: false,
        commitMessage: '',
        branches: const [],
        expandedFolderPaths: const {},
        changesTreeView: const GitChangesTreeViewData(
          stagedRows: [],
          unstagedRows: [],
        ),
        clearError: true,
      ),
      recomputeRows: false,
    );
    await refresh();
  }

  /// True while a `_runRefresh` chain is executing; a second [refresh] call sets
  /// [_refreshQueued] so exactly one trailing run catches up afterward.
  bool _refreshInFlight = false;
  bool _refreshQueued = false;

  /// Branch list is loaded lazily (see [ensureBranches]); reset per repo root.
  bool _branchesLoaded = false;

  /// Shared in-flight branch load, so concurrent [ensureBranches] calls (rapid
  /// picker opens / branch mutations) reuse one `git branch` instead of racing.
  Future<void>? _branchesInFlight;

  /// Refreshes git status, coalescing concurrent calls: at most one subprocess
  /// chain runs at a time, with a single trailing run if calls arrived while it
  /// was busy. On large repos `git status` can outlast the poll interval, so
  /// this prevents process pile-ups (mirrors orca's coalesced poll runner).
  Future<void> refresh() async {
    if (_refreshInFlight) {
      _refreshQueued = true;
      return;
    }
    _refreshInFlight = true;
    try {
      await _runRefresh();
    } finally {
      _refreshInFlight = false;
      if (_refreshQueued) {
        _refreshQueued = false;
        await refresh();
      }
    }
  }

  Future<void> _runRefresh() async {
    final dir = state.repoRoot;
    if (dir.isEmpty) {
      _publish(state.copyWith(status: GitRepoStatus.notARepository));
      return;
    }
    // Only flag loading on the very first fetch for this root; background polls
    // refresh in place so a warm panel never flashes a spinner.
    if (state.status == GitRepoStatus.notARepository &&
        !_treeExpansionInitialized) {
      _publish(state.copyWith(isLoading: true, clearError: true));
    } else if (state.errorMessage != null) {
      _publish(state.copyWith(clearError: true));
    }
    try {
      if (!await _service.isAvailable) {
        if (isClosed || state.repoRoot != dir) return;
        _publish(
          state.copyWith(
            gitAvailable: false,
            isLoading: false,
            status: GitRepoStatus.notARepository,
          ),
        );
        return;
      }
      final status = await _service.status(dir);
      if (isClosed || state.repoRoot != dir) return;
      if (status.headOid != state.status.headOid) _blameCache.clear();
      var expanded = state.expandedFolderPaths;
      if (!_treeExpansionInitialized) {
        expanded = gitChangesDefaultExpandedFolders([
          ...status.staged,
          ...status.unstaged,
        ]);
        _treeExpansionInitialized = true;
      }
      final next = state.copyWith(
        gitAvailable: true,
        isLoading: false,
        status: status,
        expandedFolderPaths: expanded,
      );
      if (next.status == state.status &&
          next.expandedFolderPaths == state.expandedFolderPaths &&
          next.isLoading == state.isLoading &&
          next.gitAvailable == state.gitAvailable &&
          next.errorMessage == state.errorMessage) {
        return;
      }
      _publish(next);
    } on GitException catch (e) {
      if (isClosed || state.repoRoot != dir) return;
      _publish(state.copyWith(isLoading: false, errorMessage: e.message));
    }
  }

  /// Lazily loads the branch list for the current repo (first call only, unless
  /// [force]). Called when the branch picker opens — the header only needs
  /// [GitRepoStatus.branch], which already comes from `refresh`. Concurrent
  /// calls share one in-flight load.
  Future<void> ensureBranches({bool force = false}) {
    final dir = state.repoRoot;
    if (dir.isEmpty || !state.status.isRepository) {
      return Future<void>.value();
    }
    if (_branchesLoaded && !force) return Future<void>.value();
    return _branchesInFlight ??= _loadBranches(dir)
        .whenComplete(() => _branchesInFlight = null);
  }

  Future<void> _loadBranches(String dir) async {
    try {
      final branches = await _service.branches(dir);
      if (isClosed || state.repoRoot != dir) return;
      _branchesLoaded = true;
      _publish(state.copyWith(branches: branches));
    } on GitException catch (e) {
      if (isClosed || state.repoRoot != dir) return;
      _publish(state.copyWith(errorMessage: e.message));
    }
  }

  void setCommitMessage(String message) {
    if (message == state.commitMessage) return;
    _publish(state.copyWith(commitMessage: message), recomputeRows: false);
  }

  void toggleFolderExpanded(String folderPath) {
    final next = Set<String>.from(state.expandedFolderPaths);
    if (next.contains(folderPath)) {
      next.remove(folderPath);
    } else {
      next.add(folderPath);
    }
    _publish(state.copyWith(expandedFolderPaths: next));
  }

  void expandAllFolders() {
    final all = gitChangesAllFolderPaths([
      ...state.status.staged,
      ...state.status.unstaged,
    ]);
    if (all.isEmpty) return;
    _publish(state.copyWith(expandedFolderPaths: all));
  }

  void collapseAllFolders() {
    _publish(state.copyWith(expandedFolderPaths: const {}));
  }

  void toggleExpandAllFolders() {
    if (state.allChangeFoldersExpanded) {
      collapseAllFolders();
    } else {
      expandAllFolders();
    }
  }

  Future<void> stage(GitFileChange change) => stageFiles([change]);
  Future<void> unstage(GitFileChange change) => unstageFiles([change]);

  Future<void> stageFiles(List<GitFileChange> changes) =>
      _changeIndex(changes, stage: true);
  Future<void> unstageFiles(List<GitFileChange> changes) =>
      _changeIndex(changes, stage: false);

  Future<void> _changeIndex(
    List<GitFileChange> changes, {
    required bool stage,
  }) async {
    if (changes.isEmpty) return;
    final area = (stage ? state.status.unstaged : state.status.staged).toSet();
    if (changes.any(
      (c) => !area.contains(c) || c.kind == GitChangeKind.conflicted,
    ))
      return;
    final paths = <String>{
      for (final c in changes) ...[
        if (c.kind == GitChangeKind.renamed && c.originalPath != null)
          gitLiteralPath(c.originalPath!),
        gitLiteralPath(c.path),
      ],
    }.toList();
    await _mutate(
      () => stage
          ? _service.stage(state.repoRoot, paths)
          : _service.unstage(state.repoRoot, paths),
    );
  }

  Future<void> stageFolder(String folderPath) => _mutate(
    () => _service.stage(state.repoRoot, [gitLiteralPath(folderPath)]),
  );

  Future<void> unstageFolder(String folderPath) => _mutate(
    () => _service.unstage(state.repoRoot, [gitLiteralPath(folderPath)]),
  );

  Future<void> stageAll() async {
    if (!state.status.hasConflicts)
      await _mutate(() => _service.stageAll(state.repoRoot));
  }

  Future<void> unstageAll() =>
      _mutate(() => _service.unstageAll(state.repoRoot));

  Future<void> discard(GitFileChange change) =>
      _mutate(() => _service.discard(state.repoRoot, change));

  /// Commits staged changes. No-op (with an error message) when the message is
  /// blank or nothing is staged.
  Future<bool> commit() async {
    final message = state.commitMessage.trim();
    if (message.isEmpty ||
        state.status.staged.isEmpty ||
        state.status.hasConflicts) {
      return false;
    }
    final ok = await _mutate(() => _service.commit(state.repoRoot, message));
    if (ok && state.commitMessage.trim() == message) {
      _publish(state.copyWith(commitMessage: ''), recomputeRows: false);
    }
    return ok;
  }

  Future<void> push() => _mutate(() => _service.pushUpstream(state.repoRoot));

  Future<void> pull() => pullFastForward();
  Future<void> pullFastForward() =>
      _mutate(() => _service.pullFastForward(state.repoRoot));

  Future<void> publishBranch() async {
    final branch = state.status.branch;
    if (branch == null ||
        state.status.upstream != null ||
        state.status.hasConflicts)
      return;
    await _mutate(() => _service.publishBranch(state.repoRoot, branch));
  }

  Future<void> checkoutBranch(String name) async {
    if (await _mutate(() => _service.checkout(state.repoRoot, name))) {
      await ensureBranches(force: true);
    }
  }

  Future<void> createBranch(String name) async {
    if (await _mutate(
      () => _service.createBranch(state.repoRoot, name.trim()),
    )) {
      await ensureBranches(force: true);
    }
  }

  Future<String?> diff(
    GitFileChange change, {
    bool ignoreWhitespace = false,
    bool fullContext = false,
  }) async {
    try {
      return await _service.diff(
        state.repoRoot,
        change,
        ignoreWhitespace: ignoreWhitespace,
        fullContext: fullContext,
      );
    } on GitException catch (e) {
      _publish(state.copyWith(errorMessage: e.message), recomputeRows: false);
      return null;
    }
  }

  /// Working tree vs HEAD for [relativePath]. When the path is untracked in
  /// the current status snapshot, uses `--no-index` like [diff] for untracked.
  Future<String?> diffAgainstHead(
    String relativePath, {
    bool ignoreWhitespace = false,
    bool fullContext = false,
  }) async {
    try {
      final untracked = state.status.unstaged.any(
        (c) => c.path == relativePath && c.kind == GitChangeKind.untracked,
      );
      return await _service.diffAgainstHead(
        state.repoRoot,
        relativePath,
        ignoreWhitespace: ignoreWhitespace,
        fullContext: fullContext,
        untracked: untracked,
      );
    } on GitException catch (e) {
      _publish(state.copyWith(errorMessage: e.message), recomputeRows: false);
      return null;
    }
  }

  /// In-memory blame cache, keyed by repo-relative path. Blame of a whole
  /// file is one subprocess and O(lines) output, so the editor's blame bar
  /// re-reads from here on every caret move. Never invalidated eagerly;
  /// the caller drops it when the buffer turns dirty.
  final _blameCache = <String, List<GitBlameEntry>>{};

  /// Full-file blame for [relativePath] (HEAD content), cached. Returns an
  /// empty list when the file has no blame (unborn HEAD / untracked path).
  /// Unlike [diff], blame failures are silent: the bar shows a hint, not an
  /// error banner.
  Future<List<GitBlameEntry>> serviceBlame(String relativePath) async {
    final cached = _blameCache[relativePath];
    if (cached != null) return cached;
    final entries =
        await _service.blameFile(state.repoRoot, relativePath) ??
        const <GitBlameEntry>[];
    _blameCache[relativePath] = entries;
    return entries;
  }

  /// Runs [action], then refreshes. Returns false (and sets an error) on
  /// failure. Guards against re-entrancy via [GitState.busy].
  Future<bool> _mutate(Future<void> Function() action) async {
    if (isClosed || state.busy || !state.isRepository) return false;
    final root = state.repoRoot;
    final generation = _rootGeneration;
    final expected = state.status;
    bool current() => !isClosed && generation == _rootGeneration;
    _publish(
      state.copyWith(busy: true, clearError: true),
      recomputeRows: false,
    );
    try {
      await _service.withWriteLock(root, () async {
        if (!current()) return;
        final actual = await _service.status(root);
        if (!current()) return;
        if (actual != expected) throw GitException(staleStatus);
        await action();
      });
      if (!current()) return false;
      await refresh();
      return current();
    } on Object catch (e) {
      if (!current()) return false;
      if (e is GitException && e.message == staleStatus) await refresh();
      if (current())
        _publish(
          state.copyWith(
            errorMessage: e is GitException ? e.message : e.toString(),
          ),
          recomputeRows: false,
        );
      return false;
    } finally {
      if (current())
        _publish(state.copyWith(busy: false), recomputeRows: false);
    }
  }
}
