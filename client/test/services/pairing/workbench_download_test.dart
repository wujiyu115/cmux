import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/io/filesystem.dart';
import 'package:teampilot/services/pairing/pairing_workbench_files.dart';

import '../../support/in_memory_filesystem.dart';

class _TimedFs extends InMemoryFilesystem {
  _TimedFs({DateTime? mtime}) : mtime = mtime ?? DateTime.utc(2024, 1, 1);

  DateTime mtime;
  int? sizeOverride;
  bool changeOnRead = false;
  int readCalls = 0;

  @override
  Future<FsStat> stat(String path) async {
    final base = await super.stat(path);
    if (!base.isFile) return base;
    return FsStat(
      kind: base.kind,
      size: sizeOverride ?? base.size,
      mtime: mtime,
    );
  }

  @override
  Future<List<int>?> readBytesRange(
    String path,
    int offset,
    int length,
  ) async {
    readCalls++;
    final bytes = await super.readBytesRange(path, offset, length);
    if (changeOnRead) {
      changeOnRead = false;
      mtime = mtime.add(const Duration(seconds: 1));
    }
    return bytes;
  }
}

List<int> _binary(int length) =>
    List<int>.generate(length, (i) => (i * 37 + 11) & 0xff);

Future<List<int>> _fetchAll(
  PairingWorkbenchFiles files,
  List<String> parts,
  int total,
  void Function() check,
) async {
  final out = <int>[];
  var offset = 0;
  String? version;
  String? seenVersion;
  while (offset <= total) {
    final chunk = await files.download(
      parts,
      offset: offset,
      version: version,
      check: check,
    );
    expect(chunk['size'], total);
    version = chunk['version'] as String;
    expect(version, isNotEmpty);
    seenVersion ??= version;
    expect(version, seenVersion);
    final data = base64Decode(chunk['data'] as String);
    if (offset == total) {
      expect(data, isEmpty);
      break;
    }
    expect(data, isNotEmpty);
    expect(
      data.length <= PairingWorkbenchFiles.downloadChunk,
      isTrue,
      reason: 'chunk at $offset must stay within the 256 KiB window',
    );
    out.addAll(data);
    offset += data.length;
  }
  expect(offset, total);
  return out;
}

