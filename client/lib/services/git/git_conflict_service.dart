import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'git_command_runner.dart';
import 'git_conflict_text.dart';
import 'git_service.dart';

part 'git_conflict_files.dart';

typedef _State = ({String head, String branch, String index, String operation});

class GitConflictSnapshot {
  const GitConflictSnapshot._(
    this._service,
    this.path,
    this._state,
    this._file,
    this.base,
    this.ours,
    this.theirs,
  );

  final GitConflictService _service;
  final String path;
  final _State _state;
  final _GitConflictFile _file;
  final String base;
  final String ours;
  final String theirs;
  String get original => _file.text.editor;

  GitConflictPreview preview(String draft) =>
      GitConflictPreview._(this, _file.text.result(draft));
}

class GitConflictPreview {
  const GitConflictPreview._(this.snapshot, this.text);

  final GitConflictSnapshot snapshot;
  final String text;
}

final _oid = RegExp(r'^(?:[a-f0-9]{40}|[a-f0-9]{64})$');
final _entry = RegExp(r'^([0-7]{6}) ([a-f0-9]+) ([0123])\t');

class GitConflictService {
  GitConflictService(this._git, this.root);

  final GitService _git;
  final String root;

  Future<String> _run(List<String> args, {bool optionalRef = false}) async {
    if (_git.runner is! LocalGitCommandRunner) {
      throw GitConflictFailure.unsupported;
    }
    final result = await _git.runner.runInDirectory(root, [
      '--literal-pathspecs',
      '--no-replace-objects',
      ...args,
    ]);
    if (optionalRef && result.exitCode == 1) return '';
    if (result.exitCode != 0) throw GitConflictFailure.unsupported;
    return result.stdout;
  }

  Future<void> _checkRoot() async {
    if (_git.runner is! LocalGitCommandRunner) {
      throw GitConflictFailure.unsupported;
    }
    checkGitConflictRoot(root);
    final top = await _run(['rev-parse', '--show-toplevel']);
    if (!p.equals(top.trimRight(), root)) throw GitConflictFailure.stale;
  }

  Future<List<String>> files() async {
    await _checkRoot();
    final output = await _run(['ls-files', '-u', '-z', '--']);
    final paths = <String>{};
    for (final line in output.split('\x00')) {
      if (line.isEmpty) continue;
      final match = _entry.firstMatch(line);
      if (match == null) throw GitConflictFailure.unsupported;
      paths.add(line.substring(match.end));
    }
    return paths.toList();
  }

  Future<String> _index(String path) =>
      _run(['ls-files', '--stage', '-z', '--', path]);

  Future<String> _ref(String name) async {
    final value = (await _run([
      'rev-parse',
      '--verify',
      '-q',
      name,
    ], optionalRef: true)).trim();
    if (value.isNotEmpty && !_oid.hasMatch(value)) {
      throw GitConflictFailure.unsupported;
    }
    return value;
  }

  Future<_State> _state(String path) async {
    await _checkRoot();
    final head = await _ref('HEAD');
    if (head.isEmpty) throw GitConflictFailure.stale;
    final branch = await _run(['rev-parse', '--symbolic-full-name', 'HEAD']);
    if (branch.trim().isEmpty || branch.contains('\uFFFD')) {
      throw GitConflictFailure.unsupported;
    }
    var operation = '';
    for (final ref in [
      'MERGE_HEAD',
      'CHERRY_PICK_HEAD',
      'REVERT_HEAD',
      'REBASE_HEAD',
    ]) {
      final id = await _ref(ref);
      if (id.isNotEmpty) {
        operation = '$ref:$id';
        break;
      }
    }
    // A conflicted stash apply/pop leaves no MERGE_HEAD. Only use the
    // retained stash when all three index blobs match its trees in _stages.
    if (operation.isEmpty) {
      final stash = await _ref('refs/stash');
      if (stash.isEmpty) throw GitConflictFailure.unsupported;
      operation = 'STASH:$stash';
    }
    return (
      head: head,
      branch: branch,
      index: await _index(path),
      operation: operation,
    );
  }

