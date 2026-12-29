// Remote-branch management for the source control panel.
//
// Everything here goes through [GitService.runner] and [GitService.withWriteLock]
// so it works unchanged on every runtime target (local, WSL, SSH) and never
// races the other git mutations of the same repository.
//
// Safety rules baked into this file:
//  * remote / branch names are validated and must exist in the freshly loaded
//    snapshot before they reach an argv element — no shell is ever involved;
//  * every mutating call re-reads the repository inside the write lock and
//    rejects a stale snapshot ([GitRemoteStaleException]) instead of applying an
//    operation the user did not confirm;
//  * `active()` is checked before and after the write, so a dialog that was
//    closed or a session that switched repositories while git ran cannot leak
//    results;
//  * nothing here removes refs or forces pushes: publishing is a plain
//    `git push --set-upstream`, so a diverged remote branch rejects the push
//    (git fails non-zero) instead of overwriting it;
//  * creating a tracking branch refuses an existing local name instead of
//    resetting or overwriting it.

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../utils/logging/logger.dart';
import 'git_service.dart';

/// Failure codes a caller can map to localized text. Git's own stderr keeps
/// travelling as [GitException].
enum GitRemoteError {
  invalidRoot,
  notRepository,
  invalidName,
  noSuchRemote,
  noSuchRemoteBranch,
  localBranchExists,
  noSuchLocalBranch,
  noUpstream,
  detachedHead,
}

/// Validation failure (bad name, missing ref, name clash). [detail] carries the
/// offending name for diagnostics, never a localized sentence.
class GitRemoteValidationException implements Exception {
  const GitRemoteValidationException(this.error, [this.detail]);

  final GitRemoteError error;
  final String? detail;

  @override
  String toString() =>
      'GitRemoteValidationException(${error.name}'
      '${detail == null ? '' : ': $detail'})';
}

/// The repository changed since the snapshot the user confirmed.
class GitRemoteStaleException implements Exception {
  const GitRemoteStaleException();

  @override
  String toString() => 'GitRemoteStaleException';
}

/// The caller went away (`active()` returned false) around the write.
class GitRemoteAbortedException implements Exception {
  const GitRemoteAbortedException();

  @override
  String toString() => 'GitRemoteAbortedException';
}

/// One configured remote (`git remote -v`).
class GitRemoteInfo {
  const GitRemoteInfo({required this.name, this.fetchUrl, this.pushUrl});

  final String name;
  final String? fetchUrl;
  final String? pushUrl;

  String? get url => fetchUrl ?? pushUrl;
}

/// One remote-tracking branch (`refs/remotes/<remote>/<name>`).
class GitRemoteBranch {
  const GitRemoteBranch({
    required this.remote,
    required this.name,
    required this.refName,
    required this.oid,
  });

  final String remote;

  /// Branch name inside the remote (`main`, `feature/x`).
  final String name;

  /// Full ref (`refs/remotes/origin/main`).
  final String refName;
  final String oid;

  /// `origin/main`.
  String get shortName => '$remote/$name';
}

/// One local branch together with its upstream configuration.
class GitLocalBranch {
  const GitLocalBranch({
    required this.name,
    required this.oid,
    this.upstreamRef,
    this.upstreamRemote,
    this.upstreamMerge,
  });

  final String name;
  final String oid;

  /// Raw `%(upstream)`, e.g. `refs/remotes/origin/main`.
  final String? upstreamRef;

  /// `%(upstream:remotename)`; `.` when tracking another local branch.
  final String? upstreamRemote;

  /// `%(upstream:remoteref)`, e.g. `refs/heads/main`.
  final String? upstreamMerge;

  bool get hasUpstream => upstreamRef != null && upstreamRef!.isNotEmpty;