void main() {
  const parts = ['big.bin'];

  test('binary downloads stream in <=256 KiB windows across boundaries', () async {
    for (final total in [
      PairingWorkbenchFiles.limit, // 128 KiB preview boundary
      PairingWorkbenchFiles.limit + 1,
      PairingWorkbenchFiles.downloadChunk, // exact 256 KiB
      PairingWorkbenchFiles.downloadChunk + 1,
      (300 << 10) + 7,
    ]) {
      final fs = _TimedFs();
      final content = _binary(total);
      await fs.writeBytes('/root/big.bin', content);
      final files = PairingWorkbenchFiles(fs, '/root');

      final first = await files.download(
        parts,
        offset: 0,
        version: null,
        check: () {},
      );
      final firstChunk = base64Decode(first['data'] as String);
      expect(firstChunk.length, total < 256 << 10 ? total : 256 << 10);
      expect(firstChunk, content.sublist(0, firstChunk.length));

      final assembled = await _fetchAll(files, parts, total, () {});
      expect(assembled, content);
      expect(fs.readCalls, greaterThan(0));
    }
  });

  test('nonzero offset requires the matching version', () async {
    final fs = _TimedFs();
    await fs.writeBytes('/root/big.bin', _binary(300 << 10));
    final files = PairingWorkbenchFiles(fs, '/root');
    final first = await files.download(
      parts,
      offset: 0,
      version: null,
      check: () {},
    );
    final version = first['version'] as String;
    const offset = PairingWorkbenchFiles.downloadChunk;

    await expectLater(
      files.download(parts, offset: offset, version: null, check: () {}),
      throwsFormatException,
    );
    await expectLater(
      files.download(parts, offset: offset, version: 'stale', check: () {}),
      throwsStateError,
    );

    // Newer mtime+size invalidates the previous version and starts a new one.
    fs.mtime = fs.mtime.add(const Duration(seconds: 2));
    await expectLater(
      files.download(parts, offset: offset, version: version, check: () {}),
      throwsStateError,
    );
    final fresh = await files.download(
      parts,
      offset: 0,
      version: null,
      check: () {},
    );
    expect(fresh['version'], isNot(version));
    final second = await files.download(
      parts,
      offset: offset,
      version: fresh['version'] as String,
      check: () {},
    );
    expect(
      base64Decode(second['data'] as String),
      _binary(300 << 10).sublist(offset),
    );
  });

  test('invalid offsets are rejected', () async {
    final fs = _TimedFs();
    await fs.writeBytes('/root/big.bin', _binary(100));
    final files = PairingWorkbenchFiles(fs, '/root');
    final version =
        (await files.download(parts, offset: 0, version: null, check: () {}))
            ['version'] as String;
    await expectLater(
      files.download(parts, offset: -1, version: version, check: () {}),
      throwsFormatException,
    );
    await expectLater(
      files.download(parts, offset: 101, version: version, check: () {}),
      throwsFormatException,
    );
    final eof = await files.download(
      parts,
      offset: 100,
      version: version,
      check: () {},
    );
    expect(base64Decode(eof['data'] as String), isEmpty);
    expect(eof['size'], 100);
    expect(eof['version'], version);
  });

  test('path validation, secrets, links, directories and size cap still apply', () async {
    final fs = _TimedFs();
    await fs.writeBytes('/root/big.bin', _binary(300 << 10));
    await fs.writeBytes('/root/.env', utf8.encode('secret'));
    await fs.writeBytes('/root/private.key', utf8.encode('secret'));
    await fs.writeBytes('/root/dir/inner.bin', _binary(10));
    await fs.writeBytes('/root/outside.bin', _binary(10));
    fs.symlinks['/root/link.bin'] = '/root/outside.bin';
    final files = PairingWorkbenchFiles(fs, '/root');

    for (final bad in [
      <String>[],
      ['.env'],
      ['private.key'],
      ['..'],
      ['dir/inner.bin'],
      [r'dir\inner.bin'],
      ['.git'],
      ['C:'],
      ['dir'],
      ['link.bin'],
    ]) {
      await expectLater(
        files.download(bad, offset: 0, version: null, check: () {}),
        throwsFormatException,
        reason: '$bad must be rejected',
      );
    }

    fs.sizeOverride = PairingWorkbenchFiles.downloadLimit + 1;
    await expectLater(
      files.download(parts, offset: 0, version: null, check: () {}),
      throwsFormatException,
    );
    fs.sizeOverride = PairingWorkbenchFiles.downloadLimit;
    final allowed = await files.download(
      parts,
      offset: 0,
      version: null,
      check: () {},
    );
    expect(allowed['size'], PairingWorkbenchFiles.downloadLimit);
  });

  test('expired subscriptions fail before and after IO', () async {
    final fs = _TimedFs();
    await fs.writeBytes('/root/big.bin', _binary(300 << 10));
    final files = PairingWorkbenchFiles(fs, '/root');

    await expectLater(
      files.download(
        parts,
        offset: 0,
        version: null,
        check: () => throw StateError('expired'),
      ),
      throwsStateError,
    );
    expect(fs.readCalls, 0);

    var calls = 0;
    await expectLater(
      files.download(
        parts,
        offset: 0,
        version: null,
        check: () {
          calls++;
          if (calls > 1) throw StateError('expired');
        },
      ),
      throwsStateError,
    );
    expect(calls, greaterThan(1));
    expect(fs.readCalls, 0, reason: 'post-resolution check must stop the read');

    var ok = 0;
    await files.download(
      parts,
      offset: 0,
      version: null,
      check: () => ok++,
    );
    expect(ok, greaterThanOrEqualTo(4));
  });

  test('identity change during the read is detected', () async {
    final fs = _TimedFs();
    await fs.writeBytes('/root/big.bin', _binary(300 << 10));
    final files = PairingWorkbenchFiles(fs, '/root');
    fs.changeOnRead = true;
    await expectLater(
      files.download(parts, offset: 0, version: null, check: () {}),
      throwsStateError,
    );
    expect(fs.readCalls, 1);
  });
}
