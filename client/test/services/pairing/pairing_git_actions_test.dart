import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_review_service.dart'
    show GitReviewCommit;
import 'package:teampilot/services/pairing/pairing_git_actions.dart';
import 'package:teampilot/services/pairing/pairing_git_actions_backend.dart';
import 'package:teampilot/services/pairing/pairing_git_actions_tickets.dart';

const String _rootA = '/work/app';
const String _rootB = '/work/other';
const String _shaA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _shaB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

GitFileChange _index(
  String path, {
  GitChangeKind kind = GitChangeKind.modified,
}) => GitFileChange(path: path, kind: kind, staged: true);

GitFileChange _work(
  String path, {
  GitChangeKind kind = GitChangeKind.modified,
}) => GitFileChange(path: path, kind: kind, staged: false);

/// Fake host git: records every command the phone's actions ask for, so tests
/// can assert exactly which repository, paths and revisions reached it.
class _FakeGit implements PairingGitBackend {
  String root = _rootA;
  GitRepoStatus repo = const GitRepoStatus(
    isRepository: true,
    branch: 'main',
    upstream: 'origin/main',
    ahead: 1,
  );
  String head = _shaA;
  String digest = 'index-1';
  String? state;
  Object? unreadable;
  String diff = '';
  List<GitReviewCommit> commits = const [];
  Map<String, List<GitFileChange>> filesByCommit = const {};
  List<String> calls = [];
  List<Map<String, Object?>> ops = [];
  List<Map<String, Object?>> diffQueries = [];
  List<String> revisionQueries = [];

  @override
  Future<GitRepoStatus> status(String root) async {
    calls.add('status:$root');
    return repo;
  }

  @override
  Future<String> headRevision(String root) async {
    if (unreadable != null) throw unreadable!;
    return head;
  }

  @override
  Future<String> stagedDigest(String root) async {
    if (unreadable != null) throw unreadable!;
    return digest;
  }

  @override
  Future<String?> operationState(String root) async {
    calls.add('operationState:$root');
    return state;
  }

  @override
  Future<String> diffFile(
    String root, {
    required String path,
    required bool staged,
    required bool untracked,
  }) async {
    diffQueries.add({
      'root': root,
      'path': path,
      'staged': staged,
      'untracked': untracked,
    });
    return diff;
  }

  @override
  Future<List<GitReviewCommit>> history(
    String root, {
    required int skip,
    required int limit,
  }) async {
    calls.add('history:${root}:$skip:$limit');
    return commits.skip(skip).take(limit).toList();
  }

  @override
  Future<List<GitFileChange>> commitFiles(
    String root, {
    required String revision,
  }) async {
    calls.add('commitFiles:$root:$revision');
    revisionQueries.add(revision);
    return filesByCommit[revision] ?? const [];
  }

  @override
  Future<String> commitDiff(
    String root, {
    required String revision,
    required String path,
  }) async {
    calls.add('commitDiff:$root:$revision:$path');
    return diff;
  }

  @override
  Future<T> withWriteLock<T>(String root, Future<T> Function() action) async {
    calls.add('lock:$root');
    return action();
  }

  @override
  Future<void> stage(String root, List<String> paths) async {
    ops.add({'op': 'stage', 'root': root, 'paths': paths});
  }

  @override
  Future<void> unstage(String root, List<String> paths) async {
    ops.add({'op': 'unstage', 'root': root, 'paths': paths});
  }

  @override
  Future<void> commit(String root, String message) async {
    ops.add({'op': 'commit', 'root': root, 'message': message});
  }

  @override
  Future<void> push(String root) async {
    ops.add({'op': 'push', 'root': root});
  }

  @override
  Future<void> pull(String root) async {
    ops.add({'op': 'pull', 'root': root});
  }
}

