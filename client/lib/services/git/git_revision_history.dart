import 'dart:math' as math;

import 'git_review_parsers.dart' show isFullGitSha;
import 'git_service.dart';

enum GitRevisionError implements Exception {
  invalid,
  merge,
  stale,
  blocked,
  failed,
  refresh,
}

String revisionSha(String value) {
  if (!isFullGitSha(value) || (value.length != 40 && value.length != 64)) {
    throw GitRevisionError.invalid;
  }
  return value.toLowerCase();
}

class GitRevisionCommit {
  GitRevisionCommit._(
    this.sha,
    this.author,
    this.date,
    this.subject,
    this.merge,
  );

  final String sha;
  final String author;
  final String date;
  final String subject;
  final bool merge;
  final _branches = <String>{};
  String get branches => _branches.join(', ');
  String get shortSha => sha.substring(0, 12);

  bool matches(String query) {
    final term = query.trim().toLowerCase();
    return term.isEmpty ||
        [
          sha,
          subject,
          author,
          date,
          ..._branches,
        ].any((text) => text.toLowerCase().contains(term));
  }
}

/// Walk each unique local tip separately. A global --branches limit can hide
/// every commit on a quiet branch when another branch is very active.
class GitRevisionHistory {
  GitRevisionHistory(this.git, this.root, this.active);

  final GitService git;
  final String root;
  final bool Function() active;

  Future<String> _read(List<String> args) async {
    if (!active() || root.isEmpty) throw GitRevisionError.stale;
    final result = await git.runner.runInDirectory(root, [
      '--no-replace-objects',
      ...args,
    ]);
    if (!active()) throw GitRevisionError.stale;
    if (result.exitCode != 0) throw GitRevisionError.failed;
    return result.stdout;
  }

  Future<List<GitRevisionCommit>> _log(String tip, int count) async {
    final sha = revisionSha(tip);
    final text = await _read([
      'log',
      '--no-show-signature',
      '--no-notes',
      '--no-decorate',
      '-z',
      '--format=%H%x00%P%x00%an%x00%as%x00%s',
      '--max-count=$count',
      sha,
      '--',
    ]);
    final fields = text.split('\x00');
    if (fields.last.isEmpty) fields.removeLast();
    if (fields.isEmpty || fields.length % 5 != 0 || fields.first != sha) {
      throw GitRevisionError.invalid;
    }
    return [
      for (var i = 0; i < fields.length; i += 5)
        GitRevisionCommit._(
          revisionSha(fields[i]),
          fields[i + 2],
          fields[i + 3],
          fields[i + 4],
          fields[i + 1].contains(' '),
        ),
    ];
  }

  Future<GitRevisionCommit> lookup(String sha) async =>
      (await _log(sha, 1)).single;

  Future<List<GitRevisionCommit>> recent(String head) async {
    final refs = await _read(const [
      'for-each-ref',
      '--sort=-committerdate',
      '--format=%(objectname)%00%(refname:lstrip=2)',
      'refs/heads/',
    ]);
    final tips = <String, List<String>>{revisionSha(head): []};
    for (final line in refs.split('\n')) {
      if (line.isEmpty) continue;
      final pair = line.trimRight().split('\x00');
      if (pair.length != 2) throw GitRevisionError.failed;
      (tips[revisionSha(pair.first)] ??= []).add(pair.last);
    }
    final ids = tips.keys.toList();
    final commits = <String, GitRevisionCommit>{};
    for (var start = 0; start < ids.length; start += 4) {
      final batch = ids.sublist(start, math.min(start + 4, ids.length));
      final logs = await Future.wait(batch.map((id) => _log(id, 30)));
      for (var i = 0; i < batch.length; i++) {
        for (final item in logs[i]) {
          final entry = commits.putIfAbsent(item.sha, () => item);
          entry._branches.addAll(tips[batch[i]]!);
        }
      }
    }
    return commits.values.toList(growable: false);
  }

  /// Check the real header as well as %P, which can omit parents at a shallow
  /// boundary. Never allow a merge through as a root commit.
  Future<void> verifySingleParent(String id) async {
    final sha = revisionSha(id);
    final raw = await _read(['cat-file', 'commit', sha]);
    final header = raw.split('\n\n').first.split('\n');
    if (!header.first.startsWith('tree ')) throw GitRevisionError.invalid;
    if (header.where((line) => line.startsWith('parent ')).length > 1) {
      throw GitRevisionError.merge;
    }
  }
}
