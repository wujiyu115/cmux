import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/pi_branch.dart';
import 'package:teampilot/services/chat/pi_branch_rpc.dart';

class _FakePi implements PiBranchSession {
  _FakePi({
    required this.state,
    this.newSessionId,
    this.newFile,
    this.cancelled = false,
    this.cloneSuccess = true,
    this.cloneGate,
    this.onSetName,
    this.forkMessages = const [],
    this.forkListSuccess = true,
    this.forkSuccess = true,
    this.forkCancelled = false,
    this.forkGate,
  });

  final Map<String, Object?> state;
  final String? newSessionId, newFile;
  final bool cancelled;
  final bool cloneSuccess;
  final Completer<void>? cloneGate;
  final void Function(String name)? onSetName;
  final List<Map<String, Object?>> forkMessages;
  final bool forkListSuccess;
  final bool forkSuccess;
  final bool forkCancelled;
  final Completer<void>? forkGate;

  final List<String> calls = [];
  final Completer<void> closed = Completer<void>();
  bool forceClosed = false;

  @override
  Future<PiRpcResponse> getState() async {
    calls.add('get_state');
    return {
      'type': 'response',
      'command': 'get_state',
      'success': true,
      'data': Map<String, Object?>.from(state),
    };
  }

  @override
  Future<PiRpcResponse> cloneBranch() async {
    calls.add('clone');
    final gate = cloneGate;
    if (gate != null) await gate.future;
    if (!cloneSuccess) {
      return {
        'type': 'response',
        'command': 'clone',
        'success': false,
        'error': 'boom',
      };
    }
    if (!cancelled && newSessionId != null) {
      state['sessionId'] = newSessionId;
      if (newFile != null) state['sessionFile'] = newFile;
    }
    return {
      'type': 'response',
      'command': 'clone',
      'success': true,
      'data': {'cancelled': cancelled},
    };
  }

  @override
  Future<PiRpcResponse> getForkMessages() async {
    calls.add('get_fork_messages');
    if (!forkListSuccess) {
      return {
        'type': 'response',
        'command': 'get_fork_messages',
        'success': false,
        'error': 'boom',
      };
    }
    return {
      'type': 'response',
      'command': 'get_fork_messages',
      'success': true,
      'data': {'messages': forkMessages},
    };
  }

  @override
  Future<PiRpcResponse> forkFrom(String entryId) async {
    calls.add('fork:$entryId');
    final gate = forkGate;
    if (gate != null) await gate.future;
    if (!forkSuccess) {
      return {
        'type': 'response',
        'command': 'fork',
        'success': false,
        'error': 'boom',
      };
    }
    if (!forkCancelled && newSessionId != null) {
      state['sessionId'] = newSessionId;
      if (newFile != null) state['sessionFile'] = newFile;
    }
    return {
      'type': 'response',
      'command': 'fork',
      'success': true,
      'data': {'cancelled': forkCancelled, if (!forkCancelled) 'text': 'hello'},
    };
  }

  @override
  Future<void> setSessionName(String name) async {
    calls.add('set_session_name:$name');
    onSetName?.call(name);
  }

  @override
  Future<void> close({bool force = false}) async {
    if (closed.isCompleted) return;
    if (force) forceClosed = true;
    closed.complete();
  }
}

class _FakeProcess extends Mock implements Process {}

class _FakeSink extends Mock implements IOSink {}

/// One `PiBranchRpc` over a mocked child: stdin lines are recorded, stdout is a
/// controller the tests answer on.
class _RpcHarness {
  _RpcHarness({Duration requestTimeout = const Duration(seconds: 5)}) {
    when(() => process.stdout).thenAnswer((_) => _out.stream);
    when(() => process.stderr).thenAnswer((_) => const Stream<Never>.empty());
    when(() => process.stdin).thenReturn(_input);
    when(() => process.exitCode).thenAnswer((_) => _exit.future);
    when(() => process.kill()).thenAnswer((_) {
      if (!_exit.isCompleted) _exit.complete(-9);
      return true;
    });
    when(() => _input.done).thenAnswer((_) async {});
    when(() => _input.close()).thenAnswer((_) async {});
    when(() => _input.writeln(any())).thenAnswer((call) {
      lines.add(call.positionalArguments.first as String);
    });
    rpc = PiBranchRpc(process, requestTimeout: requestTimeout);
  }