  /// Short label of the upstream (`origin/main`), or null when unset.
  String? get upstreamShort {
    final ref = upstreamRef;
    if (ref == null || ref.isEmpty) return null;
    if (ref.startsWith('refs/remotes/')) {
      return ref.substring('refs/remotes/'.length);
    }
    if (ref.startsWith('refs/heads/')) {
      return ref.substring('refs/heads/'.length);
    }
    return ref;
  }

  /// True when this branch tracks [branch].
  bool tracks(GitRemoteBranch branch) =>
      upstreamRemote == branch.remote &&
      upstreamMerge == 'refs/heads/${branch.name}';

  /// True when this branch tracks [remote]'s branch of the same name.
  bool tracksSameNameOn(String remote) =>
      upstreamRemote == remote && upstreamMerge == 'refs/heads/$name';
}

/// Remote-tracking branches of a single remote, as shown in one group.
class GitRemoteGroup {
  const GitRemoteGroup({
    required this.remote,
    required this.info,
    required this.branches,
  });

  final String remote;
  final GitRemoteInfo? info;
  final List<GitRemoteBranch> branches;
}

/// Point-in-time view of a repository's remotes, remote-tracking branches and
/// local branches, plus a [token] fingerprint used to detect staleness.
class GitRemoteSnapshot {
  const GitRemoteSnapshot({
    required this.root,
    required this.token,
    this.headBranch,
    this.headOid,
    this.remotes = const [],
    this.remoteBranches = const [],
    this.localBranches = const [],
  });

  final String root;

  /// Fingerprint over HEAD and every local/remote ref; mutations compare it.
  final String token;

  /// Checked-out branch, or null for a detached HEAD.
  final String? headBranch;
  final String? headOid;
  final List<GitRemoteInfo> remotes;
  final List<GitRemoteBranch> remoteBranches;
  final List<GitLocalBranch> localBranches;

  bool get isDetached => headBranch == null;

  GitRemoteInfo? remoteInfo(String name) {
    for (final remote in remotes) {
      if (remote.name == name) return remote;
    }
    return null;
  }

  bool hasRemote(String name) => remoteInfo(name) != null;

  bool hasLocalBranch(String name) {
    for (final branch in localBranches) {
      if (branch.name == name) return true;
    }
    return false;
  }

  GitRemoteBranch? findRemoteBranch(String remote, String name) {
    for (final branch in remoteBranches) {
      if (branch.remote == remote && branch.name == name) return branch;
    }
    return null;
  }

  /// Remote groups (including remotes with no fetched branches) filtered by a
  /// case-insensitive [query] over remote names and branch names.
  List<GitRemoteGroup> groups({String query = ''}) => groupGitRemoteBranches(
    remotes: remotes,
    remoteBranches: remoteBranches,
    query: query,
  );

  /// Local branches filtered by the same case-insensitive [query].
  List<GitLocalBranch> localBranchesFor({String query = ''}) =>
      filterLocalBranches(localBranches, query: query);

  /// Remote branches filtered by [query], grouped form flattened.
  List<GitRemoteBranch> remoteBranchesFor({String query = ''}) => [
    for (final group in groups(query: query)) ...group.branches,
  ];
}

const String _refFormat =
    '%(refname)%00%(objectname)%00%(upstream)%00%(upstream:remotename)'
    '%00%(upstream:remoteref)%00%(symref)';

final RegExp _invalidBranchChars = RegExp(r'[\x00-\x20\x7f~^:?*\[\\]');
final RegExp _remoteNamePattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

/// True when [name] is a plain remote name that cannot be read as an option.
bool isValidGitRemoteName(String name) {
  if (name.isEmpty || name.length > 128) return false;
  if (!_remoteNamePattern.hasMatch(name)) return false;
  if (name.contains('..') || name.endsWith('.lock') || name.endsWith('.')) {
    return false;
  }
  return true;
}

