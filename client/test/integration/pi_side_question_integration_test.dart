@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/pi_rpc_chat.dart';
import 'package:teampilot/services/chat/pi_side_question.dart';
import 'package:teampilot/services/cli/cli_tool_locator.dart';

import 'support/pi_rpc_local_provider.dart';

Future<ChatTranscriptSnapshot> _until(
  PiRpcChat chat,
  bool Function(ChatTranscriptSnapshot) test,
) async {
  final result = Completer<ChatTranscriptSnapshot>();
  void check() {
    final state = chat.transcript.value;
    if (!result.isCompleted &&
        (state.controls?.failed == true || test(state))) {
      result.complete(state);
    }
  }

  chat.transcript.addListener(check);
  try {
    check();
    final state = await result.future.timeout(const Duration(seconds: 30));
    expect(state.controls?.failed, isFalse);
    return state;
  } finally {
    chat.transcript.removeListener(check);
  }
}

void main() {
  test(
    'two live local Pi sessions keep approvals, histories and turns independent',
    () async {
      final path = await const CliToolLocator(
        'pi',
      ).locate(includeShellFallback: false);
      if (path == null) {
        markTestSkipped('pi not on PATH');
        return;
      }
      final provider = await PiRpcLocalProvider.start(
        CliToolLocator.resolveSpawnExecutable(path),
      );
      addTearDown(provider.dispose);
      provider.firstDeltaSeen.complete();
      Future<PiRpcChat> open() async {
        Process? process;
        final chat = PiRpcChat(
          target: RuntimeTarget.local(),
          directory: provider.workDir.path,
          spawn: (_, cwd) async => process = await provider.spawn(cwd),
        );
        addTearDown(() async {
          chat.dispose();
          await process?.exitCode.timeout(const Duration(seconds: 6));
        });
        await chat.start();
        return chat;
      }

      final main = await open();
      await _until(main, (s) => s.controls?.ready == true);
      expect(await main.dispatchConfirmed('send', 'keep main private'), isTrue);
      final pending = await _until(main, (s) => s.controls?.dialog != null);
      final sid = pending.sessionId!;
      final ticket = pending.controls!.sideTicket!;
      final approval = pending.controls!.dialog!['id'] as String;
      late PiRpcChat side;
      var opened = 0;
      Future<String?> ask() => dispatchPiSideQuestion(
        source: main,
        sessionId: sid,
        ticket: ticket,
        question: 'independent question',
        active: () => true,
        open: (current) async {
          opened++;
          side = await open();
          return (id: 'side', chat: side, valid: () => true);
        },
      );
      final sent = ask();
      expect(await ask(), isNull);
      expect(await sent, 'side');
      expect(await ask(), isNull);
      expect(opened, 1);
      final sidePending = await _until(side, (s) => s.controls?.dialog != null);
      expect(sidePending.sessionId, isNot(sid));
      expect(provider.requests, hasLength(2));
      expect(
        jsonEncode(provider.requests.last),
        contains('independent question'),
      );
      expect(
        jsonEncode(provider.requests.last),
        isNot(contains('keep main private')),
      );
      expect(
        side.act(
          'answer',
          'true',
          requestId: sidePending.controls!.dialog!['id'] as String,
        ),
        isTrue,
      );
      await _until(
        side,
        (s) => !s.busy && s.controls?.turnOutcome == 'completed',
      );
      expect(main.transcript.value.busy, isTrue);
      expect(main.transcript.value.controls!.dialog!['id'], approval);
      expect(main.transcript.value.controls!.outbox, isEmpty);
      expect(
        main.transcript.value.rows.any(
          (r) => r.text.contains('independent question'),
        ),
        isFalse,
      );
      expect(main.act('answer', 'true', requestId: approval), isTrue);
      await _until(
        main,
        (s) => !s.busy && s.controls?.turnOutcome == 'completed',
      );
      expect(main.transcript.value.controls!.sideTicket, isNull);
      expect(provider.requests, hasLength(4));
      expect(provider.hasSessionFile(sid), isTrue);
      expect(provider.hasSessionFile(sidePending.sessionId!), isTrue);
    },
  );
}
