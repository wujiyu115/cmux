@Tags(['integration'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_conflict_service.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/services/git/git_stash_service.dart';

void main() {
  late Directory repo;
  late File tracked;
  late File extra;
  late GitStashService service;

  Future<void> git(List<String> args) async {
    final result = await Process.run('git', [
      '-C',
      repo.path,
      '-c',
      'core.hooksPath=${repo.path}/disabled-hooks',
      '-c',
      'commit.gpgSign=false',
      ...args,
    ], stdoutEncoding: utf8);
    expect(result.exitCode, 0, reason: args.first);
  }

  setUp(() async {
    for (final key in const [
      'GIT_DIR',
      'GIT_WORK_TREE',
      'GIT_COMMON_DIR',
      'GIT_INDEX_FILE',
      'GIT_OBJECT_DIRECTORY',
      'GIT_NAMESPACE',
    ]) {
      if (Platform.environment.containsKey(key)) {
        throw StateError(
          'Cannot isolate the temporary repository with $key set',
        );
      }
    }
    final sandbox = await Directory.systemTemp.createTemp('kite-stash-');
    repo = Directory(await sandbox.resolveSymbolicLinks());
    addTearDown(() => repo.delete(recursive: true));
    tracked = File('${repo.path}/example.txt');
    extra = File('${repo.path}/-extra file.txt');
    service = GitStashService(GitService());
    await git(['init', '-q', '-b', 'main']);
    await git([
      'config',
      '--local',
      'core.hooksPath',
      '${repo.path}/disabled-hooks',
    ]);
    await git(['config', '--local', 'commit.gpgSign', 'false']);
    await git(['config', '--local', 'user.name', 'Stash Tester']);
    await git(['config', '--local', 'user.email', 'stash@example.invalid']);
    await git(['config', '--local', 'core.autocrlf', 'false']);
    await tracked.writeAsString('base\n');
    await git(['add', '--', 'example.txt']);
    await git(['commit', '-qm', 'base']);
    await tracked.writeAsString('draft\n');
  });

  Future<GitStashPlan> plan(
    GitStashAction action, {
    bool include = false,
    int index = 0,
  }) async {
    final shelf = await service.load(repo.path);
    return service.prepare(
      shelf,
      action,
      entry: action == GitStashAction.save ? null : shelf.entries[index],
      includeUntracked: include,
      message: 'draft notes',
      active: () => true,
    );
  }

  Future<void> execute(GitStashPlan request) =>
      service.execute(request, active: () => true);

  test(
    'save, preview and pop restore both tracked and untracked files',
    () async {
      await extra.writeAsString('extra content\n');
      await execute(await plan(GitStashAction.save, include: true));
      expect(await tracked.readAsString(), 'base\n');
      expect(await extra.exists(), isFalse);
      final shelf = await service.load(repo.path);
      expect(shelf.entries.single.subject, contains('draft notes'));
      final patch = await service.diff(shelf, shelf.entries.single);
      expect(patch, contains('+draft'));
      expect(patch, contains('+extra content'));
      await execute(await plan(GitStashAction.pop));
      expect((await service.load(repo.path)).entries, isEmpty);
      expect(await tracked.readAsString(), 'draft\n');
      expect(await extra.readAsString(), 'extra content\n');
    },
  );

  test(
    'apply keeps a stash and drop targets only the selected position',
    () async {
      await extra.writeAsString('keep me');
      await execute(await plan(GitStashAction.save));
      expect(await extra.readAsString(), 'keep me');
      await tracked.writeAsString('second\n');
      await execute(await plan(GitStashAction.save));
      final top = (await service.load(repo.path)).entries.first;
      await execute(await plan(GitStashAction.apply, index: 1));
      expect(await tracked.readAsString(), 'draft\n');
      expect((await service.load(repo.path)).entries, hasLength(2));
      await execute(await plan(GitStashAction.drop, index: 1));
      expect((await service.load(repo.path)).entries.single, top);
      expect(await tracked.readAsString(), 'draft\n');
    },
  );

  test('conflicted pop retains the original stash', () async {
    await execute(await plan(GitStashAction.save));
    final before = (await service.load(repo.path)).entries.single;
    await tracked.writeAsString('divergent\n');
    await git(['add', '--', 'example.txt']);
    await git(['commit', '-qm', 'diverge']);
    await expectLater(
      execute(await plan(GitStashAction.pop)),
      throwsA(GitStashProblem.applyFailed),
    );
    final after = await service.load(repo.path);
    expect(after.entries.single, before);
    expect(after.status.hasConflicts, isTrue);
    final editor = GitConflictService(GitService(), repo.path);
    final source = await editor.load('example.txt');
    expect(source.base, 'base\n');
    expect(source.ours, 'divergent\n');
    expect(source.theirs, 'draft\n');
    await editor.save(source.preview('resolved\n'), active: () => true);
    expect(await tracked.readAsString(), 'resolved\n');
    expect((await service.load(repo.path)).entries.single, before);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('an untracked edit invalidates a pending save', () async {
    await extra.writeAsString('before');
    final request = await plan(GitStashAction.save, include: true);
    await extra.writeAsString('after');
    await expectLater(execute(request), throwsA(GitStashProblem.stale));
    expect(await extra.readAsString(), 'after');
    expect((await service.load(repo.path)).entries, isEmpty);
  });
}