/// True when [name] is a safe branch name (rejects option lookalikes, refspec
/// metacharacters, `..`, `@{`, control characters and `.lock` components).
bool isValidGitBranchName(String name) {
  if (name.isEmpty || name.length > 240) return false;
  if (name.startsWith('-') || name.startsWith('/') || name.endsWith('/')) {
    return false;
  }
  if (name == '@' || name.contains('..') || name.contains('//')) return false;
  if (name.contains('@{') || _invalidBranchChars.hasMatch(name)) return false;
  for (final part in name.split('/')) {
    if (part.isEmpty) return false;
    if (part.startsWith('.') || part.endsWith('.') || part.endsWith('.lock')) {
      return false;
    }
  }
  return true;
}

/// Groups [remoteBranches] by remote, keeping [remotes] declaration order.
///
/// With a non-empty [query] a group survives when the remote name matches (all
/// its branches are shown) or when at least one of its branches matches.
List<GitRemoteGroup> groupGitRemoteBranches({
  required List<GitRemoteInfo> remotes,
  required List<GitRemoteBranch> remoteBranches,
  String query = '',
}) {
  final needle = query.trim().toLowerCase();
  final byRemote = <String, List<GitRemoteBranch>>{};
  for (final branch in remoteBranches) {
    byRemote.putIfAbsent(branch.remote, () => []).add(branch);
  }
  final order = <String>[
    for (final remote in remotes) remote.name,
    for (final name in byRemote.keys)
      if (!remotes.any((remote) => remote.name == name)) name,
  ];
  final groups = <GitRemoteGroup>[];
  for (final name in order) {
    final info = _remoteInfoOrNull(remotes, name);
    final remoteMatches =
        needle.isNotEmpty && name.toLowerCase().contains(needle);
    var branches = byRemote[name] ?? const <GitRemoteBranch>[];
    if (needle.isNotEmpty && !remoteMatches) {
      branches = branches
          .where(
            (branch) =>
                branch.name.toLowerCase().contains(needle) ||
                branch.shortName.toLowerCase().contains(needle),
          )
          .toList();
      if (branches.isEmpty) continue;
    }
    final sorted = [...branches]..sort((a, b) => a.name.compareTo(b.name));
    groups.add(
      GitRemoteGroup(
        remote: name,
        info: info,
        branches: List.unmodifiable(sorted),
      ),
    );
  }
  return groups;
}

/// Filters [branches] by a case-insensitive [query] over branch and upstream
/// names; sorted by name.
List<GitLocalBranch> filterLocalBranches(
  List<GitLocalBranch> branches, {
  String query = '',
}) {
  final needle = query.trim().toLowerCase();
  final matched = branches.where((branch) {
    if (needle.isEmpty) return true;
    if (branch.name.toLowerCase().contains(needle)) return true;
    final upstream = branch.upstreamShort;
    return upstream != null && upstream.toLowerCase().contains(needle);
  }).toList()..sort((a, b) => a.name.compareTo(b.name));
  return matched;
}

GitRemoteInfo? _remoteInfoOrNull(List<GitRemoteInfo> remotes, String name) {
  for (final remote in remotes) {
    if (remote.name == name) return remote;
  }
  return null;
}

/// Runs remote-branch operations against [service]'s runtime target.
class GitRemoteService {
  GitRemoteService(this.service);

  final GitService service;

  GitCommandRunner get _runner => service.runner;

