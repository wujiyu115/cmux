@Tags(['integration'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_revision_service.dart';
import 'package:teampilot/services/git/git_service.dart';

void main() {
  late Directory repo;
  late File file;
  late GitRevisionService service;
  late String source;

  Future<String> run(List<String> args) async {
    final result = await Process.run('git', [
      '-C',
      repo.path,
      '-c',
      'core.hooksPath=${repo.path}/disabled',
      '-c',
      'commit.gpgSign=false',
      ...args,
    ]);
    expect(result.exitCode, 0, reason: args.first);
    return (result.stdout as String).trim();
  }

  Future<void> commit(String text) async {
    await file.writeAsString('$text\n');
    await run(['add', '--', 'file.txt']);
    await run(['commit', '-qm', text]);
  }

  setUp(() async {
    repo = await Directory.systemTemp.createTemp('kite-revision-');
    addTearDown(() => repo.delete(recursive: true));
    file = File('${repo.path}/file.txt');
    await run(['init', '-q', '-b', 'main']);
    await run(['config', '--local', 'core.hooksPath', '${repo.path}/disabled']);
    await run(['config', '--local', 'commit.gpgSign', 'false']);
    await run(['config', '--local', 'user.name', 'Revision Test']);
    await run(['config', '--local', 'user.email', 'test@example.invalid']);
    await run(['config', '--local', 'core.autocrlf', 'false']);
    await commit('base');
    await run(['checkout', '-qb', 'topic']);
    await commit('topic change');
    source = await run(['rev-parse', 'HEAD']);
    await run(['checkout', '-q', 'main']);
    service = GitRevisionService(GitService(), repo.path, () => true);
  });

  Future<void> apply(GitRevisionAction action, [String? sha]) async {
    final review = await service.preview(
      await service.inspect(),
      action,
      sha: sha,
    );
    await service.execute(review);
  }

  test('pick from another branch, then reverse it with a new commit', () async {
    final state = await service.inspect();
    final recent = await service.history.recent(state.head);
    expect(
      recent.singleWhere((c) => c.sha == source).branches,
      contains('topic'),
    );
    await apply(GitRevisionAction.pick, source);
    expect(await file.readAsString(), 'topic change\n');
    final picked = await service.inspect();
    await apply(GitRevisionAction.revert, picked.head);
    expect(await file.readAsString(), 'base\n');
    expect(await run(['rev-list', '--count', 'HEAD']), '3');
    expect((await service.inspect()).canStart, isTrue);
  });

  test(
    'interrupted revert exposes the original SHA and safely aborts',
    () async {
      await apply(GitRevisionAction.pick, source);
      final picked = await service.inspect();
      await commit('later change');
      final before = await service.inspect();
      await expectLater(
        apply(GitRevisionAction.revert, picked.head),
        throwsA(GitRevisionError.failed),
      );
      final pending = await service.inspect();
      expect(pending.pending, GitRevisionAction.revert);
      expect(pending.pendingSha, picked.head);
      expect(pending.conflictPaths, ['file.txt']);
      await apply(GitRevisionAction.abort);
      expect((await service.inspect()).head, before.head);
      expect(await file.readAsString(), 'later change\n');
    },
  );

  test('detect single conflict, abort, then resolve and continue', () async {
    await commit('main change');
    Future<void> conflict() async {
      await expectLater(
        apply(GitRevisionAction.pick, source),
        throwsA(GitRevisionError.failed),
      );
      final state = await service.inspect();
      expect(state.pending, GitRevisionAction.pick);
      expect(state.conflicts, isTrue);
      expect(state.canResume, isFalse);
    }

    await conflict();
    await apply(GitRevisionAction.abort);
    expect(await file.readAsString(), 'main change\n');
    await conflict();
    await file.writeAsString('resolved\n');
    await run(['add', '--', 'file.txt']);
    expect((await service.inspect()).canResume, isTrue);
    await apply(GitRevisionAction.resume);
    expect((await service.inspect()).canStart, isTrue);
    expect(await file.readAsString(), 'resolved\n');
  });
}
