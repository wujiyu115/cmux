import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/agent_schedule_git.dart';
import 'package:teampilot/services/chat/agent_schedule_store.dart';
import 'package:teampilot/services/chat/agent_task_board.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/git/git_command_runner.dart';

class _Agent extends Mock implements RpcChat {}

const _ready = ChatTranscriptSnapshot(controls: ChatControls(ready: true));
const _headA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _headB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _headC = 'cccccccccccccccccccccccccccccccccccccccc';

/// Fake runner: `git rev-parse --verify HEAD` returns [_stdout] / [_stderr].
class _FakeGit implements GitCommandRunner {
  final calls = <(String, List<String>)>[];
  String stdout = _headA;
  String stderr = '';
  int exitCode = 0;
  Object? throws;
  Completer<void>? gate;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add((dir, [...args]));
    if (gate case final pending?) await pending.future;
    if (throws case final error?) throw error;
    return GitCommandResult(exitCode: exitCode, stdout: stdout, stderr: stderr);
  }
}

_Agent _worker(
  String dir, {
  ValueNotifier<ChatTranscriptSnapshot>? state,
  RuntimeTarget? target,
}) {
  final agent = _Agent();
  when(() => agent.transcript).thenReturn(state ?? ValueNotifier(_ready));
  when(() => agent.directory).thenReturn(dir);
  when(() => agent.target).thenReturn(target ?? RuntimeTarget.local());
  when(
    () => agent.dispatchConfirmed(
      any(),
      any(),
      requestId: any(named: 'requestId'),
    ),
  ).thenReturn(true);
  return agent;
}

