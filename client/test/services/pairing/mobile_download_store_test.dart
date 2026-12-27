import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/pairing/mobile_download_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory documents;
  late Directory staging;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('tp_download_temp_');
    documents = await Directory.systemTemp.createTemp('tp_download_docs_');
    staging = Directory(
      '${tempRoot.path}${Platform.pathSeparator}$mobileDownloadStagingDirName',
    );
  });

  tearDown(() async {
    if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
    if (await documents.exists()) await documents.delete(recursive: true);
  });

  /// [ios] defaults to false here so the Documents tests exercise the desktop
  /// (macOS) fallback; pass `ios: true` for the document-picker path.
  MobileDownloadStore store({
    MethodChannel? channel,
    bool android = false,
    bool ios = false,
  }) {
    return MobileDownloadStore(
      channel: channel ?? const MethodChannel('test/unused'),
      temporaryDirectory: () async => tempRoot,
      documentsDirectory: () async => documents,
      android: android,
      ios: ios,
    );
  }

  /// Names of everything left in the staging directory, so a test can prove the
  /// publish left no export debris behind.
  Future<List<String>> stagingEntries() async {
    if (!await staging.exists()) return const [];
    final names = <String>[];
    await for (final entity in staging.list(followLinks: false)) {
      names.add(entity.path.substring(staging.path.length + 1));
    }
    return names;
  }

  test(
    'createPart stages a unique file inside the staging directory',
    () async {
      final made = <String>[];
      for (var i = 0; i < 5; i++) {
        final part = await store().createPart('report.pdf');
        expect(await part.exists(), isTrue);
        expect(part.parent.path, endsWith(mobileDownloadStagingDirName));
        made.add(part.path);
      }
      expect(made.toSet().length, made.length);
    },
  );

  test(
    'publish copies into Documents without overwriting and drops the part',
    () async {
      final target = store();
      final existing = File(
        '${documents.path}${Platform.pathSeparator}report.pdf',
      );
      await existing.writeAsString('keep me');

      final part = await target.createPart('report.pdf');
      await part.writeAsString('new bytes');

      final destination = await target.publish(part, 'report.pdf');

      expect(await part.exists(), isFalse);
      expect(destination, isNot(existing.path));
      expect(await File(destination).readAsString(), 'new bytes');
      expect(await existing.readAsString(), 'keep me');
    },
  );

  test(
    'publish keeps the staged part when the destination write fails',
    () async {
      final target = store();
      final part = await target.createPart('video.mp4');
      await part.writeAsString('payload');
      // 200 pre-existing same-named files exhaust the unique-name loop.
      for (var i = 0; i < 200; i++) {
        final name = i == 0 ? 'video.mp4' : 'video-$i.mp4';
        await File(
          '${documents.path}${Platform.pathSeparator}$name',
        ).writeAsString('');
      }

      await expectLater(
        target.publish(part, 'video.mp4'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await part.exists(), isTrue);
    },
  );

  test('a multibyte export name must fit a filesystem component', () {
    final exact = '${'文' * 84}.md';
    expect(MobileDownloadStore.validateFilename(exact), exact);
    expect(
      () => MobileDownloadStore.validateFilename('${'文' * 84}.pdf'),
      throwsArgumentError,
    );
    expect(
      () => MobileDownloadStore.validateFilename('${'🎨' * 61}.png'),
      throwsArgumentError,
    );
  });

  test('rejects unsafe filenames and parts outside staging', () async {
    final target = store();
    expect(
      () => MobileDownloadStore.validateFilename('../etc/passwd'),
      throwsArgumentError,
    );
    expect(() => MobileDownloadStore.validateFilename(''), throwsArgumentError);
    expect(
      () => MobileDownloadStore.validateFilename('.hidden'),
      throwsArgumentError,
    );

    final stray = File('${tempRoot.path}${Platform.pathSeparator}stray.part');
    await stray.writeAsString('x');
    await expectLater(target.publish(stray, 'stray.part'), throwsArgumentError);
    expect(await stray.exists(), isTrue);
  });

  test(
    'android publish routes through the channel and deletes the part',
    () async {
      const channel = MethodChannel('teampilot/mobile_downloads_test');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return 'Downloads/report.pdf';
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final target = store(channel: channel, android: true);
      final part = await target.createPart('report.pdf');
      await part.writeAsString('bytes');

      final destination = await target.publish(part, 'report.pdf');

      expect(destination, 'Downloads/report.pdf');
      expect(await part.exists(), isFalse);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'publish');
      expect((calls.single.arguments as Map)['filename'], 'report.pdf');
      expect((calls.single.arguments as Map)['path'], part.path);
    },
  );

  test(
    'android publish failure keeps the part and surfaces the error',
    () async {
      const channel = MethodChannel('teampilot/mobile_downloads_test_fail');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(
              code: 'invalid_source',
              message: 'rejected',
            );
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final target = store(channel: channel, android: true);
      final part = await target.createPart('clip.mp4');
      await part.writeAsString('bytes');

      await expectLater(
        target.publish(part, 'clip.mp4'),
        throwsA(isA<PlatformException>()),
      );
      expect(await part.exists(), isTrue);
    },
  );

  group('ios document picker export', () {
    const picked =
        '/private/var/mobile/Containers/Shared/AppGroup/Files/report.pdf';
    late List<MethodCall> calls;

    void mockChannel(
      String name,
      Future<Object?> Function(MethodCall) handler,
    ) {
      final channel = MethodChannel(name);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return handler(call);
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
    }

    setUp(() {
      calls = <MethodCall>[];
    });

    test('stages the part under the desired name, invokes the channel and '
        'cleans the staging export up', () async {
      mockChannel('teampilot/mobile_downloads_ios_ok', (_) async => picked);

      final target = store(
        channel: const MethodChannel('teampilot/mobile_downloads_ios_ok'),
        ios: true,
      );
      final part = await target.createPart('report.pdf');
      await part.writeAsString('large bytes');

      final destination = await target.publish(part, 'report.pdf');

      expect(destination, picked);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'publish');
      final args = calls.single.arguments as Map;
      expect(args['filename'], 'report.pdf');
      final stagedPath = args['path'] as String;
      // The picker exports the source under its own name, so the staged file
      // must already be named like the download and still live in staging.
      expect(stagedPath, endsWith('${Platform.pathSeparator}report.pdf'));
      expect(stagedPath, isNot(part.path));
      expect(stagedPath, contains(mobileDownloadStagingDirName));
      // Part and the staged export are both gone; nothing was written into
      // Documents because iOS never falls back to it.
      expect(await part.exists(), isFalse);
      expect(await File(stagedPath).exists(), isFalse);
      expect(await stagingEntries(), isEmpty);
      expect(await documents.list(followLinks: false).toList(), isEmpty);
    });

    test('keeps the received part on cancel and on native failure', () async {
      for (final code in ['cancelled', 'publish_failed']) {
        final channelName = 'teampilot/mobile_downloads_ios_$code';
        calls = <MethodCall>[];
        mockChannel(channelName, (_) async {
          throw PlatformException(code: code, message: code);
        });

        final target = store(channel: MethodChannel(channelName), ios: true);
        final part = await target.createPart('clip.mp4');
        await part.writeAsString('payload $code');

        await expectLater(
          target.publish(part, 'clip.mp4'),
          throwsA(isA<PlatformException>().having((e) => e.code, 'code', code)),
        );

        // The staged export was moved back to the part's original path.
        expect(await part.exists(), isTrue);
        expect(await part.readAsString(), 'payload $code');
        expect(await stagingEntries(), [
          part.path.split(Platform.pathSeparator).last,
        ]);
        await part.delete();
        expect(await documents.list(followLinks: false).toList(), isEmpty);
      }
    });

    test(
      'rejects a part outside staging before touching the channel',
      () async {
        mockChannel(
          'teampilot/mobile_downloads_ios_stray',
          (_) async => picked,
        );

        final target = store(
          channel: const MethodChannel('teampilot/mobile_downloads_ios_stray'),
          ios: true,
        );
        final stray = File(
          '${tempRoot.path}${Platform.pathSeparator}stray.part',
        );
        await stray.writeAsString('x');

        await expectLater(
          target.publish(stray, 'stray.part'),
          throwsArgumentError,
        );
        expect(calls, isEmpty);
        expect(await stray.exists(), isTrue);
      },
    );

    test('falls back to Documents only when no native channel exists', () async {
      // No mock handler registered: the channel throws MissingPluginException,
      // which means the host build has no native half at all.
      final target = store(
        channel: const MethodChannel('teampilot/mobile_downloads_ios_missing'),
        ios: true,
      );
      final part = await target.createPart('fallback.txt');
      await part.writeAsString('host bytes');

      final destination = await target.publish(part, 'fallback.txt');

      expect(await part.exists(), isFalse);
      expect(
        destination,
        '${documents.path}${Platform.pathSeparator}fallback.txt',
      );
      expect(await File(destination).readAsString(), 'host bytes');
      expect(await stagingEntries(), isEmpty);
    });
  });
}
