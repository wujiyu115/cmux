part of 'git_conflict_service.dart';

final _unsafe = RegExp(
  r'[\x00-\x1F\x7F\\:*?"<>|\uFFFD\u202A-\u202E\u2066-\u2069]',
);
final _reserved = RegExp(
  r'^(?:\.git|git~[0-9]+|(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\..*)?)$',
  caseSensitive: false,
);

bool isGitConflictPath(String name) =>
    !_unsafe.hasMatch(name) &&
    name
        .split('/')
        .every(
          (part) =>
              part.isNotEmpty &&
              !part.endsWith('.') &&
              !part.endsWith(' ') &&
              !_reserved.hasMatch(part),
        );

void checkGitConflictRoot(String root) {
  if (!p.isAbsolute(root) ||
      !p.equals(Directory(root).resolveSymbolicLinksSync(), root) ||
      FileSystemEntity.typeSync(root, followLinks: false) !=
          FileSystemEntityType.directory) {
    throw GitConflictFailure.unsupported;
  }
}

/// Only operate on a regular file reached via ordinary directories. Check
/// components separately so that a symlink back into the tree is rejected too.
File _file(String root, String name) {
  checkGitConflictRoot(root);
  if (!isGitConflictPath(name)) throw GitConflictFailure.unsupported;
  final parts = name.split('/');
  var path = root;
  for (var i = 0; i < parts.length; i++) {
    path = p.join(path, parts[i]);
    final expected = i == parts.length - 1
        ? FileSystemEntityType.file
        : FileSystemEntityType.directory;
    if (FileSystemEntity.typeSync(path, followLinks: false) != expected) {
      throw GitConflictFailure.unsupported;
    }
  }
  final file = File(path);
  if (!p.isWithin(root, path) ||
      !p.equals(file.resolveSymbolicLinksSync(), path)) {
    throw GitConflictFailure.unsupported;
  }
  return file;
}

class _GitConflictFile {
  _GitConflictFile._(
    this._root,
    this._name,
    this._digest,
    this._mode,
    this.text,
  );

  factory _GitConflictFile.read(String root, String name) {
    final file = _file(root, name);
    final bytes = _read(file);
    return _GitConflictFile._(
      root,
      name,
      sha256.convert(bytes),
      file.statSync().mode,
      GitConflictText.parse(bytes),
    );
  }

  final String _root;
  final String _name;
  final Digest _digest;
  final int _mode;
  final GitConflictText text;

  static List<int> _read(File file) {
    final handle = file.openSync();
    try {
      final size = handle.lengthSync();
      if (size > gitConflictMaxBytes) throw GitConflictFailure.invalidText;
      final bytes = handle.readSync(size + 1);
      if (bytes.length != size) throw GitConflictFailure.stale;
      return bytes;
    } finally {
      handle.closeSync();
    }
  }

  File _checked(Digest expected) {
    final file = _file(_root, _name);
    if (file.statSync().mode != _mode ||
        sha256.convert(_read(file)) != expected) {
      throw GitConflictFailure.stale;
    }
    return file;
  }

  void verify(String result) => _checked(sha256.convert(utf8.encode(result)));

  /// Keep the original intact until a flushed, verified, same-volume copy
  /// is ready. No await between final file validation and the rename.
  void replace(String result, bool Function() active) {
    final file = _checked(_digest);
    final dir = file.parent.createTempSync('.kiteterm-merge-');
    final temp = File(p.join(dir.path, 'result'));
    try {
      file.copySync(temp.path);
      final bytes = utf8.encode(result);
      temp.writeAsBytesSync(bytes, flush: true);
      if (temp.statSync().mode != _mode ||
          sha256.convert(_read(temp)) != sha256.convert(bytes)) {
        throw GitConflictFailure.unsupported;
      }
      _checked(_digest);
      if (!active()) throw GitConflictFailure.stale;
      temp.renameSync(file.path);
    } finally {
      try {
        if (temp.existsSync()) temp.deleteSync();
        dir.deleteSync();
      } on FileSystemException {
        // A cleanup error must not hide whether the rename succeeded.
      }
    }
  }
}
