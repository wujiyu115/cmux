import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../utils/logging/logger.dart';
import '../io/filesystem.dart';
import '../io/local_filesystem.dart';
import '../storage/app_storage.dart';

/// Directory (under the app data root) holding persisted terminal scrollback.
const String terminalScrollbackDirName = 'terminal-scrollback';

/// Default byte cap for one persisted scrollback stream.
const int kDefaultScrollbackPersistBytes = 256 * 1024;

/// Default line cap for one persisted scrollback stream. The caller clamps the
/// user's `terminalScrollbackLines` preference into `[min, kDefault...]`.
const int kDefaultScrollbackPersistLines = 5000;

/// Minimum line cap still worth persisting.
const int kMinScrollbackPersistLines = 200;

/// Trailer fed to the engine after replaying saved bytes so a stream that ended
/// inside a full-screen / SGR / hidden-cursor state cannot leave the fresh
/// shell stuck there. No newline: it must not add a blank line to history.
final Uint8List terminalScrollbackResyncSuffix = Uint8List.fromList(
  utf8.encode('\x1b[0m\x1b[?1049l\x1b[?25h'),
);

const String _magic = 'TPSB1';
const int _formatVersion = 1;

/// Bounded, line-aware byte accumulator for one terminal's raw PTY output.
///
/// Trimming always cuts at a newline boundary at the front so the retained
/// stream never starts mid-escape-sequence or mid-line, and both a byte cap and
/// a line cap are enforced.
final class TerminalScrollbackBuffer {
  TerminalScrollbackBuffer({required this.maxBytes, required this.maxLines})
    : assert(maxBytes > 0),
      assert(maxLines > 0);

  final int maxBytes;
  final int maxLines;

  Uint8List _data = Uint8List(0);
  int _start = 0;
  int _end = 0;

  int get length => _end - _start;
  bool get isEmpty => _end == _start;
  bool get isNotEmpty => _end > _start;

  /// Number of complete/partial lines (newline count) currently held.
  int get lineCount {
    var count = 0;
    for (var i = _start; i < _end; i++) {
      if (_data[i] == 0x0A) count++;
    }
    return count;
  }

  void add(List<int> chunk) {
    if (chunk.isEmpty) return;
    // A chunk larger than the whole budget: keep only its tail.
    if (chunk.length >= maxBytes) {
      final source = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      _data = Uint8List(maxBytes + 64);
      final tailStart = source.length - maxBytes;
      _data.setRange(0, maxBytes, source, tailStart);
      _start = 0;
      _end = maxBytes;
      // Align the retained tail to a line boundary like every other trim so it
      // never begins mid-line / mid-sequence.
      final newline = _indexOfNewline(_start, _end);
      if (newline >= 0 && newline + 1 < _end) _start = newline + 1;
      _trim();
      return;
    }
    _ensureCapacity(chunk.length);
    _data.setRange(_end, _end + chunk.length, chunk);
    _end += chunk.length;
    _trim();
  }

  Uint8List toBytes() => Uint8List.fromList(_data.sublist(_start, _end));

  void clear() {
    _data = Uint8List(0);
    _start = 0;
    _end = 0;
  }

  void _ensureCapacity(int extra) {
    if (_data.length - _end >= extra) return;
    if (_start > 0) {
      final len = _end - _start;
      final compacted = Uint8List(
        len + extra + 64 > _data.length ? len + extra + 64 : _data.length,
      );
      compacted.setRange(0, len, _data, _start);
      _data = compacted;
      _start = 0;
      _end = len;
      return;
    }
    final needed = _end + extra + 64;
    final next = Uint8List(
      needed > _data.length * 2 ? needed : _data.length * 2,
    );
    next.setRange(0, _end, _data);
    _data = next;
  }

  void _trim() {
    if (length > maxBytes) {
      final floor = _end - maxBytes;
      final newline = _indexOfNewline(floor, _end);
      _start = newline >= 0 ? newline + 1 : floor;
    }
    while (lineCount > maxLines && _start < _end) {
      final newline = _indexOfNewline(_start, _end);
      if (newline < 0) break;
      _start = newline + 1;
    }
  }

  int _indexOfNewline(int from, int to) {
    for (var i = from; i < to; i++) {
      if (_data[i] == 0x0A) return i;
    }
    return -1;
  }
}

/// Persistence backend for bounded terminal scrollback streams keyed by a
/// stable pane/launch key.
abstract interface class TerminalScrollbackStore {
  /// Saved raw bytes for [key], or null when absent, blank, or corrupt.
  Future<Uint8List?> load(String key);

  /// Atomically replace [key]'s stream with [bytes] (blank/empty clears it).
  Future<void> save(String key, List<int> bytes);

  /// Drop [key]'s stream.
  Future<void> delete(String key);

  /// On-disk (or logical) location of [key], for diagnostics and tests.
  String pathFor(String key);
}

