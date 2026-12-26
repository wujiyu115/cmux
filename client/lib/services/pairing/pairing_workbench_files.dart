import 'dart:convert';

import '../../models/runtime_target.dart';
import '../../utils/lock_pool.dart';
import '../io/filesystem.dart';
import '../session/launch_command_builder.dart';

/// Use the fixed launch directory for files and Git, even after a shell cd.
String pairingLaunchDirectory(RuntimeTarget target, String cwd) =>
    target.kind == RuntimeKind.wsl
    ? LaunchCommandBuilder.windowsPathToWsl(cwd) ?? cwd
    : cwd;

/// The root is the host's launch directory. The phone supplies components only.
/// Validate every ancestor, including links/junctions, on each read.
class PairingWorkbenchFiles {
  const PairingWorkbenchFiles(this.fs, this.root);
  final Filesystem fs;
  final String root;
  static const limit = 128 << 10;
  static const downloadChunk = 256 << 10;
  static const downloadLimit = 16 << 30;
  static final _writes = LockPool();

  static bool allowed(String name) {
    final lower = name.toLowerCase();
    return name.isNotEmpty &&
        name != '.' &&
        name != '..' &&
        !RegExp(r'[\\/:\x00-\x1f]').hasMatch(name) &&
        !name.endsWith('.') &&
        !name.endsWith(' ') &&
        !const {
          '.git',
          '.ssh',
          '.gnupg',
          '.aws',
          '.env',
          '.npmrc',
          '.netrc',
          '.kube',
          '.git-credentials',
        }.contains(lower) &&
        !lower.startsWith('.env.') &&
        !lower.endsWith('.pem') &&
        !lower.endsWith('.key');
  }

  Future<bool> canMention(List<String> parts) async {
    if (parts.isEmpty) return false;
    try {
      await _resolve(parts);
      return true;
    } on Object {
      return false;
    }
  }

  Future<String> _resolve(List<String> parts) async {
    final p = fs.pathContext;
    if (parts.length > 40 || !parts.every(allowed) || !p.isAbsolute(root)) {
      throw const FormatException();
    }
    final base = await fs.resolveSymlink(root);
    if (base == null || p.dirname(base) == base) throw const FormatException();
    var current = base;
    for (final name in parts) {
      final path = p.join(current, name);
      final stat = await fs.stat(path);
      if (stat.isSymlink) throw const FormatException();
      final resolved = await fs.resolveSymlink(path);
      if (resolved == null ||
          !p.equals(path, resolved) ||
          !p.isWithin(base, resolved)) {
        throw const FormatException();
      }
      current = resolved;
    }
    return current;
  }

  Future<void> save(
    List<String> parts,
    String original,
    String text,
    void Function() check,
  ) async {
    if (parts.isEmpty ||
        text.contains('\x00') ||
        utf8.encode(text).length > limit) {
      throw const FormatException();
    }
    final path = await _resolve(parts);
    // Compare and write together across subscriptions, including other phones.
    await _writes.synchronized(path, () async {
      check();
      if (await _resolve(parts) != path) throw StateError('File moved');
      final stat = await fs.stat(path);
      if (!stat.isFile || stat.size == null || stat.size! > limit) {
        throw const FormatException();
      }
      final bytes = await fs.readBytesRange(path, 0, limit + 1);
      if (bytes == null ||
          bytes.contains(0) ||
          bytes.length > limit ||
          utf8.decode(bytes) != original) {
        throw StateError('File changed');
      }
      final bom =
          bytes.length >= 3 &&
          bytes[0] == 0xef &&
          bytes[1] == 0xbb &&
          bytes[2] == 0xbf;
      final updated = bom ? '\ufeff$text' : text;
      if (utf8.encode(updated).length > limit) throw const FormatException();
      check();
      if (text != original) await fs.atomicWrite(path, updated);
    });
  }

  /// Next chunk of a file larger than the preview limit, for the host
  /// downloader. Every ancestor is re-validated and the file identity
  /// (size + modified time) must stay stable across the read.
  Future<Map<String, Object?>> download(
    List<String> parts, {
    required int offset,
    required String? version,
    required void Function() check,
  }) async {
    if (parts.isEmpty || offset < 0) throw const FormatException();
    final p = fs.pathContext;
    check();
    final current = await _resolve(parts);
    check();
    final stat = await fs.stat(current);
    if (stat.isSymlink || stat.isDirectory || !stat.isFile) {
      throw const FormatException();
    }
    final size = stat.size;
    if (size == null || size < 0 || size > downloadLimit || offset > size) {
      throw const FormatException();
    }
    final currentVersion = _identity(stat);
    if (offset > 0) {
      if (version == null) throw const FormatException();
      if (version != currentVersion) throw StateError('File changed');
    }
    final remaining = size - offset;
    final length = remaining < downloadChunk ? remaining : downloadChunk;
    check();
    final bytes = length == 0
        ? const <int>[]
        : await fs.readBytesRange(current, offset, length);
    check();
    final again = await _resolve(parts);
    final after = await fs.stat(again);
    check();
    if (!p.equals(again, current) ||
        after.isSymlink ||
        !after.isFile ||
        _identity(after) != currentVersion) {
      throw StateError('File changed');
    }
    if (bytes == null || bytes.length != length) {
      throw StateError('File changed');
    }
    return {
      'size': size,
      'version': currentVersion,
      'data': base64Encode(bytes),
    };
  }

  static String _identity(FsStat stat) =>
      '${stat.size}:${stat.mtime?.microsecondsSinceEpoch ?? 0}';

  Future<Map<String, Object?>> read(List<String> parts) async {
    final current = await _resolve(parts);
    final stat = await fs.stat(current);
    if (stat.isDirectory) {
      final files =
          (await fs.listDir(
            current,
          )).where((file) => allowed(file.name)).toList()..sort(
            (a, b) => a.isDirectory == b.isDirectory
                ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
                : a.isDirectory
                ? -1
                : 1,
          );
      return {
        'items': [
          for (final file in files.take(1000))
            {'name': file.name, 'directory': file.isDirectory},
        ],
        'more': files.length > 1000,
      };
    }
    if (!stat.isFile || stat.size == null || stat.size! > limit) {
      throw const FormatException();
    }
    final bytes = await fs.readBytesRange(current, 0, stat.size!);
    if (bytes == null || bytes.contains(0) || bytes.length > limit) {
      throw const FormatException();
    }
    return {'text': utf8.decode(bytes)};
  }
}
