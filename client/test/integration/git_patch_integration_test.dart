@Tags(['integration'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_patch_service.dart';
import 'package:teampilot/services/git/git_service.dart';

void main() {
  const path = '代码 [1] test.txt';
  const neighbor = '代码 1 test.txt';
  const original = 'start\nold\nend\n';
  late Directory repo;
  late GitService git;
  late GitPatchService patches;
  late File file;

  Future<String> run(List<String> args) async {
    final result = await Process.run('git', [
      '-C',
      repo.path,
      ...args,
    ], stdoutEncoding: utf8);
    expect(result.exitCode, 0, reason: '${args.first} ${result.stderr}');
    return result.stdout as String;
  }

  setUp(() async {
    repo = await Directory.systemTemp.createTemp('kite-select-');
    git = GitService();
    patches = GitPatchService(git);
    file = File('${repo.path}/$path');
    await run(['init', '-q', '-b', 'main']);
    await run(['config', 'core.autocrlf', 'false']);
    await run(['config', 'core.hooksPath', '${repo.path}/disabled']);
    await run(['config', 'user.name', 'Tester']);
    await run(['config', 'user.email', 'tester@example.invalid']);
    await run(['config', 'commit.gpgSign', 'false']);
    await file.writeAsString(original);
    await File('${repo.path}/$neighbor').writeAsString(original);
    await run(['add', '-A']);
    await run(['commit', '-qm', 'init']);
  });
  tearDown(() => repo.delete(recursive: true));

  Future<GitPatchSnapshot> load({bool staged = false}) async {
    final status = await git.status(repo.path);
    return patches.load(
      repo.path,
      (staged ? status.staged : status.unstaged).singleWhere(
        (c) => c.path == path,
      ),
    );
  }

  Future<void> apply(GitPatchSnapshot snapshot, [Set<String>? lines]) async {
    expect(snapshot.patch.supported, isTrue);
    final ids = {
      for (final h in snapshot.patch.hunks)
        for (final l in h.lines)
          if (l.selectable && (lines == null || lines.contains(l.text))) l.id,
    };
    if (lines != null) expect(ids.length, lines.length);
    await patches.apply(snapshot, ids, active: () => true);
  }

  test(
    'literal path, mixed replacement, reverse only the selected lines',
    () async {
      const working = 'start\n新文本\nextra\nend\n';
      await file.writeAsString(working);
      await File('${repo.path}/$neighbor').writeAsString(working);
      final before = await load();
      await apply(before, {'-old', '+新文本'});
      expect(await run(['show', ':$path']), 'start\n新文本\nend\n');
      expect(await run(['show', ':$neighbor']), original);
      await expectLater(apply(before), throwsA(isA<GitPatchStaleException>()));
      await apply(await load());
      expect(await run(['show', ':$path']), working);
      await apply(await load(staged: true), {'+extra'});
      expect(await run(['show', ':$path']), 'start\n新文本\nend\n');
      await apply(await load(staged: true));
      expect(await run(['show', ':$path']), original);
      expect(await file.readAsString(), working);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'worktree content changes without a new status code invalidate selection',
    () async {
      await file.writeAsString('start\nnew\nend\n');
      final before = await load();
      await file.writeAsString('start\nsomething else\nend\n');
      await expectLater(apply(before), throwsA(isA<GitPatchStaleException>()));
      await expectLater(
        patches.apply(await load(), {1}, active: () => false),
        throwsA(isA<GitPatchStaleException>()),
      );
      expect(await run(['show', ':$path']), original);
    },
  );

  test(
    'select a later hunk after an unselected insertion and preserve CRLF',
    () async {
      final base = List.generate(30, (index) => 'line $index\r\n').join();
      await file.writeAsString(base);
      await run(['commit', '-qam', 'crlf']);
      final expected = base.replaceFirst('line 27', 'changed');
      final working = 'unselected\r\n$expected';
      await file.writeAsString(working);
      final snapshot = await load();
      expect(snapshot.patch.hunks, hasLength(2));
      final ids = {
        for (final l in snapshot.patch.hunks.last.lines)
          if (l.selectable) l.id,
      };
      await patches.apply(snapshot, ids, active: () => true);
      expect(await run(['show', ':$path']), expected);
      await apply(await load(staged: true));
      expect(await run(['show', ':$path']), base);
      expect(await file.readAsString(), working);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'binary and malformed text cannot be staged through line actions',
    () async {
      await file.writeAsBytes([0, 1, 2, 3]);
      await expectLater(load(), throwsFormatException);
      await file.writeAsBytes([0xff, 0xf1, 0x0a]);
      await expectLater(load(), throwsFormatException);
      expect(await run(['show', ':$path']), original);
    },
  );
}
