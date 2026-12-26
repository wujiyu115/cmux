import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/agent_workspace_diff.dart';

final String _root = p.join(Directory.systemTemp.path, 'tp-diff-unit');
final String _sourceDir = p.join(_root, 'source');
final String _workDir = p.join(_root, 'worktree');
final String _commonDir = p.join(_sourceDir, '.git');
final String _baseOid = 'a' * 40;
final String _headOid = 'b' * 40;
final String _sourceHeadOid = 'c' * 40;
const String _path = 'src/main.dart';
const List<String> _diffFlags = [
  '--no-ext-diff',
  '--no-textconv',
  '--no-color',
  '--no-renames',
  '--no-relative',
];

AgentWorkspace _tree({String? base}) => AgentWorkspace(
  source: _sourceDir,
  directory: _workDir,
  branch: 'task',
  base: base ?? _baseOid,
  targetBranch: 'main',
);

AgentWorkspaceReport _report({
  String? head,
  String? sourceHead,
  List<String> committed = const [],
  List<String> pending = const [],
  List<String> conflicts = const [],
  AgentMergeState merge = AgentMergeState.clean,
}) => AgentWorkspaceReport(
  sourceHead: sourceHead ?? _sourceHeadOid,
  head: head ?? _headOid,
  committed: committed,
  pending: pending,
  truncated: false,
  sourceDirty: false,
  merge: merge,
  conflicts: conflicts,
);

AgentWorkspaceDiffOutput _ok(String stdout) =>
    AgentWorkspaceDiffOutput(exitCode: 0, stdout: stdout, stderr: '');

AgentWorkspaceDiffOutput? _baselineReply(
  String dir,
  List<String> args, {
  String? sourceTop,
  String? directoryTop,
  String? sourceBranch = 'main',
  String? directoryBranch = 'task',
  String? sourceCommon,
  String? directoryCommon,
  String? lsFiles,
  AgentWorkspaceDiffOutput Function(List<String> args)? onDiff,
}) {
  final isSource = dir == _sourceDir;
  if (args.length == 2 &&
      args[0] == 'rev-parse' &&
      args[1] == '--show-toplevel') {
    final value = isSource ? sourceTop ?? _sourceDir : directoryTop ?? _workDir;
    return value.isEmpty ? null : _ok('$value\n');
  }
  if (args.length == 4 &&
      args[0] == 'symbolic-ref' &&
      args[1] == '--quiet' &&
      args[2] == '--short' &&
      args[3] == 'HEAD') {
    final value = isSource ? sourceBranch : directoryBranch;
    return value == null ? null : _ok('$value\n');
  }
  if (args.length == 3 &&
      args[0] == 'rev-parse' &&
      args[1] == '--path-format=absolute' &&
      args[2] == '--git-common-dir') {
    final value = isSource
        ? sourceCommon ?? _commonDir
        : directoryCommon ?? _commonDir;
    return value.isEmpty ? null : _ok('$value\n');
  }
  if (args.isNotEmpty && args[0] == 'ls-files') {
    return lsFiles == null ? null : _ok(lsFiles);
  }
  if (args.isNotEmpty && args[0] == 'diff') {
    return onDiff?.call(args) ?? _ok('');
  }
  return null;
}

typedef _Handler =
    AgentWorkspaceDiffOutput? Function(
      String directory,
      List<String> args,
      int maxBytes,
    );

class _FakeRunner implements AgentWorkspaceDiffRunner {
  _FakeRunner(this.handler);

  final _Handler handler;
  final List<(String, List<String>)> calls = [];

  @override
  Future<AgentWorkspaceDiffOutput?> run(
    String directory,
    List<String> arguments, {
    required int maxBytes,
    required Duration timeout,
    required bool Function() active,
  }) async {
    calls.add((directory, List<String>.of(arguments)));
    return handler(directory, arguments, maxBytes);
  }
}

AgentWorkspaceDiffReader _reader(
  _FakeRunner runner, {
  List<AgentWorkspace>? inspected,
  AgentWorkspaceReport Function(AgentWorkspace)? fresh,
}) => AgentWorkspaceDiffReader(
  inspect: (tree) async {
    inspected?.add(tree);
    return fresh?.call(tree) ??
        _report(
          committed: const [_path],
          pending: const [_path],
          conflicts: const [_path],
          merge: AgentMergeState.conflict,
        );
  },
  runner: runner,
);

