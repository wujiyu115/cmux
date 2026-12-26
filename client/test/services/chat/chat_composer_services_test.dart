import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_composer_services.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/quick_open/quick_open_index.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'global and scoped prompt templates cannot delete another workspace draft',
    () async {
      SharedPreferences.setMockInitialValues({});
      const a = ChatComposerServices('a'), b = ChatComposerServices('b');
      const shared = {
        'scope': 'global',
        'id': '',
        'title': 'Review',
        'body': 'Review the changes',
      };
      const private = {
        'scope': 'workspace',
        'title': 'Test',
        'body': 'Run local checks',
      };
      await Future.wait([a.save(shared), a.save(private)]);
      final list = await a.templates();
      expect(list.map((v) => v['title']), ['Test', 'Review']);
      expect((await b.templates()).single['title'], 'Review');
      expect(await b.save({...list.first, 'body': ''}), isFalse);
      expect(
        await a.save({...list.first, 'body': ''}, active: () => false),
        isFalse,
      );
      expect(await a.save({...list.first, 'body': ''}), isTrue);
      expect(await a.save({...private, 'body': 'x' * 8193}), isFalse);
      expect(await a.save({...private, 'scope': 'other'}), isFalse);
      expect((await a.templates()).single['title'], 'Review');
    },
  );
  test(
    'mentions reuse the index, return relative paths, filter secrets and cap replies',
    () async {
      final d = await Directory.systemTemp.createTemp('tp-mentions-');
      addTearDown(() => d.delete(recursive: true));
      await Directory('${d.path}/src').create();
      for (var i = 0; i < 25; i++) {
        await File('${d.path}/src/f$i.txt').writeAsString('x');
      }
      await File('${d.path}/.env.local').writeAsString('hidden');
      final fs = LocalFilesystem();
      final services = AgentCliSessionService(
        resolveContext: (target) async => RuntimeContext(
          target: target,
          filesystem: fs,
          home: d.path,
          cwd: d.path,
          appDataRoot: d.path,
          paths: AppPaths(d.path),
        ),
      );
      var reads = 0;
      final index = QuickOpenIndexRegistry(
        lister: (path) {
          reads++;
          return fs.listDirRecursive(path);
        },
      );
      Future<List<String>> search(String q) => ChatComposerServices.search(
        services,
        RuntimeTarget.local(),
        d.path,
        q,
        registry: index,
      );
      expect(await search('.env'), isEmpty);
      final count = reads;
      final matches = await search('src');
      expect(matches, hasLength(20));
      expect(matches, contains('src/'));
      expect(matches.every((p) => p.startsWith('src/')), isTrue);
      expect(await search('f22'), ['src/f22.txt']);
      expect(reads, count);
    },
  );

  group('prompt template recent usage', () {
    Future<Map<String, String>> create(
      ChatComposerServices services,
      String scope,
      String title,
      String body,
    ) async {
      expect(
        await services.save({
          'scope': scope,
          'id': '',
          'title': title,
          'body': body,
        }),
        isTrue,
      );
      final list = await services.templates();
      return list.firstWhere((t) => t['title'] == title && t['scope'] == scope);
    }

    test('orders recents first, isolated per workspace and scope', () async {
      SharedPreferences.setMockInitialValues({
        'chat.templates.v1.ws.a': jsonEncode([
          {'id': 'dup', 'title': 'WS', 'body': 'workspace body'},
        ]),
        'chat.templates.v1.global': jsonEncode([
          {'id': 'dup', 'title': 'GL', 'body': 'global body'},
        ]),
      });
      const a = ChatComposerServices('a'), b = ChatComposerServices('b');

      await a.markUsed('workspace', 'dup', active: () => true);
      var list = await a.templates();
      expect(
        list.where((t) => t['scope'] == 'workspace').single['lastUsed'],
        '0',
      );
      expect(
        list
            .where((t) => t['scope'] == 'global')
            .single
            .containsKey('lastUsed'),
        isFalse,
      );
      expect(
        (await b.templates()).where((t) => t.containsKey('lastUsed')),
        isEmpty,
        reason: 'recent usage is isolated per workspace',
      );

      await a.markUsed('global', 'dup', active: () => true);
      list = await a.templates();
      expect(list.where((t) => t['scope'] == 'global').single['lastUsed'], '0');
      expect(
        list.where((t) => t['scope'] == 'workspace').single['lastUsed'],
        '1',
      );

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('chat.templates.recent.v1.ws.a')!;
      expect(raw, isNot(contains('body')));
      final decoded = (jsonDecode(raw) as List).cast<Map>();
      expect(
        decoded.map((r) => {...r.keys.cast<String>()}),
        everyElement({'scope', 'id'}),
      );
      expect(prefs.getString('chat.templates.recent.v1.ws.b'), isNull);
    });

    test('deleting a template clears its recent reference', () async {
      SharedPreferences.setMockInitialValues({});
      const services = ChatComposerServices('a');
      final first = await create(services, 'workspace', 'First', 'body one');
      final second = await create(services, 'workspace', 'Second', 'body two');
      await services.markUsed('workspace', first['id']!, active: () => true);
      await services.markUsed('workspace', second['id']!, active: () => true);

      expect(await services.save({...first, 'body': ''}), isTrue);
      final prefs = await SharedPreferences.getInstance();
      final recent = prefs.getString('chat.templates.recent.v1.ws.a')!;
      expect(recent, isNot(contains(first['id']!)));
      expect(recent, contains(second['id']!));
      final list = await services.templates();
      expect(list.single['id'], second['id']);
      expect(list.single['lastUsed'], '0');
    });

    test(
      'rejects polluted ids, stale scopes, inactive calls and bad data',
      () async {
        final longId = 'x' * 500;
        SharedPreferences.setMockInitialValues({
          'chat.templates.v1.ws.a': jsonEncode([
            {'id': 'real', 'title': 'Real', 'body': 'keep me'},
          ]),
          'chat.templates.v1.global': jsonEncode([
            {'id': 'greal', 'title': 'Global Real', 'body': 'global body'},
          ]),
          'chat.templates.recent.v1.ws.a': jsonEncode([
            {'scope': 'workspace', 'id': 'real', 'body': 'leak'},
            {'scope': 'global', 'id': 'greal'},
            {'scope': 'workspace', 'id': 'ghost'},
            {'scope': 'global', 'id': 'ghost'},
            'garbage',
            {'scope': 'other', 'id': 'real'},
            {'scope': 'workspace', 'id': longId},
            {'scope': 'workspace', 'id': ' real'},
            42,
          ]),
        });
        const services = ChatComposerServices('a');

        await services.markUsed('workspace', 'missing', active: () => true);
        await services.markUsed('workspace', 'real', active: () => false);
        await services.markUsed('workspace', longId, active: () => true);
        await services.markUsed('other', 'real', active: () => true);
        await services.markUsed('workspace', ' real', active: () => true);
        await services.markUsed('workspace', '', active: () => true);

        final prefs = await SharedPreferences.getInstance();
        final stored = prefs.getString('chat.templates.recent.v1.ws.a')!;
        expect(stored, isNot(contains('leak')));
        final rows = (jsonDecode(stored) as List).cast<Map>();
        expect(rows.map((r) => '${r['scope']}:${r['id']}').toSet(), {
          'workspace:real',
          'global:greal',
        });
        expect(rows.any((r) => r.containsKey('body')), isFalse);

        await services.markUsed('workspace', 'real', active: () => true);
        final after =
            (jsonDecode(prefs.getString('chat.templates.recent.v1.ws.a')!)
                    as List)
                .cast<Map>();
        expect(after.first, {'scope': 'workspace', 'id': 'real'});
        expect(after.length, 2);
        final list = await services.templates();
        expect(
          list.firstWhere(
            (t) => t['scope'] == 'workspace' && t['id'] == 'real',
          )['lastUsed'],
          '0',
        );
        expect(list.firstWhere((t) => t['scope'] == 'global')['lastUsed'], '1');
      },
    );

    test('bounds recent references and drops missing templates', () async {
      SharedPreferences.setMockInitialValues({
        'chat.templates.v1.ws.a': jsonEncode([
          for (var i = 0; i < 50; i++)
            {'id': 'w$i', 'title': 'T$i', 'body': 'body$i'},
        ]),
        'chat.templates.recent.v1.ws.a': jsonEncode([
          for (var i = 0; i < 60; i++) {'scope': 'workspace', 'id': 'w$i'},
        ]),
      });
      const services = ChatComposerServices('a');
      await services.markUsed('workspace', 'w20', active: () => true);
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString('chat.templates.recent.v1.ws.a')!;
      final rows = (jsonDecode(stored) as List).cast<Map>();
      expect(rows.length, 50);
      expect(rows.first, {'scope': 'workspace', 'id': 'w20'});
      expect(rows.any((r) => r['id'] == 'w50'), isFalse);
      expect(stored, isNot(contains('body')));
    });

    test('survives corrupted recents storage and concurrent writes', () async {
      SharedPreferences.setMockInitialValues({
        'chat.templates.v1.ws.a': jsonEncode([
          {'id': 't1', 'title': 'T1', 'body': 'one'},
          {'id': 't2', 'title': 'T2', 'body': 'two'},
          {'id': 't3', 'title': 'T3', 'body': 'three'},
        ]),
        'chat.templates.recent.v1.ws.a': '{not json',
      });
      const services = ChatComposerServices('a');
      expect((await services.templates()).map((t) => t['id']), [
        't1',
        't2',
        't3',
      ]);
      await services.markUsed('workspace', 't1', active: () => true);
      expect(
        (await services.templates()).firstWhere(
          (t) => t['id'] == 't1',
        )['lastUsed'],
        '0',
      );

      await Future.wait([
        services.markUsed('workspace', 't1', active: () => true),
        services.markUsed('workspace', 't2', active: () => true),
        services.markUsed('workspace', 't3', active: () => true),
        services.save({
          'scope': 'workspace',
          'id': '',
          'title': 'T4',
          'body': 'four',
        }),
      ]);
      final stored =
          (jsonDecode(
                    (await SharedPreferences.getInstance()).getString(
                      'chat.templates.recent.v1.ws.a',
                    )!,
                  )
                  as List)
              .cast<Map>();
      expect(stored.map((r) => r['id']).toSet(), {'t1', 't2', 't3'});
      expect(stored.length, 3);
      expect((await services.templates()).length, 4);
    });
  });
}