  /// Reads remotes, remote-tracking branches, local branches and HEAD.
  Future<GitRemoteSnapshot> load(String root) async {
    if (root.trim().isEmpty) {
      throw const GitRemoteValidationException(GitRemoteError.invalidRoot);
    }
    final probe = await _runner.runInDirectory(root, [
      'rev-parse',
      '--is-inside-work-tree',
    ]);
    if (probe.exitCode != 0 || probe.stdout.trim() != 'true') {
      throw const GitRemoteValidationException(GitRemoteError.notRepository);
    }
    final remotesOut = await _require(root, ['remote', '-v']);
    final refsOut = await _require(root, [
      'for-each-ref',
      '--format=$_refFormat',
      'refs/heads',
      'refs/remotes',
    ]);
    final headResult = await _runner.runInDirectory(root, [
      'symbolic-ref',
      '--quiet',
      '--short',
      'HEAD',
    ]);
    final headName = headResult.stdout.trim();
    final headBranch =
        headResult.exitCode == 0 && headName.isNotEmpty && headName != 'HEAD'
        ? headName
        : null;
    final headOidResult = await _runner.runInDirectory(root, [
      'rev-parse',
      '--verify',
      '--quiet',
      'HEAD',
    ]);
    final headOid = headOidResult.exitCode == 0
        ? headOidResult.stdout.trim()
        : null;
    return _parseSnapshot(
      root: root,
      remotesOut: remotesOut,
      refsOut: refsOut,
      headBranch: headBranch,
      headOid: headOid == null || headOid.isEmpty ? null : headOid,
    );
  }

  /// Updates remote-tracking branches of [remote]; local branches are untouched.
  Future<GitRemoteSnapshot> fetchRemote(
    String root,
    GitRemoteSnapshot snapshot, {
    required String remote,
    required bool Function() active,
  }) {
    return _mutate(snapshot, root, active, (current) async {
      _requireName(remote, isValidGitRemoteName(remote));
      if (!current.hasRemote(remote)) {
        throw GitRemoteValidationException(GitRemoteError.noSuchRemote, remote);
      }
      await _require(root, [
        'fetch',
        '--no-tags',
        '--recurse-submodules=no',
        '--',
        remote,
      ]);
    });
  }

  /// Creates local branch [localBranch] (defaults to [remoteBranch]) tracking
  /// [remote]/[remoteBranch] and switches to it. Refuses an existing name.
  Future<GitRemoteSnapshot> checkoutTracking(
    String root,
    GitRemoteSnapshot snapshot, {
    required String remote,
    required String remoteBranch,
    String? localBranch,
    required bool Function() active,
  }) {
    final local = (localBranch ?? '').trim().isEmpty
        ? remoteBranch
        : localBranch!.trim();
    return _mutate(snapshot, root, active, (current) async {
      _requireName(remote, isValidGitRemoteName(remote));
      _requireName(remoteBranch, isValidGitBranchName(remoteBranch));
      _requireName(local, isValidGitBranchName(local));
      if (!current.hasRemote(remote)) {
        throw GitRemoteValidationException(GitRemoteError.noSuchRemote, remote);
      }
      final target = current.findRemoteBranch(remote, remoteBranch);
      if (target == null) {
        throw GitRemoteValidationException(
          GitRemoteError.noSuchRemoteBranch,
          '$remote/$remoteBranch',
        );
      }
      if (current.hasLocalBranch(local)) {
        throw GitRemoteValidationException(
          GitRemoteError.localBranchExists,
          local,
        );
      }
      await _require(root, [
        'checkout',
        '--track',
        '-b',
        local,
        target.refName,
      ]);
    });
  }

  /// Points local branch [localBranch] at [remote]/[remoteBranch] as upstream.
  Future<GitRemoteSnapshot> setUpstream(
    String root,
    GitRemoteSnapshot snapshot, {
    required String localBranch,
    required String remote,
    required String remoteBranch,
    required bool Function() active,
  }) {
    return _mutate(snapshot, root, active, (current) async {
      _requireName(localBranch, isValidGitBranchName(localBranch));
      _requireName(remote, isValidGitRemoteName(remote));
      _requireName(remoteBranch, isValidGitBranchName(remoteBranch));
      if (!current.hasRemote(remote)) {
        throw GitRemoteValidationException(GitRemoteError.noSuchRemote, remote);
      }
      if (!current.hasLocalBranch(localBranch)) {
        throw GitRemoteValidationException(
          GitRemoteError.noSuchLocalBranch,
          localBranch,
        );
      }
      if (current.findRemoteBranch(remote, remoteBranch) == null) {
        throw GitRemoteValidationException(
          GitRemoteError.noSuchRemoteBranch,
          '$remote/$remoteBranch',
        );
      }
      await _require(root, [
        'branch',
        '--set-upstream-to=$remote/$remoteBranch',
        '--',
        localBranch,
      ]);
    });
  }

