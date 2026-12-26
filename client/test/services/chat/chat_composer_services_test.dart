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
}