/// File-backed store writing one bounded stream per key under [rootPath].
///
/// On-disk layout: `<rootPath>/<slug>_<sha1-16>.scrollback`, containing a
/// single header line plus base64 payload:
///
///     TPSB1 1 <byteLength> <crc32Hex>
///     <base64>
///
/// Writes go through [Filesystem.atomicWrite] so a crash can only leave a
/// previous complete file behind, never a half-written one. Anything that fails
/// header/length/CRC validation is treated as stale/corrupt: deleted, never
/// replayed.
final class FileTerminalScrollbackStore implements TerminalScrollbackStore {
  FileTerminalScrollbackStore({required Filesystem fs, required this.rootPath})
    : _fs = fs;

  final Filesystem _fs;
  final String rootPath;

  static const String _extension = '.scrollback';

  @override
  String pathFor(String key) {
    final digest = sha1.convert(utf8.encode(key)).toString();
    return p.join(
      rootPath,
      '${_slug(key)}_${digest.substring(0, 16)}$_extension',
    );
  }

  @override
  Future<Uint8List?> load(String key) async {
    final path = pathFor(key);
    try {
      final text = await _fs.readString(path);
      if (text == null) return null;
      final bytes = _decode(text);
      if (bytes == null) {
        appLogger.w(
          '[terminal] discarding unreadable scrollback file (${p.basename(path)})',
        );
        await _discard(path);
        return null;
      }
      if (bytes.isEmpty) return null;
      return bytes;
    } on Object catch (error) {
      appLogger.w('[terminal] scrollback load failed: $error');
      return null;
    }
  }

  @override
  Future<void> save(String key, List<int> bytes) async {
    if (bytes.isEmpty) {
      await delete(key);
      return;
    }
    final payload = Uint8List.fromList(bytes);
    final header =
        '$_magic $_formatVersion ${payload.length} '
        '${_crc32(payload).toRadixString(16)}';
    final content = '$header\n${base64.encode(payload)}\n';
    await _fs.atomicWrite(pathFor(key), content);
  }

  @override
  Future<void> delete(String key) async => _discard(pathFor(key));

  Future<void> _discard(String path) async {
    try {
      await _fs.removeRecursive(path);
    } on Object catch (error) {
      appLogger.w('[terminal] scrollback delete failed: $error');
    }
  }

  Uint8List? _decode(String text) {
    final newline = text.indexOf('\n');
    if (newline < 0) return null;
    final header = text.substring(0, newline).trim().split(' ');
    if (header.length != 4 || header[0] != _magic) return null;
    final version = int.tryParse(header[1]);
    if (version != _formatVersion) return null;
    final expectedLength = int.tryParse(header[2]);
    final expectedCrc = int.tryParse(header[3], radix: 16);
    if (expectedLength == null || expectedLength <= 0) return null;
    if (expectedCrc == null) return null;
    final List<int> bytes;
    try {
      bytes = base64.decode(text.substring(newline + 1).trim());
    } on FormatException {
      return null;
    }
    if (bytes.length != expectedLength) return null;
    if (_crc32(bytes) != expectedCrc) return null;
    return Uint8List.fromList(bytes);
  }

  String _slug(String key) {
    final buffer = StringBuffer();
    for (final rune in key.runes) {
      final isSafe =
          (rune >= 0x30 && rune <= 0x39) ||
          (rune >= 0x41 && rune <= 0x5A) ||
          (rune >= 0x61 && rune <= 0x7A) ||
          rune == 0x2D ||
          rune == 0x5F;
      buffer.writeCharCode(isSafe ? rune : 0x5F);
      if (buffer.length >= 32) break;
    }
    final slug = buffer.toString();
    return slug.isEmpty ? 'pane' : slug;
  }
}

/// In-memory store for tests and non-filesystem hosts.
final class MemoryTerminalScrollbackStore implements TerminalScrollbackStore {
  final Map<String, Uint8List> streams = <String, Uint8List>{};
  int saveCount = 0;

  @override
  String pathFor(String key) => 'memory://terminal-scrollback/$key';