  /// Removes the upstream configuration of [localBranch].
  Future<GitRemoteSnapshot> unsetUpstream(
    String root,
    GitRemoteSnapshot snapshot, {
    required String localBranch,
    required bool Function() active,
  }) {
    return _mutate(snapshot, root, active, (current) async {
      _requireName(localBranch, isValidGitBranchName(localBranch));
      GitLocalBranch? branch;
      for (final candidate in current.localBranches) {
        if (candidate.name == localBranch) branch = candidate;
      }
      if (branch == null) {
        throw GitRemoteValidationException(
          GitRemoteError.noSuchLocalBranch,
          localBranch,
        );
      }
      if (!branch.hasUpstream) {
        throw GitRemoteValidationException(
          GitRemoteError.noUpstream,
          localBranch,
        );
      }
      await _require(root, ['branch', '--unset-upstream', '--', localBranch]);
    });
  }

  /// Publishes the checked-out branch to [remote] and sets its upstream.
  ///
  /// Never forced and never deletes: a diverged remote branch makes git exit
  /// non-zero and nothing changes.
  Future<GitRemoteSnapshot> publishCurrentBranch(
    String root,
    GitRemoteSnapshot snapshot, {
    required String remote,
    required bool Function() active,
  }) {
    return _mutate(snapshot, root, active, (current) async {
      _requireName(remote, isValidGitRemoteName(remote));
      if (!current.hasRemote(remote)) {
        throw GitRemoteValidationException(GitRemoteError.noSuchRemote, remote);
      }
      final branch = current.headBranch;
      if (branch == null || branch.isEmpty) {
        throw const GitRemoteValidationException(GitRemoteError.detachedHead);
      }
      _requireName(branch, isValidGitBranchName(branch));
      if (!current.hasLocalBranch(branch)) {
        throw GitRemoteValidationException(
          GitRemoteError.noSuchLocalBranch,
          branch,
        );
      }
      await _require(root, [
        'push',
        '--set-upstream',
        '--no-follow-tags',
        '--recurse-submodules=no',
        '--',
        remote,
        'refs/heads/$branch:refs/heads/$branch',
      ]);
    });
  }

  /// Runs [action] under the repository write lock after proving the confirmed
  /// [snapshot] is still current and the caller is still [active], then returns
  /// the post-operation snapshot.
  Future<GitRemoteSnapshot> _mutate(
    GitRemoteSnapshot snapshot,
    String root,
    bool Function() active,
    Future<void> Function(GitRemoteSnapshot current) action,
  ) async {
    if (root.trim().isEmpty) {
      throw const GitRemoteValidationException(GitRemoteError.invalidRoot);
    }
    if (snapshot.root != root) throw const GitRemoteStaleException();
    return service.withWriteLock(root, () async {
      if (!active()) throw const GitRemoteAbortedException();
      final current = await load(root);
      if (!active()) throw const GitRemoteAbortedException();
      if (current.token != snapshot.token) {
        throw const GitRemoteStaleException();
      }
      await action(current);
      if (!active()) throw const GitRemoteAbortedException();
      return load(root);
    });
  }

  void _requireName(String name, bool valid) {
    if (!valid) {
      throw GitRemoteValidationException(GitRemoteError.invalidName, name);
    }
  }

  Future<String> _require(String root, List<String> args) async {
    final result = await _runner.runInDirectory(root, args);
    if (result.exitCode != 0) {
      final err = result.stderr.trim();
      final out = result.stdout.trim();
      final detail = err.isEmpty ? out : err;
      appLogger.d('[GitRemote] ${args.first} exit ${result.exitCode}');
      throw GitException(detail.isEmpty ? 'git ${args.first} failed' : detail);
    }
    return result.stdout;
  }

