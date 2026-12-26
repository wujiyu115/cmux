@Tags(['integration', 'cross-platform'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/chat/chat_turn_changes.dart';
import 'package:teampilot/services/git/git_command_runner.dart';

void main() {
  test(
    'real Git worktree keeps staged and unstaged flags and literal untracked names',
    () async {
      final repo = await Directory.systemTemp.createTemp('tp-turn-');
      addTearDown(() => repo.delete(recursive: true));
      Future<void> git(List<String> args) async {
        final result = await Process.run(
          'git',
          args,
          workingDirectory: repo.path,
        );
        expect(result.exitCode, 0, reason: result.stderr.toString());
      }

      await git(['init', '-q']);
      final file = File('${repo.path}/first file.txt');
      await file.writeAsString('tracked\n');
      await git(['add', '--', 'first file.txt']);
      await git([
        '-c',
        'user.name=TeamPilot',
        '-c',
        'user.email=test@example.invalid',
        '-c',
        'commit.gpgsign=false',
        'commit',
        '-qm',
        'test',
      ]);
      final hub = ChatTurnChangesHub();
      final loader = CommandGitTurnChangesLoader(LocalGitCommandRunner());
      Future<ChatTurnWorktreeSnapshot?> status() => hub.load(
        targetId: 'local',
        directory: repo.path,
        loader: loader,
        fresh: true,
      );
      expect((await status())!.entries, isEmpty);
      await file.writeAsString('staged\n');
      await git(['add', '--', 'first file.txt']);
      await file.writeAsString('unstaged\n');
      await File('${repo.path}/new [1].txt').writeAsString('other');
      final changes = (await status())!.entries;
      final first = changes.singleWhere((e) => e.path == 'first file.txt');
      expect(first.staged, isTrue);
      expect(first.unstaged, isTrue);
      expect(
        changes.singleWhere((e) => e.path == 'new [1].txt').kind,
        GitChangeKind.untracked,
      );
    },
  );
}
