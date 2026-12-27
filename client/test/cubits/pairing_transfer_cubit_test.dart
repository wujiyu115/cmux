import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/pairing_transfer_cubit.dart';
import 'package:teampilot/services/pairing/mobile_download_store.dart';
import 'package:teampilot/services/pairing/upload_limits.dart';
import 'package:teampilot/services/pairing/upload_source.dart';

Future<void> until(bool Function() condition) async {
  for (var i = 0; i < 100 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 8));
  }
  expect(condition(), isTrue);
}

const MethodChannel _publishChannel = MethodChannel(
  'teampilot/mobile_downloads_transfer_test',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late Directory output;
  late MobileDownloadStore store;
  late bool online;
  late PairingTransferCubit cubit;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tp-transfer');
    output = await Directory('${temp.path}/documents').create();
    store = MobileDownloadStore(
      android: false,
      ios: true,
      temporaryDirectory: () async => temp,
      documentsDirectory: () async => output,
    );
    online = true;
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_publishChannel, null);
    await cubit.close();
    await temp.delete(recursive: true);
  });

  /// iOS store whose Files-picker export goes through [_publishChannel], so a
  /// test can inject the picker outcome.
  void useIosStore() {
    store = MobileDownloadStore(
      channel: _publishChannel,
      android: false,
      ios: true,
      temporaryDirectory: () async => temp,
      documentsDirectory: () async => output,
    );
  }

  void mockPublish(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_publishChannel, handler);
  }

  List<File> stagedFiles() {
    final staging = Directory('${temp.path}/$mobileDownloadStagingDirName');
    if (!staging.existsSync()) return const [];
    return staging.listSync(recursive: true).whereType<File>().toList();
  }

  Future<Map<String, Object?>> chunks(int offset) async => {
    'size': 8,
    'version': 'v1',
    'data': base64Encode([offset, offset + 1, offset + 2, offset + 3]),
  };

  PairingTransferCubit build(TransferRead read, {TransferUpload? send}) {
    cubit = PairingTransferCubit(
      store: store,
      online: (id) => online && id == 'pane-1',
      read: read,
      send: send ?? (_, _, _) async => '/host/out',
      pauseUpload: () {},
      cancelUpload: () {},
      discard: (_) {},
    );
    return cubit;
  }

  test(
    'download preserves offset through disconnect, cancels, and resumes',
    () async {
      final all = Uint8List.fromList(List.generate(300_000, (i) => i % 251));
      final offsets = <int>[];
      final gate = Completer<void>();
      var interrupted = false;
      build((id, parts, offset, version) async {
        expect(id, 'pane-1');
        expect(parts, ['nested', 'large.bin']);
        offsets.add(offset);
        if (offset == 0) {
          return {
            'size': all.length,
            'version': 'v1',
            'data': base64Encode(all.sublist(0, 131072)),
          };
        }
        if (!interrupted) {
          interrupted = true;
          await gate.future;
          throw StateError('Connection closed');
        }
        if (version != 'v1') throw StateError('File changed');
        final end = (offset + 131072).clamp(0, all.length);
        return {
          'size': all.length,
          'version': 'v1',
          'data': base64Encode(all.sublist(offset, end)),
        };
      });
      final running = cubit.download('pane-1', ['nested', 'large.bin']);
      await until(() => cubit.state.sent == 131072);
      online = false;
      cubit.connectionChanged();
      expect(cubit.state.phase, TransferPhase.offline);
      gate.complete();
      await until(() => cubit.state.phase == TransferPhase.offline);
      expect(cubit.state.total, all.length);
      online = true;
      cubit.connectionChanged();
      await running.timeout(const Duration(seconds: 5));
      await until(() => cubit.state.phase == TransferPhase.complete);
      expect(offsets, [0, 131072, 131072, 262144]);
      expect(await File('${output.path}/large.bin').readAsBytes(), all);
      await cubit.cancel();
      expect(cubit.state.phase, TransferPhase.idle);
    },
  );

  test('explicit pause keeps the partial byte boundary for resume', () async {
    final offsets = <int>[];
    final second = Completer<void>();
    var cnt = 0;
    build((id, parts, offset, version) async {
      offsets.add(offset);
      cnt++;
      if (cnt == 2) await second.future;
      return {
        'size': 8,
        'version': 'v',
        'data': base64Encode([offset, offset + 1, offset + 2, offset + 3]),
      };
    });
    final run = cubit.download('pane-1', ['f.bin']);
    await until(() => offsets.length == 2);
    cubit.pause();
    expect(cubit.state.phase, TransferPhase.pausing);
    second.complete();
    await run;
    expect(cubit.state.phase, TransferPhase.paused);
    expect(cubit.state.sent, 4);
    await cubit.resume();
    expect(cubit.state.phase, TransferPhase.complete);
    expect(offsets, [0, 4, 4]);
    expect(await File('${output.path}/f.bin').readAsBytes(), [
      0,
      1,
      2,
      3,
      4,
      5,
      6,
      7,
    ]);
  });

  test(
    'upload retains source progress, resumes once and rejects >16 GiB',
    () async {
      final source = File('${temp.path}/upload.bin');
      await source.writeAsBytes(List.filled(8, 7));
      final partial = await FileUploadSource.open(
        source.path,
        fileTransfer: true,
      );
      expect(partial.length, 8);
      await partial.close();
      final offsets = <int>[];
      final blocker = Completer<void>();
      var attempts = 0;
      build(
        (_, _, _, _) async => const {},
        send: (name, file, progress) async {
          attempts++;
          offsets.add(attempts == 1 ? 0 : 4);
          await file.seek(offsets.last);
          progress(offsets.last, file.length);
          if (attempts == 1) {
            await blocker.future;
            throw StateError('Connection closed');
          }
          final tail = await file.read(4);
          progress(offsets.last + tail.length, file.length);
          return '/host/uploads/$name';
        },
      );
      final run = cubit.upload('pane-1', 'upload.bin', source.path);
      await until(() => attempts == 1);
      cubit.pause();
      blocker.complete();
      await run;
      expect(cubit.state.phase, TransferPhase.paused);
      expect(cubit.state.sent, 0);
      await cubit.resume();
      expect(cubit.state.phase, TransferPhase.complete);
      expect(cubit.state.upload, isTrue);
      expect(offsets, [0, 4]);
      expect(cubit.state.total, 8);
      expect(pairingFileLimit, 16 << 30);
    },
  );

  test(
    'wrong pane, invalid remote offsets and cancel clear local staging',
    () async {
      final offsets = <String>[];
      final hold = Completer<void>();
      build((id, parts, offset, version) async {
        offsets.add(id);
        if (offset == 0) {
          return {
            'size': 1000000,
            'version': 'v',
            'data': base64Encode(List.filled(4, 1)),
          };
        }
        await hold.future;
        return {'size': 1000000, 'version': 'v', 'data': base64Encode([])};
      });
      expect(cubit.state.phase, TransferPhase.idle);
      await cubit.download('pane-2', ['file.bin']);
      expect(offsets, isEmpty);
      final running = cubit.download('pane-1', ['file.bin']);
      await until(() => offsets.isNotEmpty);
      await cubit.cancel();
      hold.complete();
      await running;
      expect(cubit.state.phase, TransferPhase.idle);
      expect(output.listSync(), isEmpty);
    },
  );

  test(
    'picker cancel pauses with staged bytes and resumes publish only',
    () async {
      useIosStore();
      final all = [0, 1, 2, 3, 4, 5, 6, 7];
      final offsets = <int>[];
      var published = 0;
      mockPublish((call) async {
        expect(call.method, 'publish');
        published++;
        if (published == 1) throw PlatformException(code: 'cancelled');
        return '/picked/out.bin';
      });
      build((id, parts, offset, version) {
        offsets.add(offset);
        return chunks(offset);
      });
      await cubit.download('pane-1', ['out.bin']);
      expect(cubit.state.phase, TransferPhase.paused);
      expect(cubit.state.name, 'out.bin');
      expect(cubit.state.sent, 8);
      expect(cubit.state.total, 8);
      expect(cubit.state.path, isNull);
      expect(published, 1);
      expect(offsets, [0, 4]);
      expect(stagedFiles().single.readAsBytesSync(), all);
      expect(output.listSync(), isEmpty);

      await cubit.resume();
      expect(cubit.state.phase, TransferPhase.complete);
      expect(cubit.state.path, '/picked/out.bin');
      expect(published, 2);
      expect(offsets, [0, 4]);
      expect(stagedFiles(), isEmpty);
      expect(output.listSync(), isEmpty);
    },
  );

  test('picker cancel keeps staging until an explicit cancel', () async {
    useIosStore();
    final offsets = <int>[];
    mockPublish((_) async => throw PlatformException(code: 'cancelled'));
    build((id, parts, offset, version) {
      offsets.add(offset);
      return chunks(offset);
    });
    await cubit.download('pane-1', ['out.bin']);
    expect(cubit.state.phase, TransferPhase.paused);
    expect(stagedFiles(), hasLength(1));
    await cubit.cancel();
    expect(cubit.state.phase, TransferPhase.idle);
    expect(cubit.state.path, isNull);
    expect(stagedFiles(), isEmpty);
    expect(output.listSync(), isEmpty);
    expect(offsets, [0, 4]);
  });

  test(
    'publish failure waits for resume and then retries publish only',
    () async {
      useIosStore();
      final offsets = <int>[];
      var published = 0;
      mockPublish((_) async {
        published++;
        if (published == 1) throw PlatformException(code: 'unavailable');
        return '/picked/out.bin';
      });
      build((id, parts, offset, version) {
        offsets.add(offset);
        return chunks(offset);
      });
      await cubit.download('pane-1', ['out.bin']);
      expect(cubit.state.phase, TransferPhase.failed);
      expect(cubit.state.path, isNull);
      expect(published, 1);
      expect(offsets, [0, 4]);
      expect(stagedFiles().single.readAsBytesSync(), [0, 1, 2, 3, 4, 5, 6, 7]);

      // No automatic retry and no repeated picker presentation, not even when
      // the connection comes back.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      online = false;
      cubit.connectionChanged();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      online = true;
      cubit.connectionChanged();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(published, 1);
      expect(cubit.state.phase, TransferPhase.failed);
      expect(offsets, [0, 4]);

      // The staged download only needs the local publish, so resume works
      // without the host connection.
      online = false;
      await cubit.resume();
      expect(cubit.state.phase, TransferPhase.complete);
      expect(cubit.state.path, '/picked/out.bin');
      expect(published, 2);
      expect(offsets, [0, 4]);
      expect(stagedFiles(), isEmpty);
      expect(output.listSync(), isEmpty);
    },
  );

  test('failed partial download restarts cleanly on resume', () async {
    useIosStore();
    final offsets = <int>[];
    mockPublish((_) async => '/picked/out.bin');
    build((id, parts, offset, version) {
      offsets.add(offset);
      if (offsets.length == 2) return Future.error(const FormatException());
      if (offsets.length == 3) {
        return Future.value({
          'size': 8,
          'version': 'v2',
          'data': base64Encode([0, 1, 2, 3, 4, 5, 6, 7]),
        });
      }
      return chunks(offset);
    });
    await cubit.download('pane-1', ['out.bin']);
    expect(cubit.state.phase, TransferPhase.failed);
    expect(cubit.state.sent, 4);
    expect(stagedFiles().single.lengthSync(), 4);

    await cubit.resume();
    expect(cubit.state.phase, TransferPhase.complete);
    expect(cubit.state.path, '/picked/out.bin');
    expect(offsets, [0, 4, 0]);
    expect(cubit.state.total, 8);
    expect(stagedFiles(), isEmpty);
  });
}