  @override
  Future<Uint8List?> load(String key) async {
    final bytes = streams[key];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  @override
  Future<void> save(String key, List<int> bytes) async {
    saveCount++;
    if (bytes.isEmpty) {
      streams.remove(key);
      return;
    }
    streams[key] = Uint8List.fromList(bytes);
  }

  @override
  Future<void> delete(String key) async {
    streams.remove(key);
  }
}

/// Store rooted at the app data directory, or null when no app data root is
/// bound yet (early startup, plain unit tests).
///
/// Prefers [AppPathsBootstrapper] (always host-local) so pane output captured
/// from Windows / WSL / SSH panes lands in this machine's app data, even while
/// the active storage context points at a remote workspace.
TerminalScrollbackStore? defaultTerminalScrollbackStore({
  Filesystem? fs,
  String? rootPath,
}) {
  if (rootPath != null) {
    final context = AppPaths.pathContextForDataRoot(rootPath);
    return FileTerminalScrollbackStore(
      fs: fs ?? LocalFilesystem(pathContext: context),
      rootPath: rootPath,
    );
  }
  if (AppPathsBootstrapper.isInitialized) {
    final base = AppPathsBootstrapper.current.basePath;
    final context = AppPaths.pathContextForDataRoot(base);
    return FileTerminalScrollbackStore(
      fs: fs ?? LocalFilesystem(pathContext: context),
      rootPath: context.join(base, terminalScrollbackDirName),
    );
  }
  if (AppStorage.isInstalled) {
    final base = AppStorage.paths.basePath;
    final context = AppPaths.pathContextForDataRoot(base);
    return FileTerminalScrollbackStore(
      fs: fs ?? AppStorage.fs,
      rootPath: context.join(base, terminalScrollbackDirName),
    );
  }
  return null;
}

/// Stable key for one pane's persisted scrollback.
///
/// [explicitKey] wins when a caller already has a durable pane/session id. The
/// fallback is a launch fingerprint (runtime kind + working directory +
/// executable) so a shell re-opened in the same directory after a restart finds
/// its previous scrollback. Two live panes sharing a fingerprint share one
/// file; last writer wins.
String terminalScrollbackKey({
  String? explicitKey,
  required String workingDirectory,
  required String executable,
  String runtimeKind = '',
}) {
  final explicit = explicitKey?.trim() ?? '';
  if (explicit.isNotEmpty) {
    return explicit.startsWith('pane:') ? explicit : 'pane:$explicit';
  }
  return [
    'launch',
    runtimeKind.trim().toLowerCase(),
    workingDirectory.trim(),
    executable.trim(),
  ].join('|');
}

/// Drops an unterminated trailing escape sequence / partial UTF-8 code point
/// and appends [terminalScrollbackResyncSuffix], producing the exact byte
/// stream that should be fed into a fresh engine on replay.
Uint8List terminalScrollbackReplayPayload(List<int> saved) {
  final trimmed = sanitizeTerminalScrollbackTail(saved);
  final out = Uint8List(trimmed.length + terminalScrollbackResyncSuffix.length);
  out.setRange(0, trimmed.length, trimmed);
  out.setRange(trimmed.length, out.length, terminalScrollbackResyncSuffix);
  return out;
}

/// Truncates an incomplete trailing UTF-8 sequence and an unterminated trailing
/// escape sequence so replay cannot leave the engine mid-sequence.
Uint8List sanitizeTerminalScrollbackTail(List<int> bytes) {
  if (bytes.isEmpty) return Uint8List(0);
  var end = _stripIncompleteUtf8Tail(bytes, bytes.length);
  end = _stripIncompleteEscapeTail(bytes, end);
  if (end == bytes.length) {
    return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  }
  return Uint8List.fromList(bytes.sublist(0, end));
}

int _stripIncompleteUtf8Tail(List<int> bytes, int end) {
  var index = end - 1;
  var continuations = 0;
  while (index >= 0 && continuations < 3 && (bytes[index] & 0xC0) == 0x80) {
    index--;
    continuations++;
  }
  if (index < 0) return end;
  final lead = bytes[index];
  if ((lead & 0x80) == 0) return end;
  final int needed;
  if ((lead & 0xE0) == 0xC0) {
    needed = 2;
  } else if ((lead & 0xF0) == 0xE0) {
    needed = 3;
  } else if ((lead & 0xF8) == 0xF0) {
    needed = 4;
  } else {
    return index;
  }
  return end - index < needed ? index : end;
}

int _stripIncompleteEscapeTail(List<int> bytes, int end) {
  var esc = -1;
  for (var i = end - 1; i >= 0 && i >= end - 4096; i--) {
    if (bytes[i] == 0x1B) {
      esc = i;
      break;
    }
  }
  if (esc < 0) return end;
  if (esc + 1 >= end) return esc; // lone ESC
  final kind = bytes[esc + 1];
  var i = esc + 2;
  if (kind == 0x5B) {
    // CSI: parameter/intermediate bytes then one final byte 0x40..0x7E.
    while (i < end) {
      final b = bytes[i];
      if (b >= 0x40 && b <= 0x7E) return end;
      if (b < 0x20 || b > 0x3F) return esc; // malformed → drop it
      i++;
    }
    return esc;
  }
  if (kind == 0x5D ||
      kind == 0x50 ||
      kind == 0x58 ||
      kind == 0x5E ||
      kind == 0x5F) {
    // OSC / DCS / SOS / PM / APC: terminated by BEL or ST (ESC \).
    while (i < end) {
      final b = bytes[i];
      if (b == 0x07) return end;
      if (b == 0x1B && i + 1 < end && bytes[i + 1] == 0x5C) return end;
      i++;
    }
    return esc;
  }
  if (kind == 0x28 || kind == 0x29 || kind == 0x23 || kind == 0x2A) {
    // Charset designation / DEC special graphics: needs one more byte.
    return i < end ? end : esc;
  }
  return end;
}

Uint32List? _crcTable;

int _crc32(List<int> bytes) {
  final table = _crcTable ??= _buildCrcTable();
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc = (crc >>> 8) ^ table[(crc ^ (byte & 0xFF)) & 0xFF];
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

Uint32List _buildCrcTable() {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    }
    table[n] = c;
  }
  return table;
}