class _FakeProcess implements Process {
  final StreamController<List<int>> _out = StreamController<List<int>>();
  final StreamController<List<int>> _err = StreamController<List<int>>();
  final Completer<int> _exit = Completer<int>();
  int killCalls = 0;
  bool killedWhileRunning = false;

  @override
  int get pid => 4242;

  @override
  Stream<List<int>> get stdout => _out.stream;

  @override
  Stream<List<int>> get stderr => _err.stream;

  @override
  Future<int> get exitCode => _exit.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killCalls++;
    if (!_exit.isCompleted) {
      killedWhileRunning = true;
      _exit.complete(-9);
    }
    if (!_out.isClosed) _out.close();
    if (!_err.isClosed) _err.close();
    return true;
  }

  void emit(List<int> bytes) {
    if (!_out.isClosed) _out.add(bytes);
  }

  void emitError(List<int> bytes) {
    if (!_err.isClosed) _err.add(bytes);
  }

  void finish([int code = 0]) {
    if (!_exit.isCompleted) _exit.complete(code);
    if (!_out.isClosed) _out.close();
    if (!_err.isClosed) _err.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AgentWorkspaceDiffReader', () {
    test(
      'committed diff uses base and verified head with safe flags',
      () async {
        final runner = _FakeRunner((dir, args, _) {
          if (args.first == 'diff') {
            return _ok(
              'diff --git a/src/main.dart b/src/main.dart\n+changed\n',
            );
          }
          return _baselineReply(dir, args);
        });
        final inspected = <AgentWorkspace>[];
        final reader = _reader(runner, inspected: inspected);
        final tree = _tree();
        final result = await reader.read(
          tree,
          _report(committed: const [_path]),
          AgentWorkspaceDiffKind.committed,
          _path,
          active: () => true,
        );
        expect(result, isNotNull);
        expect(result!.patch, contains('+changed'));
        expect(result.truncated, isFalse);
        expect(result.binary, isFalse);
        expect(inspected, [tree]);
        final diffCall = runner.calls.firstWhere(
          (call) => call.$2.first == 'diff',
        );
        expect(diffCall.$1, _workDir);
        expect(diffCall.$2, [
          'diff',
          ..._diffFlags,
          _baseOid,
          _headOid,
          '--',
          _path,
        ]);
      },
    );

    test('conflict diff compares source head to task head', () async {
      final runner = _FakeRunner((dir, args, _) {
        if (args.first == 'diff') return _ok('conflict patch\n');
        return _baselineReply(dir, args);
      });
      final reader = _reader(runner);
      final result = await reader.read(
        _tree(),
        _report(conflicts: const [_path], merge: AgentMergeState.conflict),
        AgentWorkspaceDiffKind.conflict,
        _path,
        active: () => true,
      );
      expect(result?.patch, 'conflict patch\n');
      final diffCall = runner.calls.firstWhere(
        (call) => call.$2.first == 'diff',
      );
      expect(diffCall.$2, [
        'diff',
        ..._diffFlags,
        _sourceHeadOid,
        _headOid,
        '--',
        _path,
      ]);
    });

    test('pending diff checks tracked file then compares head', () async {
      final runner = _FakeRunner((dir, args, _) {
        if (args.first == 'ls-files') {
          return _baselineReply(dir, args, lsFiles: '$_path\x00');
        }
        if (args.first == 'diff') return _ok('pending patch\n');
        return _baselineReply(dir, args);
      });
      final reader = _reader(runner);
      final result = await reader.read(
        _tree(),
        _report(pending: const [_path]),
        AgentWorkspaceDiffKind.pending,
        _path,
        active: () => true,
      );
      expect(result?.patch, 'pending patch\n');
      final lsFiles = runner.calls.firstWhere(
        (call) => call.$2.first == 'ls-files',
      );
      expect(lsFiles.$2, [
        'ls-files',
        '--with-tree=$_headOid',
        '-z',
        '--',
        _path,
      ]);
      final diff = runner.calls.firstWhere((call) => call.$2.first == 'diff');
      expect(diff.$2, ['diff', ..._diffFlags, _headOid, '--', _path]);
    });

    test('pending untracked file returns null without diff', () async {
      final runner = _FakeRunner((dir, args, _) {
        return _baselineReply(dir, args, lsFiles: '');
      });
      final reader = _reader(runner);
      final result = await reader.read(
        _tree(),
        _report(pending: const [_path]),
        AgentWorkspaceDiffKind.pending,
        _path,
        active: () => true,
      );
      expect(result, isNull);
      expect(runner.calls.where((call) => call.$2.first == 'diff'), isEmpty);
    });

    test(
      'validates oids, base, report freshness and list membership',
      () async {
        final cases = <String, Future<AgentWorkspaceDiff?> Function()>{
          'short head': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(runner).read(
              _tree(),
              _report(head: 'abc'),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => true,
            );
          },
          'non-hex source head': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(runner).read(
              _tree(),
              _report(sourceHead: 'z' * 40),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => true,
            );
          },
          'branch name as base': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(runner).read(
              _tree(base: 'main'),
              _report(),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => true,
            );
          },
          'inactive reader': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(runner).read(
              _tree(),
              _report(committed: const [_path]),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => false,
            );
          },
          'stale head': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(
              runner,
              fresh: (_) => _report(head: 'd' * 40, committed: const [_path]),
            ).read(
              _tree(),
              _report(committed: const [_path]),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => true,
            );
          },
          'stale source head': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(
              runner,
              fresh: (_) =>
                  _report(sourceHead: 'e' * 40, committed: const [_path]),
            ).read(
              _tree(),
              _report(committed: const [_path]),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => true,
            );
          },
          'file not in committed list': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(
              runner,
              fresh: (_) => _report(committed: const ['other.txt']),
            ).read(
              _tree(),
              _report(committed: const [_path]),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => true,
            );
          },
          'file not in pending list': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(
              runner,
              fresh: (_) => _report(pending: const ['other.txt']),
            ).read(
              _tree(),
              _report(pending: const [_path]),
              AgentWorkspaceDiffKind.pending,
              _path,
              active: () => true,
            );
          },
          'file not in conflict list': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return _reader(
              runner,
              fresh: (_) => _report(conflicts: const ['other.txt']),
            ).read(
              _tree(),
              _report(conflicts: const [_path]),
              AgentWorkspaceDiffKind.conflict,
              _path,
              active: () => true,
            );
          },
          'inspect throws': () async {
            final runner = _FakeRunner(
              (dir, args, _) => _baselineReply(dir, args),
            );
            return AgentWorkspaceDiffReader(
              inspect: (tree) async => throw StateError('boom'),
              runner: runner,
            ).read(
              _tree(),
              _report(committed: const [_path]),
              AgentWorkspaceDiffKind.committed,
              _path,
              active: () => true,
            );
          },
        };

        for (final entry in cases.entries) {
          final result = await entry.value();
          expect(result, isNull, reason: entry.key);
        }
      },
    );

    test('rejects unsafe paths before inspection or git', () async {
      const badPaths = [
        '',
        '/etc/passwd',
        'C:/repo/file.txt',
        r'C:\repo\file.txt',
        r'src\main.dart',
        '../outside.txt',
        'src/../../outside.txt',
        './src/main.dart',
        'src//main.dart',
        'src/',
        '.git/config',
        '.git/hooks/pre-commit',
        '.env',
        'config/.env.local',
        '.ssh/id_rsa',
        'secret.pem',
        'secret.key',
        '.npmrc',
        '.git-credentials',
        'src/main\u0000.dart',
        'src/main\n.dart',
        'src/main\u007f.dart',
        '--output=/tmp/out',
        ':(glob)*',
        'src/-file',
        'trailing-dot.',
        'trailing-space ',
      ];
      for (final path in badPaths) {
        var inspections = 0;
        final runner = _FakeRunner((dir, args, _) => _baselineReply(dir, args));
        final reader = AgentWorkspaceDiffReader(
          inspect: (tree) async {
            inspections++;
            return _report(committed: [path]);
          },
          runner: runner,
        );
        final result = await reader.read(
          _tree(),
          _report(committed: [path]),
          AgentWorkspaceDiffKind.committed,
          path,
          active: () => true,
        );
        expect(result, isNull, reason: path);
        expect(inspections, 0, reason: path);
        expect(runner.calls, isEmpty, reason: path);
      }
    });

    test(
      'accepts spaces and special characters in safe relative path',
      () async {
        const weird = 'folder name/(draft) #1 + @2.txt';
        final runner = _FakeRunner((dir, args, _) {
          if (args.first == 'diff') return _ok('special patch\n');
          return _baselineReply(dir, args);
        });
        final reader = _reader(
          runner,
          fresh: (_) => _report(committed: const [weird]),
        );
        final result = await reader.read(
          _tree(),
          _report(committed: const [weird]),
          AgentWorkspaceDiffKind.committed,
          weird,
          active: () => true,
        );
        expect(result?.patch, 'special patch\n');
        final diffCall = runner.calls.firstWhere(
          (call) => call.$2.first == 'diff',
        );
        expect(diffCall.$2.last, weird);
        expect(diffCall.$2[diffCall.$2.length - 2], '--');
      },
    );

    test(
      'rejects mismatched branches, worktrees or common directory',
      () async {
        final variants =
            <String, AgentWorkspaceDiffOutput? Function(String, List<String>)>{
              'source branch': (dir, args) =>
                  _baselineReply(dir, args, sourceBranch: 'other'),
              'task branch': (dir, args) =>
                  _baselineReply(dir, args, directoryBranch: 'other'),
              'source toplevel': (dir, args) =>
                  _baselineReply(dir, args, sourceTop: p.join(_root, 'wrong')),
              'directory toplevel': (dir, args) => _baselineReply(
                dir,
                args,
                directoryTop: p.join(_root, 'wrong'),
              ),
              'common dir': (dir, args) => _baselineReply(
                dir,
                args,
                sourceCommon: p.join(_root, 'other', '.git'),
              ),
            };
        for (final entry in variants.entries) {
          final runner = _FakeRunner((dir, args, _) => entry.value(dir, args));
          final reader = _reader(runner);
          final result = await reader.read(
            _tree(),
            _report(committed: const [_path]),
            AgentWorkspaceDiffKind.committed,
            _path,
            active: () => true,
          );
          expect(result, isNull, reason: entry.key);
          expect(
            runner.calls.where((call) => call.$2.first == 'diff'),
            isEmpty,
            reason: entry.key,
          );
        }
      },
    );

    test('rejects non-absolute or identical worktrees', () async {
      final runner = _FakeRunner((dir, args, _) => _baselineReply(dir, args));
      final reader = _reader(runner);
      final relative = AgentWorkspace(
        source: 'repo',
        directory: _workDir,
        branch: 'task',
        base: _baseOid,
        targetBranch: 'main',
      );
      final same = AgentWorkspace(
        source: _sourceDir,
        directory: _sourceDir,
        branch: 'task',
        base: _baseOid,
        targetBranch: 'main',
      );
      for (final tree in [relative, same]) {
        final result = await reader.read(
          tree,
          _report(committed: const [_path]),
          AgentWorkspaceDiffKind.committed,
          _path,
          active: () => true,
        );
        expect(result, isNull);
      }
      expect(runner.calls, isEmpty);
    });

    test('returns null when deactivated after inspection', () async {
      var active = true;
      final runner = _FakeRunner((dir, args, _) => _baselineReply(dir, args));
      final reader = AgentWorkspaceDiffReader(
        inspect: (tree) async {
          active = false;
          return _report(committed: const [_path]);
        },
        runner: runner,
      );
      final result = await reader.read(
        _tree(),
        _report(committed: const [_path]),
        AgentWorkspaceDiffKind.committed,
        _path,
        active: () => active,
      );
      expect(result, isNull);
      expect(runner.calls, isEmpty);
    });

    test('maps binary output to unified notice', () async {
      for (final output in [
        'Binary files a/a.bin and b/a.bin differ\n',
        '\x00binary',
      ]) {
        final runner = _FakeRunner((dir, args, _) {
          if (args.first == 'diff') return _ok(output);
          return _baselineReply(dir, args);
        });
        final reader = _reader(runner);
        final result = await reader.read(
          _tree(),
          _report(committed: const [_path]),
          AgentWorkspaceDiffKind.committed,
          _path,
          active: () => true,
        );
        expect(result, isNotNull);
        expect(result!.binary, isTrue);
        expect(result.patch, AgentWorkspaceDiffReader.binaryNotice);
        expect(result.truncated, isFalse);
      }
    });

    test('bounds patch bytes and propagates truncation', () async {
      final overflow = _FakeRunner((dir, args, maxBytes) {
        if (args.first == 'diff') {
          return AgentWorkspaceDiffOutput(
            exitCode: 0,
            stdout: 'y' * 100,
            stderr: '',
          );
        }
        return _baselineReply(dir, args);
      });
      final reader = AgentWorkspaceDiffReader(
        inspect: (tree) async => _report(committed: const [_path]),
        runner: overflow,
        maxBytes: 32,
      );
      final bounded = await reader.read(
        _tree(),
        _report(committed: const [_path]),
        AgentWorkspaceDiffKind.committed,
        _path,
        active: () => true,
      );
      expect(bounded, isNotNull);
      expect(bounded!.truncated, isTrue);
      expect(utf8.encode(bounded.patch).length, 32);

      final killed = _FakeRunner((dir, args, _) {
        if (args.first == 'diff') {
          return AgentWorkspaceDiffOutput(
            exitCode: -9,
            stdout: 'x' * 200,
            stderr: '',
            truncated: true,
          );
        }
        return _baselineReply(dir, args);
      });
      final killedReader = AgentWorkspaceDiffReader(
        inspect: (tree) async => _report(committed: const [_path]),
        runner: killed,
        maxBytes: 64,
      );
      final truncated = await killedReader.read(
        _tree(),
        _report(committed: const [_path]),
        AgentWorkspaceDiffKind.committed,
        _path,
        active: () => true,
      );
      expect(truncated, isNotNull);
      expect(truncated!.truncated, isTrue);
      expect(utf8.encode(truncated.patch).length, 64);
    });

    test(
      'returns null on git failure, timeout or empty truncated output',
      () async {
        final outputs = [
          AgentWorkspaceDiffOutput(exitCode: 2, stdout: 'error', stderr: 'bad'),
          AgentWorkspaceDiffOutput(
            exitCode: 0,
            stdout: 'x',
            stderr: '',
            timedOut: true,
          ),
          AgentWorkspaceDiffOutput(
            exitCode: 2,
            stdout: '',
            stderr: 'bad',
            truncated: true,
          ),
        ];
        for (final output in outputs) {
          final runner = _FakeRunner((dir, args, _) {
            if (args.first == 'diff') return output;
            return _baselineReply(dir, args);
          });
          final reader = _reader(runner);
          final result = await reader.read(
            _tree(),
            _report(committed: const [_path]),
            AgentWorkspaceDiffKind.committed,
            _path,
            active: () => true,
          );
          expect(result, isNull);
        }
      },
    );
  });

  group('LocalAgentWorkspaceDiffRunner', () {
    test('builds hardened literal arguments and environment', () {
      final args = LocalAgentWorkspaceDiffRunner.buildArguments(_workDir, [
        'diff',
        '--',
        _path,
      ]);
      expect(args.first, '--no-pager');
      expect(args, contains('--no-optional-locks'));
      expect(args, contains('--literal-pathspecs'));
      expect(args, containsAllInOrder(['-c', 'core.quotePath=false']));
      expect(args, containsAllInOrder(['-c', 'color.ui=false']));
      expect(args, containsAllInOrder(['-c', 'core.fsmonitor=false']));
      expect(args.sublist(args.length - 5), [
        '-C',
        _workDir,
        'diff',
        '--',
        _path,
      ]);
      expect(LocalAgentWorkspaceDiffRunner.environment['GIT_PAGER'], 'cat');
      expect(LocalAgentWorkspaceDiffRunner.environment['PAGER'], 'cat');
      expect(
        LocalAgentWorkspaceDiffRunner.environment['GIT_TERMINAL_PROMPT'],
        '0',
      );
      expect(
        LocalAgentWorkspaceDiffRunner.environment['GIT_OPTIONAL_LOCKS'],
        '0',
      );
    });

    test('streams output and releases the process', () async {
      final process = _FakeProcess();
      final started = <List<String>>[];
      Map<String, String>? receivedEnv;
      final runner = LocalAgentWorkspaceDiffRunner(
        pollInterval: const Duration(milliseconds: 5),
        startProcess:
            (executable, arguments, {workingDirectory, environment}) async {
              expect(executable, 'git');
              expect(workingDirectory, _workDir);
              started.add(arguments);
              receivedEnv = environment;
              Timer.run(() {
                process.emit(utf8.encode('hello'));
                process.emitError(utf8.encode('warn'));
                process.finish(0);
              });
              return process;
            },
      );
      final result = await runner.run(
        _workDir,
        ['diff', '--', 'notes.txt'],
        maxBytes: 64,
        timeout: const Duration(seconds: 2),
        active: () => true,
      );
      expect(result, isNotNull);
      expect(result!.stdout, 'hello');
      expect(result.stderr, 'warn');
      expect(result.exitCode, 0);
      expect(result.truncated, isFalse);
      expect(result.timedOut, isFalse);
      expect(process.killedWhileRunning, isFalse);
      final args = started.single;
      expect(
        args.sublist(0, LocalAgentWorkspaceDiffRunner.globalFlags.length),
        LocalAgentWorkspaceDiffRunner.globalFlags,
      );
      expect(args.sublist(args.length - 5), [
        '-C',
        _workDir,
        'diff',
        '--',
        'notes.txt',
      ]);
      expect(receivedEnv?['GIT_PAGER'], 'cat');
    });

    test(
      'kills process once output reaches limit and trims utf8 tail',
      () async {
        final process = _FakeProcess();
        final runner = LocalAgentWorkspaceDiffRunner(
          pollInterval: const Duration(seconds: 10),
          startProcess:
              (executable, arguments, {workingDirectory, environment}) async {
                Timer.run(() {
                  process.emit([0x41, 0xe4, 0xb8, 0xad]);
                });
                return process;
              },
        );
        final result = await runner.run(
          _workDir,
          ['diff', '--', 'big.txt'],
          maxBytes: 3,
          timeout: const Duration(seconds: 5),
          active: () => true,
        );
        expect(result, isNotNull);
        expect(result!.truncated, isTrue);
        expect(result.stdout, 'A');
        expect(utf8.encode(result.stdout).length, lessThanOrEqualTo(3));
        expect(process.killedWhileRunning, isTrue);
        expect(process.killCalls, greaterThanOrEqualTo(1));
      },
    );

    test('keeps full output when it fits the limit', () async {
      final process = _FakeProcess();
      final runner = LocalAgentWorkspaceDiffRunner(
        pollInterval: const Duration(seconds: 10),
        startProcess:
            (executable, arguments, {workingDirectory, environment}) async {
              Timer.run(() {
                process.emit(utf8.encode('12345678'));
                process.emit(utf8.encode('ab'));
                process.finish(0);
              });
              return process;
            },
      );
      final result = await runner.run(
        _workDir,
        ['diff', '--', 'ok.txt'],
        maxBytes: 10,
        timeout: const Duration(seconds: 5),
        active: () => true,
      );
      expect(result, isNotNull);
      expect(result!.truncated, isFalse);
      expect(result.stdout, '12345678ab');
      expect(process.killedWhileRunning, isFalse);
    });

    test('times out and kills the process', () async {
      final process = _FakeProcess();
      final runner = LocalAgentWorkspaceDiffRunner(
        pollInterval: const Duration(seconds: 10),
        startProcess:
            (executable, arguments, {workingDirectory, environment}) async =>
                process,
      );
      final result = await runner.run(
        _workDir,
        ['diff', '--', 'slow.txt'],
        maxBytes: 64,
        timeout: const Duration(milliseconds: 30),
        active: () => true,
      );
      expect(result, isNotNull);
      expect(result!.timedOut, isTrue);
      expect(result.exitCode, -9);
      expect(process.killedWhileRunning, isTrue);
    });

    test('cancels when the reader becomes inactive', () async {
      final process = _FakeProcess();
      var active = true;
      final runner = LocalAgentWorkspaceDiffRunner(
        pollInterval: const Duration(milliseconds: 5),
        startProcess:
            (executable, arguments, {workingDirectory, environment}) async {
              Timer(const Duration(milliseconds: 15), () => active = false);
              return process;
            },
      );
      final result = await runner.run(
        _workDir,
        ['diff', '--', 'cancel.txt'],
        maxBytes: 64,
        timeout: const Duration(seconds: 5),
        active: () => active,
      );
      expect(result, isNotNull);
      expect(result!.timedOut, isTrue);
      expect(process.killedWhileRunning, isTrue);
    });

    test('returns null when process cannot start or reader inactive', () async {
      final failing = LocalAgentWorkspaceDiffRunner(
        startProcess:
            (executable, arguments, {workingDirectory, environment}) async =>
                throw StateError('no git'),
      );
      expect(
        await failing.run(
          _workDir,
          ['diff'],
          maxBytes: 64,
          timeout: const Duration(seconds: 1),
          active: () => true,
        ),
        isNull,
      );
      var starts = 0;
      final inactive = LocalAgentWorkspaceDiffRunner(
        startProcess:
            (executable, arguments, {workingDirectory, environment}) async {
              starts++;
              return _FakeProcess();
            },
      );
      expect(
        await inactive.run(
          _workDir,
          ['diff'],
          maxBytes: 64,
          timeout: const Duration(seconds: 1),
          active: () => false,
        ),
        isNull,
      );
      expect(starts, 0);
    });
  });
}
