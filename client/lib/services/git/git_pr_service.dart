// GitHub pull-request management driven by the locally installed `gh` CLI.
//
// Read paths only call `gh pr list` / `gh pr view` / `gh pr diff` plus plain
// `git` queries through [GitService.runner]. Every write path:
//  * runs under [GitService.withWriteLock];
//  * re-reads the repository and requires the confirmed [GitPrSnapshot] token
//    (slug + branch/HEAD + pushed branches) to be unchanged, otherwise it
//    throws [GitPrStaleException] instead of acting on a stale intent;
//  * checks `active()` before and after the write so a closed dialog or a
//    session that switched repositories cannot leak a result;
//  * passes branch names / OIDs / titles as explicit argv elements (no shell),
//    pins the target with `--repo=owner/name`, and never forwards raw gh or
//    git stderr to the UI.

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../utils/logging/logger.dart';
import 'git_pr_gh_runner.dart';
import 'git_pr_models.dart';
import 'git_remote_service.dart' show isValidGitBranchName;
import 'git_service.dart';

export 'git_pr_gh_runner.dart'
    show
        GhCommandResult,
        GhCommandRunner,
        LocalGhCommandRunner,
        ghNonInteractiveEnvironment;
export 'git_pr_models.dart';

/// `gh` failed; carries only the step name and exit code (no raw output).
class GitPrCommandException implements Exception {
  const GitPrCommandException(this.step, this.exitCode);

  final String step;
  final int exitCode;

  @override
  String toString() => 'GitPrCommandException($step, $exitCode)';
}

final RegExp _oidPattern = RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$');
final RegExp _slugPattern = RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$');

const String _refFormat = '%(refname)%00%(objectname)%00%(upstream)';

const String _listFields =
    'number,title,headRefName,baseRefName,state,isDraft,headRefOid,'
    'author,url,updatedAt';

const String _detailFields =
    'number,title,body,state,isDraft,headRefName,baseRefName,headRefOid,'
    'author,url,reviewDecision,mergeable,additions,deletions,changedFiles';

class _GitPrLocalState {
  const _GitPrLocalState({
    required this.branches,
    this.currentBranch,
    this.headOid,
  });

  final List<GitPrPushedBranch> branches;
  final String? currentBranch;
  final String? headOid;
}

/// Runs pull-request operations against [service]'s runtime target.
class GitPrService {
  GitPrService(this.service, {GhCommandRunner? gh})
    : _gh = gh ?? LocalGhCommandRunner();

  final GitService service;
  final GhCommandRunner _gh;

  GitCommandRunner get _git => service.runner;

  /// True when a `gh` executable is available locally.
  Future<bool> ghAvailable() => _gh.isAvailable;

  /// Reads repository identity, local pushed branches and open pull requests.
  Future<GitPrSnapshot> load(String root) async {
    if (root.trim().isEmpty) {
      throw const GitPrValidationException(GitPrError.invalidRoot);
    }
    final state = await _readLocalState(root);
    if (!await _gh.isAvailable) {
      throw const GitPrValidationException(GitPrError.ghUnavailable);
    }
    final slug = await _readRepoSlug(root);
    if (slug == null) {
      throw const GitPrValidationException(GitPrError.noGithubRepo);
    }
    final pullRequests = await _readPullRequests(root, slug);
    return GitPrSnapshot(
      root: root,
      slug: slug,
      token: _tokenFor(slug, state),
      branches: List.unmodifiable(state.branches),
      pullRequests: List.unmodifiable(pullRequests),
      currentBranch: state.currentBranch,
      headOid: state.headOid,
    );
  }

  /// Loads one pull request's detail and unified diff (read only).
  Future<GitPrDetailView> loadDetail(
    String root,
    int number, {
    String? repository,
  }) async {
    if (root.trim().isEmpty) {
      throw const GitPrValidationException(GitPrError.invalidRoot);
    }
    if (number <= 0) {
      throw GitPrValidationException(GitPrError.invalidNumber, '$number');
    }
    final slug = repository ?? await _readRepoSlug(root);
    if (slug == null || !_slugPattern.hasMatch(slug))
      throw const GitPrStaleException();
    final detail = await _readDetail(root, number, slug);
    final diffResult = await _gh.run(root, [
      'pr',
      'diff',
      '$number',
      '--repo=$slug',
    ]);
    if (diffResult.exitCode != 0)
      throw GitPrCommandException('diff', diffResult.exitCode);
    await _verifyHead(root, number, detail.headRefOid, slug);
    return GitPrDetailView(detail: detail, diff: diffResult.stdout);
  }

