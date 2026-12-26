import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/services/terminal/terminal_command_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  String keyFor(String workspaceId, String id) =>
      'terminal.command.v1.${base64Url.encode(utf8.encode(workspaceId))}.'
      '${base64Url.encode(utf8.encode(id))}';

  group('safety validation', () {
    test('accepts plain single-line commands', () {
      expect(isTerminalCommandTextSafe('git status -sb'), isTrue);
      expect(isTerminalCommandTextSafe('echo "héllo 中文" | wc -l'), isTrue);
      expect(validateTerminalCommandText('ls -la'), isNull);
    });

    test('rejects line breaks and control characters', () {
      const unsafe = <String>[
        'ls\nrm -rf /',
        'ls\r',
        'ls\u000B',
        'ls\u000C',
        'ls\t-la',
        'ls\u001b[31m',
        'ls\u0000',
        'ls\u0003',
        'ls\u007f',
        'ls\u0085',
        'ls\u009b31m',
        'ls\u2028rm',
        'ls\u2029rm',
      ];
      for (final text in unsafe) {
        expect(
          isTerminalCommandTextSafe(text),
          isFalse,
          reason:
              'expected unsafe: ${text.runes.map((r) => r.toRadixString(16))}',
        );
        expect(validateTerminalCommandText(text), isNotNull);
        expect(verifiedTerminalCommandForPaste(text), isNull);
      }
    });

    test('checks raw text so a trailing newline is refused, not trimmed', () {
      expect(validateTerminalCommandText('git push\n'), isNotNull);
      expect(validateTerminalCommandText('  git push  '), isNull);
      expect(verifiedTerminalCommandForPaste('  git push  '), 'git push');
    });

    test('enforces the title and command caps', () {
      expect(validateTerminalCommandTitle('a' * 60), isNull);
      expect(
        validateTerminalCommandTitle('a' * 61),
        TerminalCommandDraftError.titleTooLong,
      );
      expect(validateTerminalCommandText('a' * 2000), isNull);
      expect(
        validateTerminalCommandText('a' * 2001),
        TerminalCommandDraftError.commandTooLong,
      );
      expect(
        validateTerminalCommandTitle('   '),
        TerminalCommandDraftError.titleEmpty,
      );
      expect(
        validateTerminalCommandText(' \n '),
        TerminalCommandDraftError.commandUnsafe,
      );
      expect(
        validateTerminalCommandText('   '),
        TerminalCommandDraftError.commandEmpty,
      );
    });
  });

  group('persistence', () {
    test('saves and lists commands back from a fresh store', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      final saved = await store.save(title: 'Status', command: 'git status');
      expect(saved, isNotNull);
      expect(saved!.title, 'Status');
      expect(saved.command, 'git status');
      expect(prefs.getString(keyFor('ws-1', saved.id)), isNotNull);

      final reopened = TerminalCommandStore(prefs, 'ws-1');
      final listed = reopened.list();
      expect(listed, hasLength(1));
      expect(listed.single.id, saved.id);
      expect(listed.single.title, 'Status');
      expect(listed.single.command, 'git status');
    });

    test('keeps the stored row as plain text JSON', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      final saved = await store.save(title: 'Log', command: 'git log -1');
      final raw = prefs.getString(keyFor('ws-1', saved!.id))!;
      final decoded = jsonDecode(raw) as Map<String, Object?>;
      expect(decoded['title'], 'Log');
      expect(decoded['command'], 'git log -1');
    });

    test('lists newest first', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      await store.save(title: 'first', command: 'one');
      await store.save(title: 'second', command: 'two');
      await store.save(title: 'third', command: 'three');
      expect(store.list().map((c) => c.title).toList(), [
        'third',
        'second',
        'first',
      ]);
    });

    test('updates an existing command in place', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      final saved = await store.save(title: 'Old', command: 'one');
      final updated = await store.save(
        title: 'New',
        command: 'two',
        id: saved!.id,
      );
      expect(updated, isNotNull);
      expect(updated!.id, saved.id);
      final listed = store.list();
      expect(listed, hasLength(1));
      expect(listed.single.title, 'New');
      expect(listed.single.command, 'two');
    });

    test('rejects invalid drafts without touching storage', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      expect(await store.save(title: '', command: 'ls'), isNull);
      expect(await store.save(title: 'x', command: '   '), isNull);
      expect(await store.save(title: 'x', command: 'ls\nrm -rf /'), isNull);
      expect(await store.save(title: 'x', command: 'ls\u001b[2J'), isNull);
      expect(await store.save(title: 'x' * 61, command: 'ls'), isNull);
      expect(await store.save(title: 'x', command: 'a' * 2001), isNull);
      expect(await store.save(title: 'x', command: 'ls', id: '  '), isNull);
      expect(store.list(), isEmpty);
      expect(
        prefs.getKeys().where((k) => k.startsWith('terminal.command.v1.')),
        isEmpty,
      );
    });

    test('save is a no-op once the caller is inactive', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      final saved = await store.save(
        title: 'x',
        command: 'ls',
        active: () => false,
      );
      expect(saved, isNull);
      expect(store.list(), isEmpty);
    });
  });

  group('workspace isolation', () {
    test('each workspace only sees its own commands', () async {
      final a = TerminalCommandStore(prefs, 'ws-a');
      final b = TerminalCommandStore(prefs, 'ws-b');
      await a.save(title: 'A', command: 'echo a');
      await b.save(title: 'B', command: 'echo b');

      expect(a.list().map((c) => c.title), ['A']);
      expect(b.list().map((c) => c.title), ['B']);
    });

    test(
      'two dialogs share the workspace cap under concurrent saves',
      () async {
        final stores = [
          TerminalCommandStore(prefs, 'same'),
          TerminalCommandStore(prefs, 'same'),
        ];
        final saved = await Future.wait([
          for (var i = 0; i < 34; i++)
            stores[i % 2].save(title: 'title $i', command: 'echo $i'),
        ]);
        expect(saved.whereType<TerminalCommand>(), hasLength(30));
        expect(stores.first.list().map((c) => c.id).toSet(), hasLength(30));
      },
    );

    test('the 30-command cap is per workspace', () async {
      final a = TerminalCommandStore(prefs, 'ws-a');
      final b = TerminalCommandStore(prefs, 'ws-b');
      for (var i = 0; i < terminalCommandMaxCount; i++) {
        expect(await a.save(title: 'cmd $i', command: 'echo $i'), isNotNull);
      }
      expect(await a.save(title: 'overflow', command: 'echo nope'), isNull);
      expect(b.list(), isEmpty);
      expect(await b.save(title: 'other', command: 'echo other'), isNotNull);
      expect(a.list(), hasLength(terminalCommandMaxCount));
    });

    test('an old editor cannot recreate a command after deletion', () async {
      final first = TerminalCommandStore(prefs, 'w');
      final second = TerminalCommandStore(prefs, 'w');
      final saved = await first.save(title: 'One', command: 'echo one');
      expect(await second.deleteCommand(saved!.id), isTrue);
      expect(
        await first.save(id: saved.id, title: 'Two', command: 'echo two'),
        isNull,
      );
      expect(second.list(), isEmpty);
    });
    test('another workspace cannot delete a command by id', () async {
      final a = TerminalCommandStore(prefs, 'ws-a');
      final saved = await a.save(title: 'A', command: 'echo a');
      final b = TerminalCommandStore(prefs, 'ws-b');
      expect(await b.deleteCommand(saved!.id), isFalse);
      expect(a.list(), hasLength(1));
    });
  });

  group('corrupt and unsafe rows', () {
    setUp(() async {
      prefs.setString(
        'terminal.command.v1.${base64Url.encode(utf8.encode('ws-1'))}.broken-json',
        '{not json',
      );
      prefs.setString(
        'terminal.command.v1.${base64Url.encode(utf8.encode('ws-1'))}.missing-fields',
        jsonEncode({'id': 'missing-fields'}),
      );
      prefs.setString(
        'terminal.command.v1.${base64Url.encode(utf8.encode('ws-1'))}.unsafe',
        jsonEncode({
          'id': 'unsafe',
          'title': 'sneaky',
          'command': 'ls\u001b[2Krm -rf /',
        }),
      );
      prefs.setString(
        'terminal.command.v1.${base64Url.encode(utf8.encode('ws-1'))}.newline',
        jsonEncode({'id': 'newline', 'title': 'n', 'command': 'ls\nrm'}),
      );
      prefs.setString(
        'terminal.command.v1.${base64Url.encode(utf8.encode('ws-1'))}.too-long',
        jsonEncode({'id': 'too-long', 'title': 't', 'command': 'a' * 2001}),
      );
      await Future<void>.delayed(Duration.zero);
    });

    test('list skips them and keeps the good rows', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      expect(store.list(), isEmpty);
      final saved = await store.save(title: 'Good', command: 'git status');
      expect(saved, isNotNull);
      final listed = store.list();
      expect(listed.map((c) => c.title), ['Good']);
    });

    test('skipped rows are left on disk, not deleted', () {
      final store = TerminalCommandStore(prefs, 'ws-1');
      store.list();
      expect(
        prefs.containsKey(
          'terminal.command.v1.${base64Url.encode(utf8.encode('ws-1'))}.broken-json',
        ),
        isTrue,
      );
      expect(
        prefs.containsKey(
          'terminal.command.v1.${base64Url.encode(utf8.encode('ws-1'))}.unsafe',
        ),
        isTrue,
      );
    });

    test('unsafe rows do not count toward the 30-command cap', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      for (var i = 0; i < terminalCommandMaxCount; i++) {
        expect(await store.save(title: 'c$i', command: 'echo $i'), isNotNull);
      }
      expect(store.list(), hasLength(terminalCommandMaxCount));
      expect(await store.save(title: 'extra', command: 'echo x'), isNull);
    });
  });

  group('delete', () {
    test('removes the command for the store and for a reopen', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      final saved = await store.save(title: 'Doomed', command: 'echo bye');
      expect(await store.deleteCommand(saved!.id), isTrue);
      expect(store.list(), isEmpty);
      expect(prefs.containsKey(keyFor('ws-1', saved.id)), isFalse);
      expect(TerminalCommandStore(prefs, 'ws-1').list(), isEmpty);
    });

    test('is false for unknown or blank ids', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      expect(await store.deleteCommand('nope'), isFalse);
      expect(await store.deleteCommand('   '), isFalse);
    });

    test('only removes the target row', () async {
      final store = TerminalCommandStore(prefs, 'ws-1');
      final one = await store.save(title: 'one', command: 'echo 1');
      final two = await store.save(title: 'two', command: 'echo 2');
      expect(await store.deleteCommand(one!.id), isTrue);
      expect(store.list().map((c) => c.id), [two!.id]);
    });
  });
}
