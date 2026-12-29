import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/services/git/git_stash_service.dart';

import 'git_stash_fake.dart';

void main() {
  late StashFakeRunner runner;
  late GitStashService service;
  late GitStashShelf shelf;
  late bool active;

  setUp(() async {
    runner = StashFakeRunner();
    active = true;
    service = GitStashService(GitService(runner: runner));
    shelf = await service.load('/repo');
  });

  Future<GitStashPlan> prepare(GitStashAction action) => service.prepare(
    shelf,
    action,
    entry: action == GitStashAction.save ? null : shelf.entries.single,
    active: () => active,
  );

  Future<void> execute(GitStashPlan plan) =>
      service.execute(plan, active: () => active);

  test(
    'list and preview pin the full OID and include untracked files',
    () async {
      final entry = shelf.entries.single;
      expect(entry.subject, 'On main: draft');
      expect(entry.index, 0);
      expect(await service.diff(shelf, entry), contains('+new'));
      expect(
        runner.calls.last,
        containsAll([
          'show',
          '--include-untracked',
          '--no-ext-diff',
          '--no-textconv',
          stashOid,
        ]),
      );
      runner.entries = '--not-a-commit\x00bad\x00';
      await expectLater(service.load('/repo'), throwsA(GitStashProblem.failed));
      expect(runner.writes, isEmpty);
    },
  );

  test(
    'save passes a single message argument and explicit untracked flag',
    () async {
      const message = '--all ; example';
      final plan = await service.prepare(
        shelf,
        GitStashAction.save,
        includeUntracked: true,
        message: message,
        active: () => active,
      );
      await execute(plan);
      expect(runner.writes.single, [
        'stash',
        'push',
        '--include-untracked',
        '-m',
        message,
        '--',
      ]);
      expect(
        runner.calls,
        contains(equals(['hash-object', '--no-filters', '--', '-file name'])),
      );
    },
  );

  for (final mutation in <String, void Function()>{
    'repo': () => runner.gitDir = '/another/.git',
    'branch': () => runner.branch = 'other',
    'HEAD': () => runner.head = stashOid,
    'staged blob': () => runner.staged = 'new index',
    'tracked content': () => runner.tracked = '+two',
    'untracked content': () => runner.untrackedHash = otherOid,
    'reflog order': () =>
        runner.entries = '$otherOid\x00new\x00${runner.entries}',
    'selected ref': () => runner.ref = otherOid,
    'owner': () => active = false,
  }.entries) {
    test('rejects changed ${mutation.key} after confirmation', () async {
      final plan = await prepare(GitStashAction.drop);
      mutation.value();
      await expectLater(execute(plan), throwsA(GitStashProblem.stale));
      expect(runner.writes, isEmpty);
    });
  }

  test('pop applies by OID, verifies the index again and drops once', () async {
    await execute(await prepare(GitStashAction.pop));
    expect(runner.writes, [
      ['stash', 'apply', stashOid],
      ['stash', 'drop', 'stash@{0}'],
    ]);
    expect(runner.calls.where((a) => a.last == 'refs/stash@{0}'), hasLength(2));
  });

  test('conflict does not drop, retry, or expose diagnostics', () async {
    runner.failApply = true;
    await expectLater(
      execute(await prepare(GitStashAction.pop)),
      throwsA(GitStashProblem.applyFailed),
    );
    expect(runner.writes.single, ['stash', 'apply', stashOid]);
  });

  test('another push between apply and drop leaves the entry alone', () async {
    runner.onApply = () =>
        runner.entries = '$otherOid\x00new\x00${runner.entries}';
    await expectLater(
      execute(await prepare(GitStashAction.pop)),
      throwsA(GitStashProblem.appliedWithoutDrop),
    );
    expect(runner.writes.single[1], 'apply');
  });

  test(
    'drop failure after successful apply reports partial completion',
    () async {
      runner.failDrop = true;
      await expectLater(
        execute(await prepare(GitStashAction.pop)),
        throwsA(GitStashProblem.appliedWithoutDrop),
      );
      expect(runner.writes, hasLength(2));
    },
  );
}
