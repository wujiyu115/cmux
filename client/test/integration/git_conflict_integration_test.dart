@Tags(['integration'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_conflict_service.dart';
import 'package:teampilot/services/git/git_conflict_text.dart';
import 'package:teampilot/services/git/git_service.dart';

void main() {
  const name = '-冲突 [1].txt';
  const other = '-冲突 1.txt';
  late Directory repo;
  late File file;
  late GitConflictService service;

  Future<String> git(List<String> args, {int code = 0}) async {
    final result = await Process.run('git', [
      '-C',
      repo.path,
      '--literal-pathspecs',
      ...args,
    ], stdoutEncoding: utf8);
    expect(result.exitCode, code, reason: args.first);
    return result.stdout as String;
  }

  Future<void> commitFiles(String value) async {
    for (final path in [name, other]) {
      await File('${repo.path}/$path').writeAsString('$value\n');
    }
    await git(['add', '--', name, other]);
    await git(['commit', '-qm', value]);
  }

  setUp(() async {
    final temp = await Directory.systemTemp.createTemp('kite-conflict-');
    repo = Directory(await temp.resolveSymbolicLinks());
    addTearDown(() => repo.delete(recursive: true));
    file = File('${repo.path}/$name');
    service = GitConflictService(GitService(), repo.path);
    await git(['init', '-q', '-b', 'main']);
    await git(['config', 'core.hooksPath', '${repo.path}/disabled']);
    await git(['config', 'commit.gpgSign', 'false']);
    await git(['config', 'core.autocrlf', 'false']);
    await git(['config', 'user.name', 'Merge Test']);
    await git(['config', 'user.email', 'merge@example.invalid']);
    await git(['config', 'rerere.enabled', 'false']);
    await commitFiles('base');
    await git(['checkout', '-qb', 'topic']);
    await commitFiles('incoming');
    await git(['checkout', '-q', 'main']);
    await commitFiles('current');
    await git(['merge', '--no-commit', 'topic'], code: 1);
  });

  test(
    'revert uses the removed commit as base and its parent as incoming',
    () async {
      await git(['merge', '--abort']);
      await commitFiles('later');
      await git(['revert', '--no-edit', 'HEAD^'], code: 1);
      final snapshot = await service.load(name);
      expect(snapshot.base, 'current\n');
      expect(snapshot.ours, 'later\n');
      expect(snapshot.theirs, 'base\n');
      await service.save(snapshot.preview('resolved\n'), active: () => true);
      expect(await git(['show', ':$name']), 'resolved\n');
      expect(await service.files(), [other]);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'saves actual edited CRLF text and stages only the literal path',
    () async {
      final head = await git(['rev-parse', 'HEAD']);
      expect(await service.files(), unorderedEquals([name, other]));
      final source = (await file.readAsString()).replaceAll('\r\n', '\n');
      await file.writeAsString('manual\r\n${source.replaceAll('\n', '\r\n')}');
      final snapshot = await service.load(name);
      expect(snapshot.base, 'base\n');
      expect(snapshot.ours, 'current\n');
      expect(snapshot.theirs, 'incoming\n');
      final block = gitConflictBlocks(snapshot.original).single;
      final draft = block.resolve(snapshot.original, GitConflictChoice.both);
      final preview = snapshot.preview(draft);
      expect(preview.text, 'manual\r\ncurrent\r\nincoming\r\n');
      await service.save(preview, active: () => true);
      expect(await file.readAsString(), preview.text);
      expect(await git(['show', ':$name']), preview.text);
      expect(await service.files(), [other]);
      expect(await git(['rev-parse', 'HEAD']), head);
    },
  );

  test(
    'refuses inactive panes and concurrent worktree or index changes',
    () async {
      final preview = (await service.load(name)).preview('resolved\n');
      final before = await file.readAsBytes();
      await expectLater(
        service.save(preview, active: () => false),
        throwsA(GitConflictFailure.stale),
      );
      expect(await file.readAsBytes(), before);
      await file.writeAsString('external edit');
      await expectLater(
        service.save(preview, active: () => true),
        throwsA(GitConflictFailure.stale),
      );
      expect(await file.readAsString(), 'external edit');
      await file.writeAsBytes(before);
      await git(['add', '--', name]);
      await expectLater(
        service.save(preview, active: () => true),
        throwsA(GitConflictFailure.stale),
      );
      expect(await file.readAsBytes(), before);
    },
  );

  test(
    'reports partial success if the index is locked after preview',
    () async {
      final preview = (await service.load(name)).preview('resolved\n');
      final lock = File('${repo.path}/.git/index.lock');
      await lock.create(exclusive: true);
      await expectLater(
        service.save(preview, active: () => true),
        throwsA(GitConflictFailure.savedUnverified),
      );
      expect(await file.readAsString(), preview.text);
      expect(await lock.exists(), isTrue);
      expect(await service.files(), contains(name));
    },
  );

  test('rejects linked files even if content is identical', () async {
    final preview = (await service.load(name)).preview('resolved\n');
    final original = await file.rename('${repo.path}/unrelated');
    final bytes = await original.readAsBytes();
    await Link(file.path).create(original.path);
    await expectLater(
      service.save(preview, active: () => true),
      throwsA(GitConflictFailure.unsupported),
    );
    expect(await original.readAsBytes(), bytes);
    expect(await Link(file.path).exists(), isTrue);
  }, skip: Platform.isWindows);
}
