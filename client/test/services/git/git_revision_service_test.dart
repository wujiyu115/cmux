import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_revision_service.dart';
import 'package:teampilot/services/git/git_service.dart';

import 'git_revision_fake.dart';

void main() {
  late RevisionRunner runner;
  late GitRevisionService service;
  late bool active;

  setUp(() {
    active = true;
    runner = RevisionRunner();
    service = GitRevisionService(
      GitService(runner: runner),
      '/repo',
      () => active,
    );
  });

  Future<GitRevisionPreview> pick() async => service.preview(
    await service.inspect(),
    GitRevisionAction.pick,
    sha: revisionOther,
  );

  test(
    'search covers other local tips and never passes a branch argument',
    () async {
      final commits = await service.history.recent(revisionHead);
      expect(commits.singleWhere((c) => c.matches('TOPIC')).sha, revisionOther);
      expect(commits.singleWhere((c) => c.matches('side')).sha, revisionOther);
      expect(runner.calls.expand((a) => a), isNot(contains('topic/other')));
    },
  );

  test(
    'rejects refs, short hashes, arguments and merge parents before writes',
    () async {
      final state = await service.inspect();
      for (final input in [
        'main',
        'HEAD~1',
        'abcd1234',
        '--abort',
        '$revisionHead\n',
      ]) {
        await expectLater(
          service.preview(state, GitRevisionAction.pick, sha: input),
          throwsA(GitRevisionError.invalid),
        );
        expect(runner.calls.expand((a) => a), isNot(contains(input)));
      }
      runner.merge = true;
      await expectLater(pick(), throwsA(GitRevisionError.merge));
      expect(runner.writes, isEmpty);
    },
  );

  test(
    'untracked files and an existing sequencer block new operations',
    () async {
      runner.records = '? file\x00';
      await expectLater(pick(), throwsA(GitRevisionError.blocked));
      runner.records = '';
      runner.sequencer = true;
      await expectLater(pick(), throwsA(GitRevisionError.blocked));
      runner.marker = 'REVERT_HEAD';
      expect((await service.inspect()).canAbort, isFalse);
      expect(runner.writes, isEmpty);
    },
  );

  test(
    'revalidates branch, HEAD, index, working tree, preview and marker',
    () async {
      final review = await pick();
      for (final change in <void Function()>[
        () => runner.branch = 'different',
        () => runner.head = revisionBase,
        () => runner.index = 'changed',
        () => runner.records = '1 .M N... file\x00',
        () => runner.stat = 'different',
        () => runner.marker = 'CHERRY_PICK_HEAD',
      ]) {
        runner = RevisionRunner();
        service = GitRevisionService(
          GitService(runner: runner),
          '/repo',
          () => true,
        );
        change();
        await expectLater(
          service.execute(review),
          throwsA(GitRevisionError.stale),
        );
        expect(runner.writes, isEmpty);
      }
    },
  );

  test('expired host during the last read cannot write', () async {
    final review = await pick();
    runner.onStatus = () => active = false;
    await expectLater(service.execute(review), throwsA(GitRevisionError.stale));
    expect(runner.writes, isEmpty);
  });

  test('inverse preview, explicit SHA and no interactive editor', () async {
    final review = await service.preview(
      await service.inspect(),
      GitRevisionAction.revert,
      sha: revisionOther,
    );
    expect(runner.calls.last, contains('-R'));
    expect(runner.writes, isEmpty);
    await service.execute(review);
    expect(
      runner.writes.single,
      containsAllInOrder([
        'core.editor=true',
        'revert',
        '--no-edit',
        revisionOther,
      ]),
    );
  });

  test(
    'failed pick is not retried, rechecks conflict edits before abort',
    () async {
      runner.conflictOnWrite = true;
      await expectLater(
        service.execute(await pick()),
        throwsA(GitRevisionError.failed),
      );
      final state = await service.inspect();
      expect(state.pending, GitRevisionAction.pick);
      expect(state.conflicts, isTrue);
      await expectLater(
        service.preview(state, GitRevisionAction.resume),
        throwsA(GitRevisionError.blocked),
      );
      final abort = await service.preview(state, GitRevisionAction.abort);
      runner.diff = 'new edits';
      await expectLater(
        service.execute(abort),
        throwsA(GitRevisionError.stale),
      );
      expect(runner.writes, hasLength(1));
      runner.conflictOnWrite = false;
      await service.execute(
        await service.preview(await service.inspect(), GitRevisionAction.abort),
      );
      expect(
        runner.writes.last,
        containsAllInOrder(['cherry-pick', '--abort']),
      );
    },
  );

  test(
    'resolved revert continues with no additional revision argument',
    () async {
      runner.marker = 'REVERT_HEAD';
      runner.records = '1 M. N... file\x00';
      final state = await service.inspect();
      expect(state.canResume, isTrue);
      await service.execute(
        await service.preview(state, GitRevisionAction.resume),
      );
      expect(
        runner.writes.single,
        containsAllInOrder(['core.editor=true', 'revert', '--continue']),
      );
      expect(runner.writes.single.last, '--continue');
    },
  );
}