  final _FakeProcess process = _FakeProcess();
  final _FakeSink _input = _FakeSink();
  final StreamController<List<int>> _out = StreamController<List<int>>();
  final Completer<int> _exit = Completer<int>();
  final List<String> lines = [];
  late final PiBranchRpc rpc;

  List<Map<String, Object?>> get requests => lines
      .where((line) => line.trim().isNotEmpty)
      .map((line) => (jsonDecode(line) as Map).cast<String, Object?>())
      .toList();

  void send(Map<String, Object?> response) =>
      _out.add(utf8.encode('${jsonEncode(response)}\n'));

  void sendRaw(String text) => _out.add(utf8.encode(text));

  void answer(String id, String command, Map<String, Object?>? data) => send({
    'type': 'response',
    'id': id,
    'command': command,
    'success': true,
    if (data != null) 'data': data,
  });

  Future<void> exitChild() async {
    if (!_out.isClosed) await _out.close();
    if (!_exit.isCompleted) _exit.complete(0);
  }
}

void main() {
  late Directory temp;
  late String sourceFile;
  late String branchFile;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('teampilot_pi_branch_');
    sourceFile = '${temp.path}${Platform.pathSeparator}source.jsonl';
    branchFile = '${temp.path}${Platform.pathSeparator}branch.jsonl';
    File(sourceFile).writeAsStringSync('{"type":"session"}\n');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Map<String, Object?> branchState({String id = 'branch-1'}) => {
    'sessionId': id,
    'sessionFile': branchFile,
    'messageCount': 2,
  };

  Map<String, Object?> sourceState() => {
    'sessionId': 'source-1',
    'sessionFile': sourceFile,
  };

  List<Map<String, Object?>> candidates() => [
    {'entryId': 'entry-1', 'text': 'hello'},
    {'entryId': 'entry-2', 'text': 'again'},
  ];

  group('clonePiBranch', () {
    test('clones, reopens the new id and closes both children', () async {
      File(branchFile).writeAsStringSync('{"type":"session"}\n');
      final source = _FakePi(state: sourceState(), newSessionId: 'branch-1');
      final probe = _FakePi(state: branchState());
      final opened = <String>[];
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (id) async {
          opened.add(id);
          return id == 'source-1' ? source : probe;
        },
      );
      expect(id, 'branch-1');
      expect(opened, ['source-1', 'branch-1']);
      expect(source.calls, ['get_state', 'clone', 'get_state']);
      expect(probe.calls, ['get_state']);
      expect(source.closed.isCompleted, isTrue);
      expect(probe.closed.isCompleted, isTrue);
    });

    test('returns null when a Pi extension cancels the clone', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        cancelled: true,
      );
      var opened = 0;
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (id) async {
          opened++;
          return source;
        },
      );
      expect(id, isNull);
      expect(opened, 1);
      expect(source.calls, ['get_state', 'clone']);
      expect(source.closed.isCompleted, isTrue);
    });

    test('refuses to clone when the process holds another session', () async {
      final source = _FakePi(
        state: {'sessionId': 'other', 'sessionFile': sourceFile},
        newSessionId: 'branch-1',
      );
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.calls, ['get_state']);
      expect(source.closed.isCompleted, isTrue);
    });

    test('fails when the clone response is not successful', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        cloneSuccess: false,
      );
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.calls, ['get_state', 'clone']);
    });

    test(
      'saves a lazily written branch with an explicit session name',
      () async {
        final source = _FakePi(
          state: sourceState(),
          newSessionId: 'branch-1',
          newFile: branchFile,
          onSetName: (_) =>
              File(branchFile).writeAsStringSync('{"type":"session"}\n'),
        );
        final probe = _FakePi(state: branchState());
        final id = await clonePiBranch(
          target: RuntimeTarget.local(),
          directory: temp.path,
          sessionId: 'source-1',
          openSession: (id) async => id == 'source-1' ? source : probe,
        );
        expect(id, 'branch-1');
        expect(source.calls, [
          'get_state',
          'clone',
          'get_state',
          'set_session_name:branch-branch-1',
          'get_state',
        ]);
        expect(probe.calls, ['get_state']);
      },
    );

    test('fails closed when the branch never reaches disk', () async {
      final source = _FakePi(
        state: sourceState(),
        newFile: branchFile,
        newSessionId: 'branch-1',
      );
      var opened = 0;
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async {
          opened++;
          return source;
        },
      );
      expect(id, isNull);
      expect(opened, 1);
      expect(source.calls, contains(startsWith('set_session_name:')));
      expect(source.calls.last, 'get_state');
    });

    test('fails when the cloned id equals the source id', () async {
      final source = _FakePi(state: sourceState());
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async => source,
      );
      expect(id, isNull);
    });

    test('fails when the new id cannot be reopened', () async {
      File(branchFile).writeAsStringSync('{"type":"session"}\n');
      final source = _FakePi(state: sourceState(), newSessionId: 'branch-1');
      final probe = _FakePi(state: branchState(id: 'fresh-9'));
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (id) async => id == 'source-1' ? source : probe,
      );
      expect(id, isNull);
      expect(probe.closed.isCompleted, isTrue);
    });

    test('fails when the reopened branch has no history', () async {
      File(branchFile).writeAsStringSync('{"type":"session"}\n');
      final source = _FakePi(state: sourceState(), newSessionId: 'branch-1');
      final probe = _FakePi(state: {...branchState(), 'messageCount': 0});
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (id) async => id == 'source-1' ? source : probe,
      );
      expect(id, isNull);
    });

    test('closes the child and returns null on timeout', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        cloneGate: Completer<void>(),
      );
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        timeout: const Duration(milliseconds: 200),
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.closed.isCompleted, isTrue);
      expect(source.forceClosed, isTrue);
    });

    test('closes the child and returns null when cancelled', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        cloneGate: Completer<void>(),
      );
      final cancel = Completer<void>();
      final pending = clonePiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        cancel: cancel.future,
        openSession: (_) async => source,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancel.complete();
      expect(await pending, isNull);
      expect(source.closed.isCompleted, isTrue);
      expect(source.forceClosed, isTrue);
    });

    test('skips unsupported targets and invalid session ids', () async {
      var opened = 0;
      Future<PiBranchSession> opener(String id) async {
        opened++;
        throw StateError('must not spawn');
      }

      expect(
        await clonePiBranch(
          target: RuntimeTarget.ssh('profile', label: 'box'),
          directory: temp.path,
          sessionId: 'source-1',
          openSession: opener,
        ),
        isNull,
      );
      expect(
        await clonePiBranch(
          target: RuntimeTarget.local(),
          directory: temp.path,
          sessionId: '../escape',
          openSession: opener,
        ),
        isNull,
      );
      expect(
        await clonePiBranch(
          target: RuntimeTarget.local(),
          directory: '  ',
          sessionId: 'source-1',
          openSession: opener,
        ),
        isNull,
      );
      expect(opened, 0);
    });
  });

  group('forkPiBranch', () {
    test(
      'forks at a listed entry, reopens the new id and closes both',
      () async {
        File(branchFile).writeAsStringSync('{"type":"session"}\n');
        final source = _FakePi(
          state: sourceState(),
          newSessionId: 'branch-1',
          forkMessages: candidates(),
        );
        final probe = _FakePi(state: branchState());
        final opened = <String>[];
        final id = await forkPiBranch(
          target: RuntimeTarget.local(),
          directory: temp.path,
          sessionId: 'source-1',
          entryId: 'entry-2',
          openSession: (id) async {
            opened.add(id);
            return id == 'source-1' ? source : probe;
          },
        );
        expect(id, 'branch-1');
        expect(opened, ['source-1', 'branch-1']);
        expect(source.calls, [
          'get_state',
          'get_fork_messages',
          'fork:entry-2',
          'get_state',
        ]);
        expect(probe.calls, ['get_state']);
        expect(source.closed.isCompleted, isTrue);
        expect(probe.closed.isCompleted, isTrue);
        expect(source.forceClosed, isFalse);
      },
    );

    test('never forks an entry id the session did not offer', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        forkMessages: candidates(),
      );
      var opened = 0;
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-404',
        openSession: (_) async {
          opened++;
          return source;
        },
      );
      expect(id, isNull);
      expect(opened, 1);
      expect(source.calls, ['get_state', 'get_fork_messages']);
      expect(source.closed.isCompleted, isTrue);
    });

    test('returns null when the fork receipt fails', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        forkMessages: candidates(),
        forkSuccess: false,
      );
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.calls, ['get_state', 'get_fork_messages', 'fork:entry-1']);
      expect(source.closed.isCompleted, isTrue);
    });

    test('returns null when an extension cancels the fork', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        forkMessages: candidates(),
        forkCancelled: true,
      );
      var opened = 0;
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        openSession: (_) async {
          opened++;
          return source;
        },
      );
      expect(id, isNull);
      expect(opened, 1);
      expect(source.calls.last, 'fork:entry-1');
      expect(source.closed.isCompleted, isTrue);
    });

    test('returns null when the fork keeps the same session id', () async {
      final source = _FakePi(state: sourceState(), forkMessages: candidates());
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.closed.isCompleted, isTrue);
    });

    test('returns null when the fork candidates cannot be listed', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        forkListSuccess: false,
      );
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.calls, ['get_state', 'get_fork_messages']);
    });

    test('refuses to fork when the process holds another session', () async {
      final source = _FakePi(
        state: {'sessionId': 'other', 'sessionFile': sourceFile},
        newSessionId: 'branch-1',
        forkMessages: candidates(),
      );
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.calls, ['get_state']);
      expect(source.closed.isCompleted, isTrue);
    });

    test(
      'persists a lazily written fork without renaming when asked',
      () async {
        final source = _FakePi(
          state: sourceState(),
          newSessionId: 'branch-1',
          newFile: branchFile,
          forkMessages: candidates(),
          onSetName: (_) =>
              File(branchFile).writeAsStringSync('{"type":"session"}\n'),
        );
        final probe = _FakePi(state: branchState());
        final id = await forkPiBranch(
          target: RuntimeTarget.local(),
          directory: temp.path,
          sessionId: 'source-1',
          entryId: 'entry-1',
          openSession: (id) async => id == 'source-1' ? source : probe,
        );
        expect(id, 'branch-1');
        expect(source.calls, [
          'get_state',
          'get_fork_messages',
          'fork:entry-1',
          'get_state',
          'set_session_name:branch-branch-1',
          'get_state',
        ]);
      },
    );

    test('fails closed when the fork never reaches disk', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        newFile: branchFile,
        forkMessages: candidates(),
      );
      var opened = 0;
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        openSession: (_) async {
          opened++;
          return source;
        },
      );
      expect(id, isNull);
      expect(opened, 1);
      expect(source.calls.last, 'get_state');
    });

    test('names the fork when a session name is given', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        newFile: branchFile,
        forkMessages: candidates(),
        onSetName: (_) =>
            File(branchFile).writeAsStringSync('{"type":"session"}\n'),
      );
      final probe = _FakePi(state: branchState());
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        sessionName: '  my branch  ',
        openSession: (id) async => id == 'source-1' ? source : probe,
      );
      expect(id, 'branch-1');
      expect(source.calls, [
        'get_state',
        'get_fork_messages',
        'fork:entry-1',
        'get_state',
        'set_session_name:my branch',
        'get_state',
      ]);
    });

    test('fails when the fork cannot be reopened', () async {
      File(branchFile).writeAsStringSync('{"type":"session"}\n');
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        forkMessages: candidates(),
      );
      final probe = _FakePi(state: branchState(id: 'fresh-9'));
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        openSession: (id) async => id == 'source-1' ? source : probe,
      );
      expect(id, isNull);
      expect(probe.closed.isCompleted, isTrue);
    });

    test('returns null and closes the child on timeout', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        forkMessages: candidates(),
        forkGate: Completer<void>(),
      );
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        timeout: const Duration(milliseconds: 200),
        openSession: (_) async => source,
      );
      expect(id, isNull);
      expect(source.closed.isCompleted, isTrue);
      expect(source.forceClosed, isTrue);
    });

    test('returns null and closes the child when cancelled', () async {
      final source = _FakePi(
        state: sourceState(),
        newSessionId: 'branch-1',
        forkMessages: candidates(),
        forkGate: Completer<void>(),
      );
      final cancel = Completer<void>();
      final pending = forkPiBranch(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        entryId: 'entry-1',
        cancel: cancel.future,
        openSession: (_) async => source,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancel.complete();
      expect(await pending, isNull);
      expect(source.closed.isCompleted, isTrue);
      expect(source.forceClosed, isTrue);
    });

    test('rejects blank entry ids and bad targets before spawning', () async {
      var opened = 0;
      Future<PiBranchSession> opener(String id) async {
        opened++;
        throw StateError('must not spawn');
      }

      for (final entryId in ['', '   ', 'a b']) {
        expect(
          await forkPiBranch(
            target: RuntimeTarget.local(),
            directory: temp.path,
            sessionId: 'source-1',
            entryId: entryId,
            openSession: opener,
          ),
          isNull,
        );
      }
      expect(
        await forkPiBranch(
          target: RuntimeTarget.ssh('profile', label: 'box'),
          directory: temp.path,
          sessionId: 'source-1',
          entryId: 'entry-1',
          openSession: opener,
        ),
        isNull,
      );
      expect(
        await forkPiBranch(
          target: RuntimeTarget.local(),
          directory: temp.path,
          sessionId: '../escape',
          entryId: 'entry-1',
          openSession: opener,
        ),
        isNull,
      );
      expect(opened, 0);
    });
  });

  group('listPiForkMessages', () {
    test('returns the offered user messages and closes the child', () async {
      final source = _FakePi(state: sourceState(), forkMessages: candidates());
      final messages = await listPiForkMessages(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async => source,
      );
      expect(messages, const [
        PiForkMessage(entryId: 'entry-1', text: 'hello'),
        PiForkMessage(entryId: 'entry-2', text: 'again'),
      ]);
      expect(source.calls, ['get_state', 'get_fork_messages']);
      expect(source.closed.isCompleted, isTrue);
    });

    test('returns an empty list for a session without user messages', () async {
      final source = _FakePi(state: sourceState());
      final messages = await listPiForkMessages(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async => source,
      );
      expect(messages, isEmpty);
      expect(messages, isNotNull);
    });

    test('skips malformed candidates', () async {
      final source = _FakePi(
        state: sourceState(),
        forkMessages: [
          {'entryId': 'entry-1', 'text': 'hello'},
          {'entryId': '', 'text': 'no id'},
          {'text': 'no entry id'},
          {'entryId': 7, 'text': 'numeric'},
          {'entryId': 'entry-2'},
        ],
      );
      final messages = await listPiForkMessages(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async => source,
      );
      expect(messages, const [
        PiForkMessage(entryId: 'entry-1', text: 'hello'),
        PiForkMessage(entryId: 'entry-2', text: ''),
      ]);
    });

    test('bounds the list to 200 messages of 2000 characters', () async {
      final long = 'x' * 3000;
      final source = _FakePi(
        state: sourceState(),
        forkMessages: [
          for (var i = 0; i < 250; i++) {'entryId': 'entry-$i', 'text': long},
        ],
      );
      final messages = await listPiForkMessages(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        openSession: (_) async => source,
      );
      expect(messages, hasLength(200));
      expect(messages!.first.entryId, 'entry-0');
      expect(messages.last.entryId, 'entry-199');
      expect(messages.every((m) => m.text.length == 2000), isTrue);
    });

    test('returns null when the candidates cannot be listed', () async {
      final source = _FakePi(state: sourceState(), forkListSuccess: false);
      expect(
        await listPiForkMessages(
          target: RuntimeTarget.local(),
          directory: temp.path,
          sessionId: 'source-1',
          openSession: (_) async => source,
        ),
        isNull,
      );
      expect(source.closed.isCompleted, isTrue);
    });

    test('returns null when the process holds another session', () async {
      final source = _FakePi(
        state: {'sessionId': 'other', 'sessionFile': sourceFile},
        forkMessages: candidates(),
      );
      expect(
        await listPiForkMessages(
          target: RuntimeTarget.local(),
          directory: temp.path,
          sessionId: 'source-1',
          openSession: (_) async => source,
        ),
        isNull,
      );
      expect(source.calls, ['get_state']);
      expect(source.closed.isCompleted, isTrue);
    });

    test('returns null after timeout and closes the child', () async {
      final source = _GatedFakePi(
        state: sourceState(),
        gate: Completer<void>().future,
      );
      final messages = await listPiForkMessages(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        timeout: const Duration(milliseconds: 200),
        openSession: (_) async => source,
      );
      expect(messages, isNull);
      expect(source.closed.isCompleted, isTrue);
      expect(source.forceClosed, isTrue);
    });

    test('returns null when cancelled and closes the child', () async {
      final gated = Completer<void>();
      final source = _GatedFakePi(state: sourceState(), gate: gated.future);
      final cancel = Completer<void>();
      final pending = listPiForkMessages(
        target: RuntimeTarget.local(),
        directory: temp.path,
        sessionId: 'source-1',
        cancel: cancel.future,
        openSession: (_) async => source,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancel.complete();
      expect(await pending, isNull);
      expect(source.closed.isCompleted, isTrue);
      expect(source.forceClosed, isTrue);
    });

    test('returns null for an unsupported target', () async {
      expect(
        await listPiForkMessages(
          target: RuntimeTarget.ssh('profile', label: 'box'),
          directory: temp.path,
          sessionId: 'source-1',
          openSession: (_) async => throw StateError('must not spawn'),
        ),
        isNull,
      );
    });
  });

  group('PiBranchRpc JSONL', () {
    test('asks for fork candidates and for a fork by entry id', () async {
      final harness = _RpcHarness();
      final listed = harness.rpc.getForkMessages();
      final forked = harness.rpc.forkFrom('entry-1');
      await pumpEventQueue();
      expect(harness.requests, [
        {'type': 'get_fork_messages', 'id': 'tp-branch-1'},
        {'type': 'fork', 'id': 'tp-branch-2', 'entryId': 'entry-1'},
      ]);
      harness.answer('tp-branch-1', 'get_fork_messages', {
        'messages': [
          {'entryId': 'entry-1', 'text': 'hello'},
        ],
      });
      harness.answer('tp-branch-2', 'fork', {'cancelled': false});
      expect(await listed, {
        'type': 'response',
        'id': 'tp-branch-1',
        'command': 'get_fork_messages',
        'success': true,
        'data': {
          'messages': [
            {'entryId': 'entry-1', 'text': 'hello'},
          ],
        },
      });
      expect((await forked)['success'], isTrue);
      await harness.exitChild();
      await harness.rpc.close();
    });

    test(
      'ignores blank, malformed, event and foreign response lines',
      () async {
        final harness = _RpcHarness();
        final pending = harness.rpc.getForkMessages();
        await pumpEventQueue();
        harness.sendRaw('\n');
        harness.sendRaw('not json\n');
        harness.sendRaw('{"type":"message_update","delta":"hi"}\n');
        harness.sendRaw(
          '{"type":"response","id":"someone-else","success":true}\n',
        );
        harness.sendRaw('{"type":"response","id":"tp-branch-1"}\n');
        final response = await pending;
        expect(response['type'], 'response');
        expect(response['id'], 'tp-branch-1');
        expect(response.length, 2);
        await harness.exitChild();
        await harness.rpc.close();
      },
    );

    test('times out a request that never gets a response', () async {
      final harness = _RpcHarness(
        requestTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        harness.rpc.getForkMessages(),
        throwsA(isA<TimeoutException>()),
      );
      await expectLater(
        harness.rpc.forkFrom('entry-1'),
        throwsA(isA<TimeoutException>()),
      );
      await harness.exitChild();
      await harness.rpc.close();
    });

    test('fails pending requests when the child exits', () async {
      final harness = _RpcHarness();
      final pending = harness.rpc.forkFrom('entry-1');
      final failed = expectLater(pending, throwsA(isA<StateError>()));
      await pumpEventQueue();
      await harness.exitChild();
      await failed;
    });

    test('writes a session name and refuses requests after close', () async {
      final harness = _RpcHarness();
      final named = harness.rpc.setSessionName('my branch');
      await pumpEventQueue();
      expect(harness.requests.single, {
        'type': 'set_session_name',
        'id': 'tp-branch-1',
        'name': 'my branch',
      });
      harness.answer('tp-branch-1', 'set_session_name', null);
      await named;
      await harness.exitChild();
      await harness.rpc.close();
      await expectLater(
        harness.rpc.getForkMessages(),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        harness.rpc.forkFrom('entry-1'),
        throwsA(isA<StateError>()),
      );
    });

    test('force-closes by killing the child', () async {
      final harness = _RpcHarness();
      await harness.rpc.close(force: true);
      verify(() => harness.process.kill()).called(1);
    });
  });
}

/// A fake that blocks the first `get_state` on [gate] so cancellation can land
/// mid-flight.
class _GatedFakePi extends _FakePi {
  _GatedFakePi({required super.state, required this.gate});

  final Future<void> gate;

  @override
  Future<PiRpcResponse> getState() async {
    await gate;
    return super.getState();
  }
}