void main() {
  late _FakeGit git;
  late PairingScmTicketStore tickets;
  late DateTime now;

  setUp(() {
    git = _FakeGit();
    now = DateTime.utc(2024, 5, 1, 12);
    tickets = PairingScmTicketStore(now: () => now);
    // Two reviewed areas plus one untracked file, the shape the phone renders.
    git.repo = GitRepoStatus(
      isRepository: true,
      branch: 'main',
      upstream: 'origin/main',
      ahead: 1,
      staged: [
        _index('lib/a.dart'),
        _index('lib/gone.dart', kind: GitChangeKind.deleted),
      ],
      unstaged: [
        _work('lib/b.dart'),
        _work('new.txt', kind: GitChangeKind.untracked),
      ],
    );
  });

  PairingGitActions actions({
    String paneId = 'pane-a',
    bool Function()? valid,
  }) => PairingGitActions(
    backend: git,
    tickets: tickets,
    paneId: paneId,
    valid: valid ?? () => true,
  );

  Future<String> ticket(PairingGitActions scm, {String root = _rootA}) async =>
      (await scm.snapshot(root))['ticket']! as String;

  Future<Map<String, Object?>> write(
    PairingGitActions scm,
    String ticket,
    String op, {
    List<String>? paths,
    String? message,
    String root = _rootA,
  }) => scm.write({
    'ticket': ticket,
    'op': op,
    if (paths != null) 'paths': paths,
    if (message != null) 'message': message,
  }, root);

  test(
    'snapshot keeps the legacy fields and hands out a versioned ticket',
    () async {
      final scm = actions();
      final result = await scm.snapshot(_rootA);
      expect(result['repo'], isTrue);
      expect(result['branch'], 'main');
      expect(result['ahead'], 1);
      expect(result['behind'], 0);
      expect(result['more'], isFalse);
      expect(result['scmVersion'], pairingScmVersion);
      expect(
        result['ticket'],
        isA<String>().having((t) => t.length, 'length', 32),
      );
      expect(result['upstream'], 'origin/main');
      expect(result['conflicts'], isFalse);
      expect(result['stagedCount'], 2);
      expect(result['unstagedCount'], 2);
      final items = (result['items'] as List).cast<Map<String, Object?>>();
      expect(items, hasLength(4));
      expect(items.first, {'path': 'lib/a.dart', 'badge': 'M', 'staged': true});
      expect(items.last, {'path': 'new.txt', 'badge': '?', 'staged': false});
    },
  );

  test('snapshot reports conflicts and truncates oversized lists', () async {
    git.repo = GitRepoStatus(
      isRepository: true,
      branch: 'main',
      unstaged: [
        for (var i = 0; i < 520; i++) _work('f$i.txt'),
        _work('merge.txt', kind: GitChangeKind.conflicted),
      ],
    );
    final result = await actions().snapshot(_rootA);
    expect(result['conflicts'], isTrue);
    expect(result['more'], isTrue);
    expect((result['items'] as List), hasLength(scmMaxPaths));
    expect(result['unstagedCount'], 521);
  });

  test(
    'stage only accepts paths the ticket advertised and burns the ticket',
    () async {
      final scm = actions();
      final id = await ticket(scm);

      expect(await write(scm, id, 'stage', paths: ['lib/b.dart']), {
        'ok': true,
      });
      expect(git.ops.single['paths'], [':(literal)lib/b.dart']);
      expect(git.ops.single['root'], _rootA);

      // Single use: the same ticket cannot stage a second file, even though the
      // status (and therefore the fingerprint) would still match this fake.
      expect(await write(scm, id, 'stage', paths: ['new.txt']), {
        'ok': false,
        'error': 'stale',
      });
      expect(git.ops, hasLength(1));

      final next = await ticket(scm);
      expect(next, isNot(id));
      expect(await write(scm, next, 'unstage', paths: ['lib/a.dart']), {
        'ok': true,
      });
      expect(git.ops.last['op'], 'unstage');
      expect(git.ops.last['paths'], [':(literal)lib/a.dart']);
    },
  );

  test(
    'write refuses unshown, wrongly zoned, malformed and unlisted paths',
    () async {
      final scm = actions();
      final id = await ticket(scm);

      // Never displayed (inside or outside the repo, including a traversal).
      expect(await write(scm, id, 'stage', paths: ['lib/c.dart']), {
        'ok': false,
        'error': 'rejected',
      });
      expect(await write(scm, id, 'stage', paths: ['../../../etc/passwd']), {
        'ok': false,
        'error': 'rejected',
      });
      // Displayed, but in the other area.
      expect(await write(scm, id, 'stage', paths: ['lib/a.dart']), {
        'ok': false,
        'error': 'rejected',
      });
      expect(await write(scm, id, 'unstage', paths: ['lib/b.dart']), {
        'ok': false,
        'error': 'rejected',
      });
      // Argument injection through paths.
      expect(await write(scm, id, 'stage', paths: ['--exec=rm -rf /']), {
        'ok': false,
        'error': 'rejected',
      });
      expect(
        await write(scm, id, 'stage', paths: ['lib/b.dart\u0000--force']),
        {'ok': false, 'error': 'rejected'},
      );
      // Shape limits.
      expect(await write(scm, id, 'stage', paths: []), {
        'ok': false,
        'error': 'rejected',
      });
      expect(
        await write(scm, id, 'stage', paths: ['lib/b.dart', 'lib/b.dart', 'x']),
        {'ok': false, 'error': 'rejected'},
      );
      expect(
        await write(
          scm,
          id,
          'stage',
          paths: [for (var i = 0; i <= scmMaxPaths; i++) 'lib/b.dart'],
        ),
        {'ok': false, 'error': 'rejected'},
      );
      expect(
        await write(scm, id, 'stage', paths: ['lib/b.dart'], message: 'x'),
        {'ok': false, 'error': 'rejected'},
      );
      expect(await write(scm, id, 'push', paths: ['lib/b.dart']), {
        'ok': false,
        'error': 'rejected',
      });
      expect(await write(scm, id, 'rebase'), {
        'ok': false,
        'error': 'unsupported',
      });
      // Nothing reached git and the ticket is still usable for its own write.
      expect(git.ops, isEmpty);
      expect(git.calls.where((c) => c.startsWith('lock')), isEmpty);
      expect(await write(scm, id, 'stage', paths: ['lib/b.dart']), {
        'ok': true,
      });
    },
  );

  test('a ticket is bound to its pane, subscription and work tree', () async {
    final first = actions();
    final id = await ticket(first);

    // Same store, different pane (the phone switched panes / subscriptions).
    final otherPane = actions(paneId: 'pane-b');
    expect(await write(otherPane, id, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'stale',
    });
    expect(
      await otherPane.read('scmDiff', {
        'ticket': id,
        'path': 'lib/b.dart',
        'staged': false,
      }, _rootA),
      {'error': 'stale'},
    );

    // Same pane, another repository (串仓).
    final foreign = actions();
    expect(
      await write(foreign, id, 'stage', paths: ['lib/b.dart'], root: _rootB),
      {'ok': false, 'error': 'stale'},
    );
    expect(
      await foreign.read('scmDiff', {
        'ticket': id,
        'path': 'lib/b.dart',
        'staged': false,
      }, _rootB),
      {'error': 'stale'},
    );
    expect(git.ops, isEmpty);

    // A subscription that lost its pane answers stale instead of throwing.
    final dead = actions(valid: () => false);
    expect(
      await dead.read('scmDiff', {
        'ticket': id,
        'path': 'lib/b.dart',
        'staged': false,
      }, _rootA),
      {'error': 'stale'},
    );
    expect(await write(dead, id, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'stale',
    });
    await expectLater(dead.snapshot(_rootA), throwsStateError);
    expect(git.ops, isEmpty);
  });

  test('expired tickets and moved repositories both read as stale', () async {
    final scm = actions();
    final id = await ticket(scm);

    now = now.add(pairingScmTicketTtl + const Duration(seconds: 1));
    expect(await write(scm, id, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'stale',
    });
    expect(
      await scm.read('scmDiff', {
        'ticket': id,
        'path': 'lib/b.dart',
        'staged': false,
      }, _rootA),
      {'error': 'stale'},
    );
    expect(git.ops, isEmpty);

    final fresh = await ticket(scm);
    // The repository changed after the phone rendered the list.
    git.repo = GitRepoStatus(
      isRepository: true,
      branch: 'main',
      upstream: 'origin/main',
      ahead: 1,
      staged: [_index('lib/a.dart')],
      unstaged: [_work('lib/b.dart')],
    );
    expect(await write(scm, fresh, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'stale',
    });
    expect(git.ops, isEmpty);

    // Index content changed while the path list stayed identical.
    final third = await ticket(scm);
    git.digest = 'index-2';
    expect(await write(scm, third, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'stale',
    });
    expect(git.ops, isEmpty);
  });

  test('unverifiable index refuses every write', () async {
    git.unreadable = StateError('git exploded');
    final scm = actions();
    final id = await ticket(scm);
    git.unreadable = null;
    expect(await write(scm, id, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'stale',
    });
    expect(git.ops, isEmpty);
  });

  test(
    'commit publishes only the reviewed index and refuses special states',
    () async {
      final scm = actions();
      final id = await ticket(scm);

      expect(await write(scm, id, 'commit', message: '   '), {
        'ok': false,
        'error': 'rejected',
      });
      expect(
        await write(
          scm,
          id,
          'commit',
          message: 'x' * (scmMaxCommitMessage + 1),
        ),
        {'ok': false, 'error': 'rejected'},
      );
      expect(
        await write(scm, id, 'commit', message: 'fix', paths: ['lib/a.dart']),
        {'ok': false, 'error': 'rejected'},
      );
      expect(git.ops, isEmpty);

      // Conflict in the index blocks the commit.
      git.repo = GitRepoStatus(
        isRepository: true,
        branch: 'main',
        upstream: 'origin/main',
        staged: [_index('lib/a.dart')],
        unstaged: [_work('merge.txt', kind: GitChangeKind.conflicted)],
      );
      expect(await write(scm, id, 'commit', message: 'fix'), {
        'ok': false,
        'error': 'stale',
      }, reason: 'the reviewed snapshot no longer matches');

      final conflicted = await ticket(scm);
      // Even on a matching snapshot, unresolved conflicts are refused.
      git.repo = GitRepoStatus(
        isRepository: true,
        branch: 'main',
        upstream: 'origin/main',
        staged: [_index('lib/a.dart')],
        unstaged: [_work('merge.txt', kind: GitChangeKind.conflicted)],
      );
      expect(await write(scm, conflicted, 'commit', message: 'fix'), {
        'ok': false,
        'error': 'conflict',
      });
      expect(git.ops, isEmpty);

      // Nothing staged: nothing to publish.
      final clean = actions();
      git.repo = GitRepoStatus(
        isRepository: true,
        branch: 'main',
        upstream: 'origin/main',
        unstaged: [_work('lib/b.dart')],
      );
      final empty = await ticket(clean);
      expect(await write(clean, empty, 'commit', message: 'fix'), {
        'ok': false,
        'error': 'rejected',
      });

      // Merge in progress: refuse to commit on the phone.
      git.repo = GitRepoStatus(
        isRepository: true,
        branch: 'main',
        upstream: 'origin/main',
        staged: [_index('lib/a.dart')],
      );
      final merging = await ticket(clean);
      git.state = 'MERGE_HEAD';
      expect(await write(clean, merging, 'commit', message: 'fix'), {
        'ok': false,
        'error': 'rejected',
      });
      git.state = 'rebase-merge/onto';
      expect(await write(clean, merging, 'commit', message: 'fix'), {
        'ok': false,
        'error': 'rejected',
      });
      expect(git.ops, isEmpty);

      git.state = null;
      final ready = await ticket(clean);
      expect(await write(clean, ready, 'commit', message: '  fix typo \n'), {
        'ok': true,
      });
      expect(git.ops.single, {
        'op': 'commit',
        'root': _rootA,
        'message': 'fix typo',
      });
    },
  );

  test(
    'push and pull need an existing upstream and refuse mid-flight states',
    () async {
      git.ops.clear();
      git.repo = GitRepoStatus(isRepository: true, branch: 'main', ahead: 1);
      final scm = actions();
      final noUpstream = await ticket(scm);
      expect(await write(scm, noUpstream, 'push'), {
        'ok': false,
        'error': 'rejected',
      });
      expect(await write(scm, noUpstream, 'pull'), {
        'ok': false,
        'error': 'rejected',
      });
      expect(git.ops, isEmpty);

      // Detached HEAD has no branch to push or pull.
      git.repo = GitRepoStatus(isRepository: true, upstream: 'origin/main');
      final detached = await ticket(scm);
      expect(await write(scm, detached, 'push'), {
        'ok': false,
        'error': 'rejected',
      });

      git.repo = const GitRepoStatus(
        isRepository: true,
        branch: 'main',
        upstream: 'origin/main',
        ahead: 1,
        behind: 1,
      );
      final pushing = await ticket(scm);
      expect(await write(scm, pushing, 'push'), {'ok': true});
      expect(git.ops.single, {'op': 'push', 'root': _rootA});

      // Replaying the same ticket is refused: push leaves the reviewed state
      // untouched, so only the one-time ticket stops a duplicate push.
      expect(await write(scm, pushing, 'push'), {
        'ok': false,
        'error': 'stale',
      });
      expect(git.ops, hasLength(1));

      final pulling = await ticket(scm);
      expect(await write(scm, pulling, 'pull'), {'ok': true});
      expect(git.ops.last, {'op': 'pull', 'root': _rootA});

      final conflicted = actions();
      git.repo = GitRepoStatus(
        isRepository: true,
        branch: 'main',
        upstream: 'origin/main',
        unstaged: [_work('merge.txt', kind: GitChangeKind.conflicted)],
      );
      final conflictTicket = await ticket(conflicted);
      expect(await write(conflicted, conflictTicket, 'pull'), {
        'ok': false,
        'error': 'conflict',
      });

      git.repo = const GitRepoStatus(
        isRepository: true,
        branch: 'main',
        upstream: 'origin/main',
        behind: 1,
      );
      final rebasing = await ticket(conflicted);
      git.state = 'REBASE_HEAD';
      expect(await write(conflicted, rebasing, 'pull'), {
        'ok': false,
        'error': 'rejected',
      });
      expect(git.ops.where((op) => op['op'] == 'pull'), hasLength(1));
    },
  );

  test('reads only answer for shown paths and cut oversized diffs', () async {
    final scm = actions();
    final id = await ticket(scm);
    git.diff = 'diff --git a/lib/b.dart b/lib/b.dart\n+hello';
    expect(
      await scm.read('scmDiff', {
        'ticket': id,
        'path': 'lib/b.dart',
        'staged': false,
      }, _rootA),
      {'diff': git.diff, 'truncated': false},
    );
    expect(git.diffQueries.single, {
      'root': _rootA,
      'path': 'lib/b.dart',
      'staged': false,
      'untracked': false,
    });
    // Untracked path is advertised as worktree-only and diffed as an addition.
    await scm.read('scmDiff', {
      'ticket': id,
      'path': 'new.txt',
      'staged': false,
    }, _rootA);
    expect(git.diffQueries.last['untracked'], isTrue);
    // Staged area is separate.
    await scm.read('scmDiff', {
      'ticket': id,
      'path': 'lib/a.dart',
      'staged': true,
    }, _rootA);
    expect(git.diffQueries.last['staged'], isTrue);
    // Unshown path, wrong area, bad types.
    expect(
      await scm.read('scmDiff', {
        'ticket': id,
        'path': 'lib/secret.dart',
        'staged': false,
      }, _rootA),
      {'error': 'stale'},
    );
    expect(
      await scm.read('scmDiff', {
        'ticket': id,
        'path': 'lib/a.dart',
        'staged': false,
      }, _rootA),
      {'error': 'stale'},
    );
    expect(
      await scm.read('scmDiff', {
        'ticket': id,
        'path': 'lib/b.dart',
        'staged': 'yes',
      }, _rootA),
      {'error': 'stale'},
    );
    expect(await scm.read('scmBogus', {'ticket': id}, _rootA), {
      'error': 'stale',
    });
    expect(git.diffQueries, hasLength(3));

    // Oversized diff says so instead of silently cutting.
    git.diff = 'x' * (scmMaxDiffChars + 10);
    final big = await scm.read('scmDiff', {
      'ticket': id,
      'path': 'lib/b.dart',
      'staged': false,
    }, _rootA);
    expect(big['truncated'], isTrue);
    expect((big['diff'] as String).length, scmMaxDiffChars);

    // Reads are repeatable: only writes burn the ticket.
    await scm.read('scmDiff', {
      'ticket': id,
      'path': 'lib/b.dart',
      'staged': false,
    }, _rootA);
    expect(git.diffQueries, hasLength(5));
  });

  test('commit history, files and picky revision checks', () async {
    final scm = actions();
    final id = await ticket(scm);
    git.commits = [
      for (var i = 0; i < 25; i++)
        GitReviewCommit(
          sha: i.isEven ? _shaA : _shaB,
          subject: 'commit $i',
          author: 'Dev',
          date: DateTime.utc(2024, 4, 1 + i),
        ),
    ];
    final page = await scm.read('scmHistory', {
      'ticket': id,
      'skip': 0,
    }, _rootA);
    expect((page['items'] as List), hasLength(scmHistoryPageSize));
    expect(page['more'], isTrue);
    expect((page['items'] as List).first, {
      'sha': _shaA,
      'subject': 'commit 0',
      'author': 'Dev',
      'date': '2024-04-01T00:00:00.000Z',
    });
    final rest = await scm.read('scmHistory', {
      'ticket': id,
      'skip': scmHistoryPageSize,
    }, _rootA);
    expect((rest['items'] as List), hasLength(5));
    expect(rest['more'], isFalse);
    // Skips are bounded and typed.
    expect(await scm.read('scmHistory', {'ticket': id, 'skip': -1}, _rootA), {
      'error': 'stale',
    });
    expect(
      await scm.read('scmHistory', {
        'ticket': id,
        'skip': scmMaxHistorySkip + 1,
      }, _rootA),
      {'error': 'stale'},
    );
    expect(await scm.read('scmHistory', {'ticket': id, 'skip': '0'}, _rootA), {
      'error': 'stale',
    });

    git.filesByCommit = {
      _shaA: [
        _index('lib/a.dart'),
        _index('gone.dart', kind: GitChangeKind.deleted),
      ],
    };
    final files = await scm.read('scmCommitFiles', {
      'ticket': id,
      'sha': _shaA,
    }, _rootA);
    expect(files, {
      'items': [
        {'path': 'lib/a.dart', 'badge': 'M'},
        {'path': 'gone.dart', 'badge': 'D'},
      ],
      'more': false,
    });
    // Revision must be a full SHA: no refs, ranges or options.
    for (final bad in [
      'HEAD',
      'origin/main',
      '--all',
      'abc1234',
      '$_shaA~1',
      '${_shaA}..$_shaB',
      '${_shaA}0',
    ]) {
      expect(
        await scm.read('scmCommitFiles', {'ticket': id, 'sha': bad}, _rootA),
        {'error': 'stale'},
        reason: bad,
      );
      expect(
        await scm.read('scmCommitDiff', {
          'ticket': id,
          'sha': bad,
          'path': 'lib/a.dart',
        }, _rootA),
        {'error': 'stale'},
        reason: bad,
      );
    }
    expect(git.revisionQueries.every((revision) => revision == _shaA), isTrue);

    git.diff = 'commit diff';
    expect(
      await scm.read('scmCommitDiff', {
        'ticket': id,
        'sha': _shaA,
        'path': 'lib/a.dart',
      }, _rootA),
      {'diff': 'commit diff', 'truncated': false},
    );
    // A path the commit does not contain is refused even with a valid ticket.
    expect(
      await scm.read('scmCommitDiff', {
        'ticket': id,
        'sha': _shaB,
        'path': 'lib/a.dart',
      }, _rootA),
      {'error': 'stale'},
    );
  });

  test('commit file lists are capped and flagged as truncated', () async {
    git.filesByCommit = {
      _shaA: [
        for (var i = 0; i < scmMaxCommitFiles + 3; i++) _index('file$i.dart'),
      ],
    };
    final scm = actions();
    final id = await ticket(scm);
    expect(
      await scm.read('scmCommitFiles', {'ticket': id, 'sha': _shaA}, _rootA),
      {'error': 'stale'},
    );
    expect(git.revisionQueries, isEmpty);
    git.commits = [
      GitReviewCommit(sha: _shaA, subject: 'one', author: 'Dev', date: now),
    ];
    await scm.read('scmHistory', {'ticket': id}, _rootA);
    final result = await scm.read('scmCommitFiles', {
      'ticket': id,
      'sha': _shaA,
    }, _rootA);
    expect((result['items'] as List), hasLength(scmMaxCommitFiles));
    expect(result['more'], isTrue);
  });

  test(
    'omitted files and sessions from another runtime cannot authorize writes',
    () async {
      git.repo = GitRepoStatus(
        isRepository: true,
        branch: 'main',
        staged: [for (var i = 0; i <= scmMaxPaths; i++) _index('file$i.txt')],
      );
      final scm = actions();
      final id = await ticket(scm);
      expect(await write(scm, id, 'unstage', paths: ['file500.txt']), {
        'ok': false,
        'error': 'rejected',
      });
      expect(await write(scm, id, 'commit', message: 'hidden files'), {
        'ok': false,
        'error': 'rejected',
      });
      expect(
        await scm.read('scmDiff', {
          'ticket': id,
          'path': 'file500.txt',
          'staged': true,
        }, _rootA),
        {'error': 'stale'},
      );
      final other = PairingGitActions(
        backend: git,
        tickets: tickets,
        paneId: 'pane-a',
        targetId: 'remote',
        valid: () => true,
      );
      expect(await write(other, id, 'unstage', paths: ['file1.txt']), {
        'ok': false,
        'error': 'stale',
      });
      expect(git.ops, isEmpty);
    },
  );

  test('a git failure mid-write answers failed without retrying', () async {
    final scm = actions();
    final id = await ticket(scm);
    final failing = _FailingWriteGit(git);
    final broken = PairingGitActions(
      backend: failing,
      tickets: tickets,
      paneId: 'pane-a',
      valid: () => true,
    );
    expect(await write(broken, id, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'failed',
    });
    // The ticket was already consumed, so the phone has to re-read the list.
    expect(await write(scm, id, 'stage', paths: ['lib/b.dart']), {
      'ok': false,
      'error': 'stale',
    });
  });
}

/// Stages always fail, like a rejected git index (locked file, read-only tree).
class _FailingWriteGit extends _FakeGit {
  _FailingWriteGit(_FakeGit other) {
    repo = other.repo;
    head = other.head;
    digest = other.digest;
  }

  @override
  Future<void> stage(String root, List<String> paths) async {
    throw StateError('index.lock');
  }
}
