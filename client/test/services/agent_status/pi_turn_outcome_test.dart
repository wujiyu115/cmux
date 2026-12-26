import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/agent_attention_cubit.dart';
import 'package:teampilot/models/cli_tool.dart';
import 'package:teampilot/services/agent_status/agent_attention_state.dart';
import 'package:teampilot/services/agent_status/agent_hook_installer.dart';
import 'package:teampilot/services/agent_status/agent_status_event.dart';
import 'package:teampilot/services/agent_status/agent_status_normalizer.dart';
import 'package:teampilot/services/agent_status/agent_turn_outcome.dart';
import 'package:teampilot/services/notification/agent_attention_notification_service.dart';

class _Emit {
  _Emit(this.title, this.body, this.subtitle);
  final String title;
  final String body;
  final String? subtitle;
}

/// End-to-end coverage for the Pi terminal side: a hook payload posted to the
/// loopback gateway is normalized, applied to the seat, and turned into a
/// user-visible notice whose copy says finished / cancelled / failed.
void main() {
  late AgentAttentionCubit attention;
  late List<_Emit> emitted;
  late List<AgentNotice> forwarded;

  AgentStatusEvent? normalizePi(Map<String, Object?> body) =>
      AgentStatusNormalizer.normalize(cli: CliTool.claude, body: body);

  AgentAttentionNotificationService build() =>
      AgentAttentionNotificationService(
        attention: attention,
        isAppFocused: () async => false,
        showSystemNotification:
            ({required title, required body, subtitle, payload}) async {
              emitted.add(_Emit(title, body, subtitle));
            },
        recorder: () => null,
        resolveContext: () => const AgentAttentionNotifyContext(
          enabled: true,
          titles: {
            AgentNoticeKind.done: 'done-title',
            AgentNoticeKind.interrupted: 'interrupted-title',
            AgentNoticeKind.waiting: 'waiting-title',
          },
          bodies: {
            AgentNoticeKind.done: 'done-body',
            AgentNoticeKind.interrupted: 'interrupted-body',
            AgentNoticeKind.waiting: 'waiting-body',
          },
          failedTitle: 'failed-title',
          failedBody: 'failed-body',
        ),
        onAgentNotice: (notice, _) => forwarded.add(notice),
      );

  void applyBody(Map<String, Object?> body) {
    final event = normalizePi(body);
    expect(event, isNotNull, reason: 'payload must normalize: $body');
    attention.applyEvent(
      sessionId: 's1',
      memberId: 's1',
      event: event!,
      skipPermissions: false,
    );
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// Mirrors what the pi extension posts at the end of a run.
  Map<String, Object?> piSettled({
    required String? outcome,
    bool aborted = false,
    Map<String, Object?>? extra,
  }) => {
    'hook_event_name': 'Stop',
    'is_interrupt': aborted,
    if (outcome != null) 'turn_outcome': outcome,
    ...?extra,
  };

  setUp(() {
    attention = AgentAttentionCubit(pruneInterval: null);
    emitted = [];
    forwarded = [];
  });

  tearDown(() => attention.close());

  group('normalizer turn outcome', () {
    test('Pi failed turn is done with a failed outcome', () {
      final e = normalizePi(piSettled(outcome: 'failed'));
      expect(e?.state, AgentSeatAttention.done);
      expect(e?.outcome, AgentTurnOutcome.failed);
      expect(e?.interrupted, isFalse);
    });

    test('Pi cancelled turn sets both outcome and legacy flag', () {
      final e = normalizePi(piSettled(outcome: 'cancelled', aborted: true));
      expect(e?.outcome, AgentTurnOutcome.cancelled);
      expect(e?.interrupted, isTrue);
    });

    test('explicit cancel wins over a failure word', () {
      final e = normalizePi(piSettled(outcome: 'failed', aborted: true));
      expect(e?.outcome, AgentTurnOutcome.cancelled);
      expect(e?.interrupted, isTrue);
    });

    test('cancel word in turn_outcome alone also cancels', () {
      final e = normalizePi(piSettled(outcome: 'aborted'));
      expect(e?.outcome, AgentTurnOutcome.cancelled);
      expect(e?.interrupted, isTrue);
    });

    test('stop_reason is honoured when turn_outcome is absent', () {
      expect(
        normalizePi({
          'hook_event_name': 'Stop',
          'stop_reason': 'error',
        })?.outcome,
        AgentTurnOutcome.failed,
      );
      expect(
        normalizePi({
          'hook_event_name': 'Stop',
          'stop_reason': 'aborted',
        })?.outcome,
        AgentTurnOutcome.cancelled,
      );
      expect(
        normalizePi({
          'hook_event_name': 'Stop',
          'stop_reason': 'stop',
        })?.outcome,
        AgentTurnOutcome.completed,
      );
    });

    test('legacy Stop payload without result fields stays completed', () {
      final e = normalizePi({'hook_event_name': 'Stop'});
      expect(e?.outcome, AgentTurnOutcome.completed);
      expect(e?.interrupted, isFalse);
    });

    test('legacy Stop is_interrupt stays cancelled', () {
      final e = normalizePi({'hook_event_name': 'Stop', 'is_interrupt': true});
      expect(e?.outcome, AgentTurnOutcome.cancelled);
    });

    test('Claude StopFailure is a failure, not a completion', () {
      final e = AgentStatusNormalizer.normalize(
        cli: CliTool.claude,
        body: {'hook_event_name': 'StopFailure'},
      );
      expect(e?.state, AgentSeatAttention.done);
      expect(e?.outcome, AgentTurnOutcome.failed);
    });

    test('non-terminal states carry no outcome', () {
      final e = normalizePi({'hook_event_name': 'PreToolUse'});
      expect(e?.state, AgentSeatAttention.working);
      expect(e?.outcome, isNull);
    });
  });

  group('terminal notices', () {
    test('401 failure notifies as failed, not as finished', () async {
      build().start();
      applyBody({'hook_event_name': 'UserPromptSubmit'});
      await settle();
      applyBody(piSettled(outcome: 'failed'));
      await settle();

      expect(emitted, hasLength(1));
      expect(emitted.single.title, 'failed-title');
      expect(emitted.single.body, 'failed-body');
      expect(forwarded.single.outcome, AgentTurnOutcome.failed);
      expect(
        attention.state.workspaceAgentStatus({'s1'}),
        WorkspaceAgentStatus.interrupted,
      );
    });

    test('429 then retry that succeeds notifies as done', () async {
      // The extension posts only the settled result; the transient error turn
      // is cleared by the successful retry, so only a completed edge arrives.
      build().start();
      applyBody({'hook_event_name': 'UserPromptSubmit'});
      await settle();
      applyBody(piSettled(outcome: 'completed'));
      await settle();

      expect(emitted.single.body, 'done-body');
      expect(emitted.single.title, 'done-title');
      expect(forwarded.single.outcome, AgentTurnOutcome.completed);
      expect(
        attention.state.workspaceAgentStatus({'s1'}),
        WorkspaceAgentStatus.done,
      );
    });

    test(
      'cancel while waiting for a retry is a cancel, not a failure',
      () async {
        build().start();
        applyBody({'hook_event_name': 'UserPromptSubmit'});
        await settle();
        applyBody(piSettled(outcome: 'failed', aborted: true));
        await settle();

        expect(emitted.single.title, 'interrupted-title');
        expect(emitted.single.body, 'interrupted-body');
        expect(forwarded.single.outcome, AgentTurnOutcome.cancelled);
      },
    );

    test('settle with no reply is reported as failed', () async {
      build().start();
      applyBody({'hook_event_name': 'UserPromptSubmit'});
      await settle();
      applyBody(piSettled(outcome: 'failed'));
      await settle();

      expect(emitted.single.body, 'failed-body');
    });

    test(
      'extension hints and provider error text never reach the notice',
      () async {
        const rawError = 'HTTP 401 invalid api key sk-secret-123';
        build().start();
        applyBody({'hook_event_name': 'UserPromptSubmit'});
        await settle();
        applyBody(
          piSettled(
            outcome: 'failed',
            extra: {
              'error_message': rawError,
              'errorMessage': rawError,
              'extension_hint': rawError,
            },
          ),
        );
        await settle();

        expect(emitted.single.title, 'failed-title');
        expect(emitted.single.body, 'failed-body');
        expect(emitted.single.subtitle, isNot(contains('sk-secret')));
        expect(emitted.single.body, isNot(contains('HTTP')));
      },
    );

    test('disconnect clears the seat without a failure notice', () async {
      build().start();
      applyBody({'hook_event_name': 'UserPromptSubmit'});
      await settle();
      attention.clearSeat(sessionId: 's1', memberId: 's1');
      await settle();

      expect(emitted, isEmpty);
      expect(
        attention.state.workspaceAgentStatus({'s1'}),
        WorkspaceAgentStatus.none,
      );
    });
  });

  group('pi hook source', () {
    test('reports the turn result and never forwards error text', () {
      final body = agentHookPiScriptBody;
      expect(body, contains('turn_end'));
      expect(body, contains('turn_outcome'));
      expect(body, contains('sawTurn'));
      expect(body, isNot(contains('errorMessage')));
      expect(body, isNot(contains('error_message')));
    });

    test('reference copy stays in sync with the installer body', () {
      final file = File('lib/services/agent_status/agent_hook_pi_body.ts');
      final reference = file.readAsStringSync();
      final tail = agentHookPiScriptBody.substring(
        agentHookPiScriptBody.indexOf('export default function'),
      );
      expect(reference, contains(tail.trimRight()));
    });
  });
}