  /// Creates a normal or draft pull request from a pushed head branch into a
  /// pushed [base] branch of the same repository.
  Future<GitPrSnapshot> createPullRequest(
    String root,
    GitPrSnapshot snapshot, {
    required String base,
    required String head,
    required String title,
    required String body,
    required bool draft,
    required bool Function() active,
  }) async {
    if (!isValidGitBranchName(base)) {
      throw GitPrValidationException(GitPrError.invalidBranch, base);
    }
    if (!isValidGitBranchName(head)) {
      throw GitPrValidationException(GitPrError.invalidBranch, head);
    }
    if (base == head) {
      throw GitPrValidationException(GitPrError.invalidBranch, head);
    }
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const GitPrValidationException(GitPrError.emptyTitle);
    }
    return _mutate(snapshot, root, active, (current) async {
      if (current.branchNamed(base) == null) {
        throw GitPrValidationException(GitPrError.notPushed, base);
      }
      final local = current.branchNamed(head);
      if (local == null) {
        throw GitPrValidationException(GitPrError.notPushed, head);
      }
      // A tracking ref can lag behind or point at a fork. Query the target
      // repository by name before authorizing a create with this exact head.
      final encoded = head.split('/').map(Uri.encodeComponent).join('/');
      final ref = await _requireJson(root, [
        'api',
        'repos/${current.slug}/git/ref/heads/$encoded',
      ], 'verify-branch');
      final object = ref['object'];
      if (object is! Map || object['sha'] != local.oid) {
        throw GitPrValidationException(GitPrError.notPushed, head);
      }
      if (!active()) throw const GitPrAbortedException();
      final result = await _gh.run(root, [
        'pr',
        'create',
        '--repo=${current.slug}',
        '--base=$base',
        '--head=$head',
        '--title=$trimmedTitle',
        '--body=$body',
        if (draft) '--draft',
      ]);
      if (result.exitCode != 0) {
        throw GitPrCommandException('create', result.exitCode);
      }
    });
  }

  /// Submits a review (comment, approve, request changes) on [number].
  ///
  /// [expectedHeadOid] is the head commit the user saw; when the PR moved in
  /// the meantime the review is rejected as stale.
  Future<GitPrSnapshot> submitReview(
    String root,
    GitPrSnapshot snapshot, {
    required int number,
    required GitPrReviewEvent event,
    required String body,
    String? expectedHeadOid,
    required bool Function() active,
  }) async {
    if (number <= 0) {
      throw GitPrValidationException(GitPrError.invalidNumber, '$number');
    }
    final text = body.trim();
    if (event != GitPrReviewEvent.approve && text.isEmpty) {
      throw const GitPrValidationException(GitPrError.emptyReviewBody);
    }
    return _mutate(snapshot, root, active, (current) async {
      await _verifyHead(root, number, expectedHeadOid, current.slug);
      if (!active()) throw const GitPrAbortedException();
      final flag = switch (event) {
        GitPrReviewEvent.comment => '--comment',
        GitPrReviewEvent.approve => '--approve',
        GitPrReviewEvent.requestChanges => '--request-changes',
      };
      final result = await _gh.run(root, [
        'pr',
        'review',
        '$number',
        '--repo=${current.slug}',
        flag,
        if (text.isNotEmpty) '--body=$text',
      ]);
      if (result.exitCode != 0) {
        throw GitPrCommandException('review', result.exitCode);
      }
    });
  }

  /// Merges [number] with [method], pinned to [headOid] via
  /// `--match-head-commit`. No `--admin` and no branch deletion.
  Future<GitPrSnapshot> mergePullRequest(
    String root,
    GitPrSnapshot snapshot, {
    required int number,
    required GitPrMergeMethod method,
    required String headOid,
    required bool Function() active,
  }) async {
    if (number <= 0) {
      throw GitPrValidationException(GitPrError.invalidNumber, '$number');
    }
    final oid = headOid.trim();
    if (!_oidPattern.hasMatch(oid)) {
      throw const GitPrValidationException(GitPrError.invalidHeadOid);
    }
    return _mutate(snapshot, root, active, (current) async {
      final freshHead = await _verifyHead(root, number, oid, current.slug);
      if (!active()) throw const GitPrAbortedException();
      if (freshHead != oid) throw const GitPrStaleException();
      final flag = switch (method) {
        GitPrMergeMethod.merge => '--merge',
        GitPrMergeMethod.squash => '--squash',
        GitPrMergeMethod.rebase => '--rebase',
      };
      final result = await _gh.run(root, [
        'pr',
        'merge',
        '$number',
        '--repo=${current.slug}',
        flag,
        '--match-head-commit=$oid',
      ]);
      if (result.exitCode != 0) {
        throw GitPrCommandException('merge', result.exitCode);
      }
    });
  }

  /// Runs [action] under the repository write lock after proving the confirmed
  /// [snapshot] is still current and the caller is still [active].
  Future<GitPrSnapshot> _mutate(
    GitPrSnapshot snapshot,
    String root,
    bool Function() active,
    Future<void> Function(GitPrSnapshot current) action,
  ) async {
    if (root.trim().isEmpty) {
      throw const GitPrValidationException(GitPrError.invalidRoot);
    }
    if (snapshot.root != root) throw const GitPrStaleException();
    return service.withWriteLock(root, () async {
      if (!active()) throw const GitPrAbortedException();
      final current = await load(root);
      if (!active()) throw const GitPrAbortedException();
      if (current.token != snapshot.token) throw const GitPrStaleException();
      await action(current);
      if (!active()) throw const GitPrAbortedException();
      final refreshed = await load(root);
      if (!active()) throw const GitPrAbortedException();
      return refreshed;
    });
  }

  /// Re-reads the live PR head commit and state; returns the current head OID.
  Future<String> _verifyHead(
    String root,
    int number,
    String? expectedHeadOid,
    String slug,
  ) async {
    final json = await _requireJson(root, [
      'pr',
      'view',
      '$number',
      '--json',
      'headRefOid,state,headRefName',
      '--repo=$slug',
    ], 'verify-head');
    final state = (json['state'] as String? ?? '').toUpperCase();
    if (state != 'OPEN') {
      throw const GitPrValidationException(GitPrError.prNotOpen);
    }
    final fresh = (json['headRefOid'] as String? ?? '').trim();
    if (!_oidPattern.hasMatch(fresh)) {
      throw const GitPrValidationException(GitPrError.invalidHeadOid);
    }
    final expected = (expectedHeadOid ?? '').trim();
    if (expected != fresh) {
      throw const GitPrStaleException();
    }
    return fresh;
  }

  Future<_GitPrLocalState> _readLocalState(String root) async {
    final probe = await _git.runInDirectory(root, [
      'rev-parse',
      '--is-inside-work-tree',
    ]);
    if (probe.exitCode != 0 || probe.stdout.trim() != 'true') {
      throw const GitPrValidationException(GitPrError.notRepository);
    }
    final headRef = await _git.runInDirectory(root, [
      'symbolic-ref',
      '--quiet',
      '--short',
      'HEAD',
    ]);
    final headName = headRef.stdout.trim();
    final currentBranch =
        headRef.exitCode == 0 && headName.isNotEmpty && headName != 'HEAD'
        ? headName
        : null;
    final headOidResult = await _git.runInDirectory(root, [
      'rev-parse',
      '--verify',
      '--quiet',
      'HEAD',
    ]);
    final headOid = headOidResult.exitCode == 0
        ? headOidResult.stdout.trim()
        : '';
    final refs = await _git.runInDirectory(root, [
      'for-each-ref',
      '--format=$_refFormat',
      'refs/heads',
    ]);
    if (refs.exitCode != 0) {
      throw const GitPrValidationException(GitPrError.notRepository);
    }
    final branches = <GitPrPushedBranch>[];
    for (final rawLine in const LineSplitter().convert(refs.stdout)) {
      final line = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;
      if (line.isEmpty) continue;
      final fields = line.split('\x00');
      if (fields.length < 3) continue;
      final refName = fields[0];
      final oid = fields[1];
      final upstream = fields[2];
      if (!refName.startsWith('refs/heads/')) continue;
      final name = refName.substring('refs/heads/'.length);
      // Only branches with an upstream count as "already pushed".
      if (name.isEmpty || upstream.isEmpty || oid.isEmpty) continue;
      branches.add(
        GitPrPushedBranch(name: name, oid: oid, upstreamRef: upstream),
      );
    }
    branches.sort((a, b) => a.name.compareTo(b.name));
    return _GitPrLocalState(
      branches: branches,
      currentBranch: currentBranch,
      headOid: headOid.isEmpty ? null : headOid,
    );
  }

  String _tokenFor(String slug, _GitPrLocalState state) {
    final payload = jsonEncode([
      slug,
      state.currentBranch,
      state.headOid,
      [
        for (final branch in state.branches)
          [branch.name, branch.oid, branch.upstreamRef],
      ],
    ]);
    return sha256.convert(utf8.encode(payload)).toString();
  }

  Future<String?> _readRepoSlug(String root) async {
    final result = await _gh.run(root, [
      'repo',
      'view',
      '--json',
      'nameWithOwner',
    ]);
    if (result.exitCode != 0) return null;
    final decoded = _decodeJson(result.stdout);
    final slug = (decoded?['nameWithOwner'] as String? ?? '').trim();
    if (!_slugPattern.hasMatch(slug)) return null;
    return slug;
  }

  Future<List<GitPrSummary>> _readPullRequests(String root, String slug) async {
    final result = await _gh.run(root, [
      'pr',
      'list',
      '--state',
      'open',
      '--limit',
      '50',
      '--json',
      _listFields,
      '--repo=$slug',
    ]);
    if (result.exitCode != 0) {
      throw GitPrCommandException('list', result.exitCode);
    }
    final decoded = _decodeAny(result.stdout);
    if (decoded is! List) return const <GitPrSummary>[];
    final items = <GitPrSummary>[];
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final number = _asInt(entry['number']);
      if (number <= 0) continue;
      items.add(
        GitPrSummary(
          number: number,
          title: (entry['title'] as String? ?? '').trim(),
          headRefName: (entry['headRefName'] as String? ?? '').trim(),
          baseRefName: (entry['baseRefName'] as String? ?? '').trim(),
          state: (entry['state'] as String? ?? '').trim(),
          isDraft: entry['isDraft'] == true,
          headRefOid: (entry['headRefOid'] as String? ?? '').trim(),
          author: _authorLogin(entry['author']),
          url: (entry['url'] as String? ?? '').trim(),
          updatedAt: (entry['updatedAt'] as String? ?? '').trim(),
        ),
      );
    }
    return items;
  }

  Future<GitPrDetail> _readDetail(String root, int number, String slug) async {
    final json = await _requireJson(root, [
      'pr',
      'view',
      '$number',
      '--json',
      _detailFields,
      '--repo=$slug',
    ], 'view');
    return GitPrDetail(
      number: _asInt(json['number']) > 0 ? _asInt(json['number']) : number,
      title: (json['title'] as String? ?? '').trim(),
      body: (json['body'] as String? ?? ''),
      state: (json['state'] as String? ?? '').trim(),
      isDraft: json['isDraft'] == true,
      headRefName: (json['headRefName'] as String? ?? '').trim(),
      baseRefName: (json['baseRefName'] as String? ?? '').trim(),
      headRefOid: (json['headRefOid'] as String? ?? '').trim(),
      author: _authorLogin(json['author']),
      url: (json['url'] as String? ?? '').trim(),
      reviewDecision: (json['reviewDecision'] as String? ?? '').trim(),
      mergeable: (json['mergeable'] as String? ?? '').trim(),
      additions: _asInt(json['additions']),
      deletions: _asInt(json['deletions']),
      changedFiles: _asInt(json['changedFiles']),
    );
  }

  Future<Map<String, dynamic>> _requireJson(
    String root,
    List<String> args,
    String step,
  ) async {
    final result = await _gh.run(root, args);
    if (result.exitCode != 0) {
      appLogger.d('[GitPr] $step exit ${result.exitCode}');
      throw GitPrCommandException(step, result.exitCode);
    }
    return _decodeJson(result.stdout) ?? const <String, dynamic>{};
  }

  static Map<String, dynamic>? _decodeJson(String raw) {
    final decoded = _decodeAny(raw);
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  static Object? _decodeAny(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  static String _authorLogin(Object? author) {
    if (author is Map) return (author['login'] as String? ?? '').trim();
    if (author is String) return author.trim();
    return '';
  }

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }
}
