import 'dart:convert';
import 'dart:io';

import 'package:teampilot/models/runtime_target.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/pairing/pairing_workbench_files.dart';
import '../../support/in_memory_filesystem.dart';

void main() {
  test('files and Git use the WSL launch path only for WSL panes', () {
    final wsl = RuntimeTarget.wsl('Ubuntu');
    expect(pairingLaunchDirectory(wsl, r'D:\src\Repo'), '/mnt/d/src/Repo');
    expect(pairingLaunchDirectory(wsl, r'\\wsl$\Ubuntu\home\dev'), '/home/dev');
    expect(pairingLaunchDirectory(wsl, '/srv/Repo'), '/srv/Repo');
    expect(
      pairingLaunchDirectory(RuntimeTarget.local(), r'D:\src\Repo'),
      r'D:\src\Repo',
    );
  });

  test(
    'only one paired writer can replace the same preview, retaining UTF-8 BOM',
    () async {
      final root = await Directory.systemTemp.createTemp('tp-writers');
      addTearDown(() => root.delete(recursive: true));
      final file = await File('${root.path}/a').writeAsString('\ufefforiginal');
      Future<bool> attempt(String text) async {
        final browser = PairingWorkbenchFiles(LocalFilesystem(), root.path);
        try {
          await browser.save(['a'], 'original', text, () {});
          return true;
        } on StateError {
          return false;
        }
      }

      final results = await Future.wait([attempt('one'), attempt('two')]);
      expect(results.where((ok) => ok), hasLength(1));
      expect((await file.readAsBytes()).take(3), [239, 187, 191]);
      expect(await file.readAsString(), results.first ? 'one' : 'two');
    },
  );

  test(
    'desktop previews UTF-8 under its launch folder and refuses binary, secrets and traversal',
    () async {
      final root = await Directory.systemTemp.createTemp('tp-mobile');
      addTearDown(() => root.delete(recursive: true));
      final dir = await Directory('${root.path}/lib').create();
      await File('${dir.path}/a.txt').writeAsString('你好');
      await File('${root.path}/.env').writeAsString('secret');
      await File('${root.path}/binary').writeAsBytes([0, 10]);
      await File(
        '${root.path}/huge',
      ).writeAsBytes(List.filled(PairingWorkbenchFiles.limit + 1, 65));
      final browser = PairingWorkbenchFiles(LocalFilesystem(), root.path);
      final listed = (await browser.read([]))['items'] as List;
      expect(listed.first['name'], 'lib');
      expect(listed.where((item) => item['name'] == '.env'), isEmpty);
      expect((await browser.read(['lib', 'a.txt']))['text'], '你好');
      await browser.save(['lib', 'a.txt'], '你好', 'changed', () {});
      await expectLater(
        browser.save(['lib', 'a.txt'], '你好', 'late overwrite', () {}),
        throwsStateError,
      );
      await expectLater(
        browser.save(
          ['lib', 'a.txt'],
          'changed',
          'expired',
          () => throw StateError('expired'),
        ),
        throwsStateError,
      );
      expect((await browser.read(['lib', 'a.txt']))['text'], 'changed');
      for (final part in [
        '.env',
        '..',
        'C:',
        'dir/other',
        r'..\file',
        '.git',
        'binary',
        'huge',
      ]) {
        await expectLater(browser.read([part]), throwsFormatException);
      }
    },
  );
  test('an ancestor resolving outside the root blocks reads', () async {
    final fs = InMemoryFilesystem();
    await fs.writeBytes('/root/link/a', utf8.encode('bad'));
    fs.symlinks['/root/link'] = '/outside';
    await expectLater(
      PairingWorkbenchFiles(fs, '/root').read(['link', 'a']),
      throwsFormatException,
    );
  });
}
