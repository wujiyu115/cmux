import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_service.dart';

void main() {
  test('desktop and mobile services share a worktree queue across Windows path spellings', () async {
    final desktop = GitService();
    final phone = GitService();
    final remote = GitService(targetId: 'ssh:other');
    final entered = Completer<void>();
    final release = Completer<void>();
    final order = <String>[];
    final first = desktop.withWriteLock(r'C:\Dev\Repo', () async {
      order.add('desktop');
      entered.complete();
      await release.future;
      order.add('desktop-done');
    });
    await entered.future;
    final second = phone.withWriteLock(
      'c:/dev/repo/',
      () async => order.add('phone'),
    );
    await remote.withWriteLock(
      'c:/dev/repo',
      () async => order.add('other-target'),
    );
    await phone.withWriteLock(
      'c:/dev/worktree',
      () async => order.add('other-tree'),
    );
    expect(order, ['desktop', 'other-target', 'other-tree']);
    release.complete();
    await Future.wait([first, second]);
    expect(order, [
      'desktop',
      'other-target',
      'other-tree',
      'desktop-done',
      'phone',
    ]);
  });

  test('a failed git command releases the queue', () async {
    final git = GitService();
    await expectLater(
      git.withWriteLock<void>(
        '/repo',
        () async => throw GitException('rejected'),
      ),
      throwsA(isA<GitException>()),
    );
    expect(await git.withWriteLock('/repo', () async => 'ready'), 'ready');
  });
}