  GitRemoteSnapshot _parseSnapshot({
    required String root,
    required String remotesOut,
    required String refsOut,
    required String? headBranch,
    required String? headOid,
  }) {
    final remotes = <GitRemoteInfo>[];
    final fetchUrls = <String, String>{};
    final pushUrls = <String, String>{};
    // `git remote -v` emits `<name>\t<url> (fetch)`; accept any whitespace
    // because transport runners may normalise tabs.
    final remoteLine = RegExp(r'^(\S+)\s+(.*?)\s+\((fetch|push)\)$');
    for (final raw in const LineSplitter().convert(remotesOut)) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final match = remoteLine.firstMatch(line);
      if (match == null) continue;
      final name = match.group(1)!;
      final url = match.group(2)!;
      final isPush = match.group(3) == 'push';
      if (!remotes.any((remote) => remote.name == name)) {
        remotes.add(GitRemoteInfo(name: name));
      }
      if (isPush) {
        pushUrls[name] = url;
      } else {
        fetchUrls[name] = url;
      }
    }
    final remotesWithUrls = [
      for (final remote in remotes)
        GitRemoteInfo(
          name: remote.name,
          fetchUrl: fetchUrls[remote.name],
          pushUrl: pushUrls[remote.name],
        ),
    ];

    final localBranches = <GitLocalBranch>[];
    final remoteBranches = <GitRemoteBranch>[];
    for (final rawLine in const LineSplitter().convert(refsOut)) {
      // Tolerate CRLF output from a remote transport.
      final raw = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;
      if (raw.isEmpty) continue;
      final fields = raw.split('\x00');
      if (fields.length < 6) continue;
      final refName = fields[0];
      final oid = fields[1];
      final upstream = fields[2];
      final upstreamRemote = fields[3];
      final upstreamMerge = fields[4];
      final symref = fields[5];
      if (refName.startsWith('refs/heads/')) {
        final name = refName.substring('refs/heads/'.length);
        if (name.isEmpty) continue;
        localBranches.add(
          GitLocalBranch(
            name: name,
            oid: oid,
            upstreamRef: upstream.isEmpty ? null : upstream,
            upstreamRemote: upstreamRemote.isEmpty ? null : upstreamRemote,
            upstreamMerge: upstreamMerge.isEmpty ? null : upstreamMerge,
          ),
        );
      } else if (refName.startsWith('refs/remotes/')) {
        // Symbolic refs (origin/HEAD) are pointers, not branches.
        if (symref.isNotEmpty) continue;
        if (refName.endsWith('/HEAD')) continue;
        final remote = _remoteForRef(remotesWithUrls, refName);
        if (remote == null) continue;
        final name = refName.substring('refs/remotes/${remote.name}/'.length);
        if (name.isEmpty) continue;
        remoteBranches.add(
          GitRemoteBranch(
            remote: remote.name,
            name: name,
            refName: refName,
            oid: oid,
          ),
        );
      }
    }

    return GitRemoteSnapshot(
      root: root,
      // A URL change can redirect a confirmed push even when every ref is unchanged.
      token: sha256
          .convert(
            utf8.encode(jsonEncode([remotesOut, refsOut, headBranch, headOid])),
          )
          .toString(),
      headBranch: headBranch,
      headOid: headOid,
      remotes: List.unmodifiable(remotesWithUrls),
      remoteBranches: List.unmodifiable(remoteBranches),
      localBranches: List.unmodifiable(localBranches),
    );
  }

  static GitRemoteInfo? _remoteForRef(
    List<GitRemoteInfo> remotes,
    String refName,
  ) {
    GitRemoteInfo? best;
    for (final remote in remotes) {
      if (!refName.startsWith('refs/remotes/${remote.name}/')) continue;
      if (best == null || remote.name.length > best.name.length) best = remote;
    }
    return best;
  }
}