void _finish(ValueNotifier<ChatTranscriptSnapshot> state, String outcome) {
  state.value = const ChatTranscriptSnapshot(
    busy: true,
    controls: ChatControls(ready: true),
  );
  state.value = ChatTranscriptSnapshot(
    controls: ChatControls(ready: true, turnOutcome: outcome),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AgentScheduleGit previousGit;

  setUp(() => previousGit = AgentScheduleGit.instance);
  tearDown(() => AgentScheduleGit.instance = previousGit);

  test('git guard reads HEAD through the runner without a shell', () async {
    final runner = _FakeGit();
    final guard = AgentScheduleGit(runner: runner);
    expect(guard.supports(RuntimeTarget.local()), isTrue);
    expect(guard.supports(RuntimeTarget.ssh('work', label: 'Work')), isFalse);

    final baseline = await guard.check(directory: '/repo', baseline: null);
    expect(baseline.verdict, AgentGitGuardVerdict.baseline);
    expect(baseline.head, _headA);
    expect(runner.calls.single.$1, '/repo');
    expect(runner.calls.single.$2, ['rev-parse', '--verify', 'HEAD']);

    runner.stdout = '$_headA\n';
    final unchanged = await guard.check(directory: '/repo', baseline: _headA);
    expect(unchanged.verdict, AgentGitGuardVerdict.unchanged);
    expect(unchanged.head, _headA);

    runner.stdout = _headB;
    final changed = await guard.check(directory: '/repo', baseline: _headA);
    expect(changed.verdict, AgentGitGuardVerdict.changed);
    expect(changed.head, _headB);

    runner.exitCode = 128;
    runner.stdout = '';
    runner.stderr = 'fatal: not a git repository';
    final bad = await guard.check(directory: '/repo', baseline: _headA);
    expect(bad.verdict, AgentGitGuardVerdict.failed);
    expect(bad.error, contains('not a git repository'));

    runner.exitCode = 0;
    runner.throws = StateError('boom');
    expect(
      (await guard.check(directory: '/repo', baseline: _headA)).verdict,
      AgentGitGuardVerdict.failed,
    );
    expect(
      (await guard.check(directory: '  ', baseline: _headA)).verdict,
      AgentGitGuardVerdict.failed,
    );
  });

  test(
    'stored schedule keeps precheck and baseline, old rows still decode',
    () async {
      final destination = (
        workspace: 'a',
        target: 'local',
        cwd: '/repo',
        command: NativeChatCommand.pi,
        profile: null,
      );
      final legacy = jsonEncode({
        'workspace': 'a',
        'target': 'local',
        'cwd': '/repo',
        'agent': 'pi',
        'profile': null,
        'prompt': 'nightly',
        'minutes': 30,
        'anchor': 1000,
        'paused': true,
      });
      final old = StoredSchedule.decode('old', legacy);
      expect(old.precheck, AgentPrecheck.none);
      expect(old.gitBaseline, isNull);

      final encoded = StoredSchedule(
        'new',
        destination,
        'nightly',
        30,
        DateTime.fromMillisecondsSinceEpoch(1000),
        false,
        precheck: AgentPrecheck.gitHeadChanged,
        gitBaseline: _headB,
      ).encode();
      final decoded = StoredSchedule.decode('new', encoded);
      expect(decoded.precheck, AgentPrecheck.gitHeadChanged);
      expect(decoded.gitBaseline, _headB);

      final unknown = jsonDecode(legacy) as Map<String, Object?>;
      unknown['precheck'] = 'removedInFuture';
      expect(
        () => StoredSchedule.decode('x', jsonEncode(unknown)),
        throwsFormatException,
      );
    },
  );

  group('scheduled git guard', () {
    late _FakeGit runner;
    late ValueNotifier<ChatTranscriptSnapshot> state;
    late _Agent worker;
    late AgentTaskBoard board;
    late AgentSchedule job;

    Future<void> setUpBoard({
      RuntimeTarget? target,
      bool persist = false,
    }) async {
      state = ValueNotifier(_ready);
      worker = _worker('/wt/s', state: state, target: target);
      board = AgentTaskBoard((id) => id == 's' ? worker : null);
      addTearDown(board.dispose);
      if (persist) {
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();
        board.store = AgentScheduleStore(preferences, 'local');
        board.destinationFor = (id) => (
          workspace: 'a',
          target: target?.id ?? 'local',
          cwd: '/wt/s',
          command: NativeChatCommand.pi,
          profile: null,
        );
      }
      expect(board.schedule({'s': worker}, 'nightly', 30, persist: persist), {
        's',
      });
      job = board.scheduleFor('s')!;
      board.setPrecheck('s', AgentPrecheck.gitHeadChanged);
    }

    void disableDispatch() {
      when(
        () => worker.dispatchConfirmed(
          any(),
          any(),
          requestId: any(named: 'requestId'),
        ),
      ).thenReturn(false);
    }

    void verifyNoDispatch() => verifyNever(
      () => worker.dispatchConfirmed(
        any(),
        any(),
        requestId: any(named: 'requestId'),
      ),
    );

    setUp(() {
      runner = _FakeGit();
      AgentScheduleGit.instance = AgentScheduleGit(runner: runner);
    });

    test('first tick records baseline, later ticks need a new HEAD', () async {
      await setUpBoard();
      await board.runScheduledNow('s');
      expect(job.history.first.status, AgentRunStatus.skipped);
      expect(job.gitBaseline, _headA);
      verifyNoDispatch();

      await board.runScheduledNow('s');
      expect(job.history.first.status, AgentRunStatus.skipped);
      verifyNoDispatch();

      runner.stdout = _headB;
      await board.runScheduledNow('s');
      expect(job.history.first.status, AgentRunStatus.running);
      verify(
        () => worker.dispatchConfirmed(
          'send',
          'nightly',
          requestId: any(named: 'requestId'),
        ),
      ).called(1);
      _finish(state, 'completed');
      expect(job.history.first.status, AgentRunStatus.completed);
      expect(job.gitBaseline, _headB);

      await board.runScheduledNow('s');
      expect(job.history.first.status, AgentRunStatus.skipped);
      verifyNoDispatch();
    });

    test(
      'git errors and failed runs never dispatch or move baseline',
      () async {
        await setUpBoard();
        await board.runScheduledNow('s');
        expect(job.gitBaseline, _headA);

        runner.exitCode = 128;
        runner.stdout = '';
        runner.stderr = 'fatal: not a git repository';
        await board.runScheduledNow('s');
        expect(job.history.first.status, AgentRunStatus.failed);
        expect(job.history.first.detail, contains('not a git repository'));
        expect(job.gitBaseline, _headA);
        verifyNoDispatch();

        runner
          ..exitCode = 0
          ..stderr = ''
          ..stdout = _headC;
        disableDispatch();
        await board.runScheduledNow('s');
        expect(job.history.first.status, AgentRunStatus.failed);
        expect(job.gitBaseline, _headA);
      },
    );

    test('remote targets are never inspected locally', () async {
      await setUpBoard(target: RuntimeTarget.ssh('work', label: 'Work'));
      await board.runScheduledNow('s');
      expect(job.history.first.status, AgentRunStatus.failed);
      expect(job.gitBaseline, isNull);
      expect(runner.calls, isEmpty);
      verifyNoDispatch();
    });

    test(
      'a pending check serializes ticks and honors pause and removal',
      () async {
        await setUpBoard();
        await board.runScheduledNow('s');
        expect(job.gitBaseline, _headA);

        runner
          ..stdout = _headB
          ..gate = Completer<void>();
        final first = board.runScheduledNow('s');
        await Future<void>.delayed(Duration.zero);
        // A second tick while the repository is being read must not dispatch.
        await board.runScheduledNow('s');
        expect(job.history.first.status, AgentRunStatus.skipped);
        verifyNoDispatch();

        board.toggle('s');
        expect(job.paused, isTrue);
        runner.gate!.complete();
        await first;
        verifyNoDispatch();
        expect(job.gitBaseline, _headA);

        // Resumed: the pending change still dispatches once.
        board.toggle('s');
        await board.runScheduledNow('s');
        expect(job.history.first.status, AgentRunStatus.running);
        _finish(state, 'completed');
        expect(job.gitBaseline, _headB);
      },
    );

    test('changing the guard during a read invalidates the old HEAD', () async {
      await setUpBoard();
      await board.runScheduledNow('s');
      runner
        ..stdout = _headB
        ..gate = Completer<void>();
      final pending = board.runScheduledNow('s');
      await Future<void>.delayed(Duration.zero);
      board.setPrecheck('s', AgentPrecheck.none);
      board.setPrecheck('s', AgentPrecheck.gitHeadChanged);
      runner.gate!.complete();
      await pending;
      verifyNoDispatch();
      expect(job.gitBaseline, isNull);
    });

    test('removing a job cancels an in-flight check', () async {
      await setUpBoard();
      await board.runScheduledNow('s');
      expect(job.gitBaseline, _headA);
      runner
        ..stdout = _headB
        ..gate = Completer<void>();
      final pending = board.runScheduledNow('s');
      await Future<void>.delayed(Duration.zero);
      board.remove('s');
      expect(board.scheduleFor('s'), isNull);
      runner.gate!.complete();
      await pending;
      verifyNoDispatch();
      expect(job.history.first.status, AgentRunStatus.skipped);
      expect(job.gitBaseline, _headA);
    });

    test(
      'persisted jobs save precheck and baseline and restore paused',
      () async {
        await setUpBoard(persist: true);
        await board.runScheduledNow('s');
        expect(job.gitBaseline, _headA);
        board.toggle('s');
        expect(job.paused, isTrue);
        final store = board.store!;
        await store.flushed;
        final saved = store.read().single;
        expect(saved.precheck, AgentPrecheck.gitHeadChanged);
        expect(saved.gitBaseline, _headA);

        final restoredBoard = AgentTaskBoard((id) => id == 'n' ? worker : null)
          ..store = store
          ..destinationFor = board.destinationFor;
        addTearDown(restoredBoard.dispose);
        restoredBoard.restore(saved, 'n', worker);
        final restored = restoredBoard.scheduleFor('n')!;
        expect(restored.paused, isTrue);
        expect(restored.precheck, AgentPrecheck.gitHeadChanged);
        expect(restored.gitBaseline, _headA);

        restoredBoard.toggle('n');
        await restoredBoard.runScheduledNow('n');
        expect(restored.history.first.status, AgentRunStatus.skipped);
        verifyNoDispatch();

        runner.stdout = _headB;
        await restoredBoard.runScheduledNow('n');
        expect(restored.history.first.status, AgentRunStatus.running);
        _finish(state, 'completed');
        await store.flushed;
        expect(store.read().single.gitBaseline, _headB);
      },
    );

    test('re-selecting the guard starts from a fresh baseline', () async {
      await setUpBoard();
      await board.runScheduledNow('s');
      expect(job.gitBaseline, _headA);
      board.setPrecheck('s', AgentPrecheck.none);
      expect(job.gitBaseline, isNull);
      board.setPrecheck('s', AgentPrecheck.gitHeadChanged);
      runner.stdout = _headB;
      await board.runScheduledNow('s');
      expect(job.history.first.status, AgentRunStatus.skipped);
      expect(job.gitBaseline, _headB);
      verifyNoDispatch();
    });
  });
}