  // A rename/modify conflict can have three entries at its new name. Verify
  // all three original tree paths before allowing edits to this one path.
  Future<List<String>> _stages(_State state, String path) async {
    final entries = state.index.split('\x00');
    if (entries.length != 4 || entries.last.isNotEmpty) {
      throw GitConflictFailure.unsupported;
    }
    final incoming = state.operation.split(':').last;
    final base = state.operation.startsWith('MERGE_HEAD:')
        ? (await _run(['merge-base', '--all', state.head, incoming])).trim()
        : await _ref('$incoming^');
    if (!_oid.hasMatch(base)) throw GitConflictFailure.unsupported;
    // A revert merges the parent of the reverted commit into HEAD, with
    // the reverted commit itself as the common ancestor.
    final trees = state.operation.startsWith('REVERT_HEAD:')
        ? [incoming, state.head, base]
        : [base, state.head, incoming];
    final ids = <String>[];
    for (var i = 0; i < 3; i++) {
      final line = entries[i];
      final match = _entry.firstMatch(line);
      if (match == null ||
          !const ['100644', '100755'].contains(match[1]) ||
          match[1] != entries.first.substring(0, 6) ||
          !_oid.hasMatch(match[2]!) ||
          match[3] != '${i + 1}' ||
          line.substring(match.end) != path) {
        throw GitConflictFailure.unsupported;
      }
      final tree = await _run(['ls-tree', '-z', trees[i], '--', path]);
      if (tree != '${match[1]} blob ${match[2]}\t$path\x00') {
        throw GitConflictFailure.unsupported;
      }
      ids.add(match[2]!);
    }
    return ids;
  }

  Future<void> _attributes(String path) async {
    const names = [
      'filter',
      'working-tree-encoding',
      'ident',
      'conflict-marker-size',
      'binary',
      'merge',
      'diff',
    ];
    final raw = await _run(['check-attr', '-z', ...names, '--', path]);
    final fields = raw.split('\x00');
    if (fields.length != names.length * 3 + 1) {
      throw GitConflictFailure.unsupported;
    }
    for (var i = 0; i < names.length; i++) {
      final value = fields[i * 3 + 2];
      if (fields[i * 3] != path ||
          fields[i * 3 + 1] != names[i] ||
          !(value == 'unspecified' ||
              (names[i] == 'diff' && value != 'unset') ||
              (names[i] == 'merge' && (value == 'text' || value == 'set')))) {
        throw GitConflictFailure.unsupported;
      }
    }
  }

  Future<String> _blob(String id) async {
    final size = int.parse((await _run(['cat-file', '-s', id])).trim());
    if (size < 0 || size > gitConflictMaxBytes) {
      throw GitConflictFailure.invalidText;
    }
    final text = await _run(['cat-file', 'blob', id]);
    checkGitConflictText(text);
    // The local runner decodes UTF-8 and may strip a leading BOM. Match
    // the object exactly before displaying it, including that optional BOM.
    final bytes = utf8.encode(text);
    final raw = bytes.length == size ? bytes : [0xef, 0xbb, 0xbf, ...bytes];
    final hash = id.length == 40 ? sha1 : sha256;
    if (raw.length != size ||
        hash.convert([...ascii.encode('blob $size\x00'), ...raw]).toString() !=
            id) {
      throw GitConflictFailure.invalidText;
    }
    return text;
  }

  Future<GitConflictSnapshot> load(String path) async {
    if (!isGitConflictPath(path)) throw GitConflictFailure.unsupported;
    final state = await _state(path);
    final ids = await _stages(state, path);
    await _attributes(path);
    final file = _GitConflictFile.read(root, path);
    if (!Platform.isWindows &&
        ((file._mode & 0x40) != 0) != state.index.startsWith('100755 ')) {
      throw GitConflictFailure.unsupported;
    }
    return GitConflictSnapshot._(
      this,
      path,
      state,
      file,
      await _blob(ids[0]),
      await _blob(ids[1]),
      await _blob(ids[2]),
    );
  }

  /// The immutable preview is the exact text confirmed in the dialog.
  Future<void> save(
    GitConflictPreview preview, {
    required bool Function() active,
  }) => _git.withWriteLock(root, () async {
    final snapshot = preview.snapshot;
    final path = snapshot.path;
    Future<void> validate() async {
      if (!active() || snapshot._service != this)
        throw GitConflictFailure.stale;
      await _attributes(path);
      if (!active() || await _state(path) != snapshot._state || !active()) {
        throw GitConflictFailure.stale;
      }
    }

    await validate();
    snapshot._file.replace(preview.text, active);
    try {
      snapshot._file.verify(preview.text);
      final expected = (await _run(['hash-object', '--', path])).trim();
      if (!_oid.hasMatch(expected)) throw GitConflictFailure.stale;
      await validate();
      snapshot._file.verify(preview.text);
      await _run(['add', '--', path]);
      final mode = snapshot._state.index.substring(0, 6);
      if (await _index(path) != '$mode $expected 0\t$path\x00') {
        throw GitConflictFailure.savedUnverified;
      }
      snapshot._file.verify(preview.text);
    } catch (_) {
      // Never roll back over an external edit or retry an ambiguous add.
      throw GitConflictFailure.savedUnverified;
    }
  });
}
