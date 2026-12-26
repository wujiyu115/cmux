import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/pi_outbox.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/theme/app_typography_scale.dart';

class _Action {
  const _Action(this.action, this.payload);
  final String action;
  final Map<String, Object?> payload;
}

ChatControls _controls({
  List<String> outbox = const ['first', 'second'],
  int revision = 4,
  bool supported = true,
  bool paused = false,
  bool sending = false,
}) => ChatControls(
  ready: true,
  outbox: outbox,
  outboxRevision: revision,
  outboxSupported: supported,
  outboxPaused: paused,
  outboxSending: sending,
);

Widget _wrap(
  ChatControls controls, {
  required Future<bool> Function(String, String, String?) onAction,
  bool enabled = true,
  double width = 360,
}) {
  final theme = ThemeData(useMaterial3: true);
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: theme,
    home: TpTheme(
      data: TpThemeData.fromColorScheme(
        theme.colorScheme,
        scale: 1.0,
        controlScale: AppTypographyScale.standard.multiplier,
      ),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: PiOutbox(
              controls: controls,
              foreground: theme.colorScheme.onSurface,
              onAction: onAction,
              enabled: enabled,
            ),
          ),
        ),
      ),
    ),
  );
}

Future<List<_Action>> _pump(
  WidgetTester tester,
  ChatControls controls, {
  bool enabled = true,
  double width = 360,
  bool settle = true,
}) async {
  final actions = <_Action>[];
  await tester.pumpWidget(
    _wrap(
      controls,
      enabled: enabled,
      width: width,
      onAction: (action, value, id) async {
        actions.add(
          _Action(action, (jsonDecode(value) as Map).cast<String, Object?>()),
        );
        return true;
      },
    ),
  );
  if (settle) await tester.pump();
  return actions;
}

void main() {
  testWidgets('hides entirely without a supported non-empty outbox', (
    tester,
  ) async {
    await _pump(tester, _controls(supported: false));
    expect(find.byKey(piOutboxKey), findsNothing);

    await _pump(tester, _controls(outbox: const []));
    expect(find.byKey(piOutboxKey), findsNothing);
  });

  testWidgets('renders queued items in order with header actions', (
    tester,
  ) async {
    await _pump(tester, _controls(outbox: const ['alpha', 'beta', 'gamma']));
    expect(find.byKey(piOutboxKey), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsOneWidget);
    expect(find.text('gamma'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(piOutboxItemKey(0))).dy,
      lessThan(tester.getTopLeft(find.byKey(piOutboxItemKey(1))).dy),
    );
    expect(find.byKey(piOutboxPauseKey), findsOneWidget);
    expect(find.byKey(piOutboxSendAllKey), findsOneWidget);
  });

  testWidgets('emits steer, move and remove payloads with revision', (
    tester,
  ) async {
    final actions = await _pump(tester, _controls(revision: 7));

    await tester.tap(find.byKey(piOutboxSteerKey(1)));
    await tester.pump();
    expect(actions.last.payload, {'op': 'steer', 'version': 7, 'index': 1});

    await tester.tap(find.byKey(piOutboxMoveDownKey(0)));
    await tester.pump();
    expect(actions.last.payload, {
      'op': 'move',
      'version': 7,
      'index': 0,
      'to': 1,
    });

    await tester.tap(find.byKey(piOutboxMoveUpKey(1)));
    await tester.pump();
    expect(actions.last.payload, {
      'op': 'move',
      'version': 7,
      'index': 1,
      'to': 0,
    });

    await tester.tap(find.byKey(piOutboxRemoveKey(0)));
    await tester.pump();
    expect(actions.last.payload, {'op': 'remove', 'version': 7, 'index': 0});
    expect(actions.every((a) => a.action == 'outbox'), isTrue);
  });

  testWidgets('edge move buttons are disabled', (tester) async {
    await _pump(tester, _controls(outbox: const ['a', 'b']));
    final up = tester.widget<TpIconButton>(find.byKey(piOutboxMoveUpKey(0)));
    final down = tester.widget<TpIconButton>(
      find.byKey(piOutboxMoveDownKey(1)),
    );
    expect(up.enabled, isFalse);
    expect(down.enabled, isFalse);
    expect(
      tester.widget<TpIconButton>(find.byKey(piOutboxMoveDownKey(0))).enabled,
      isTrue,
    );
  });

  testWidgets('edit saves new text then closes the editor', (tester) async {
    final actions = await _pump(tester, _controls(revision: 2));

    await tester.tap(find.byKey(piOutboxEditKey(0)));
    await tester.pump();
    expect(find.byKey(piOutboxEditFieldKey), findsOneWidget);

    await tester.enterText(find.byKey(piOutboxEditFieldKey), 'edited text');
    await tester.tap(find.byKey(piOutboxEditSaveKey));
    await tester.pump();
    await tester.pump();

    expect(actions, hasLength(1));
    expect(actions.single.payload, {
      'op': 'edit',
      'version': 2,
      'index': 0,
      'text': 'edited text',
    });
    expect(find.byKey(piOutboxEditFieldKey), findsNothing);
  });

  testWidgets('edit cancels without emitting an action', (tester) async {
    final actions = await _pump(tester, _controls());

    await tester.tap(find.byKey(piOutboxEditKey(1)));
    await tester.pump();
    await tester.enterText(find.byKey(piOutboxEditFieldKey), 'nope');
    await tester.tap(find.byKey(piOutboxEditCancelKey));
    await tester.pump();
    await tester.pump();

    expect(actions, isEmpty);
    expect(find.byKey(piOutboxEditFieldKey), findsNothing);
  });

  testWidgets('pause, resume and sendAll emit their ops', (tester) async {
    final actions = await _pump(tester, _controls(revision: 9));

    await tester.tap(find.byKey(piOutboxPauseKey));
    await tester.pump();
    expect(actions.last.payload, {'op': 'pause', 'version': 9});

    await tester.tap(find.byKey(piOutboxSendAllKey));
    await tester.pump();
    expect(actions.last.payload, {'op': 'sendAll', 'version': 9});

    final resumed = await _pump(tester, _controls(revision: 9, paused: true));
    await tester.tap(find.byKey(piOutboxPauseKey));
    await tester.pump();
    expect(resumed.single.payload, {'op': 'resume', 'version': 9});
  });

  testWidgets('sending state disables actions and shows a spinner', (
    tester,
  ) async {
    final actions = await _pump(tester, _controls(sending: true));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(piOutboxSendAllKey));
    await tester.tap(find.byKey(piOutboxSteerKey(0)));
    await tester.pump();
    expect(actions, isEmpty);
  });

  testWidgets('enabled false disables every action', (tester) async {
    final actions = await _pump(tester, _controls(), enabled: false);
    await tester.tap(find.byKey(piOutboxSendAllKey));
    await tester.tap(find.byKey(piOutboxPauseKey));
    await tester.tap(find.byKey(piOutboxSteerKey(0)));
    await tester.tap(find.byKey(piOutboxRemoveKey(1)));
    await tester.pump();
    expect(actions, isEmpty);
  });

  testWidgets('narrow phone width does not overflow', (tester) async {
    tester.view.physicalSize = const Size(240, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pump(
      tester,
      _controls(
        outbox: const [
          'a fairly long queued prompt that should wrap or ellipsize cleanly',
          'short',
        ],
      ),
      width: 220,
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(piOutboxKey), findsOneWidget);

    await tester.tap(find.byKey(piOutboxEditKey(0)));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
