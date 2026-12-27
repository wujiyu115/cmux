import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/voice_input_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mirror_chat_voice.dart';
import 'package:teampilot/repositories/voice_input_repository.dart';
import 'package:teampilot/services/stt/stt_provider.dart';

import '../../support/fake_stt_provider.dart';

void main() {
  late VoiceInputCubit voice;
  late FakeSttProvider provider;
  late TextEditingController controller;
  late ValueNotifier<bool> visible;

  setUp(() {
    provider = FakeSttProvider();
    voice = VoiceInputCubit(
      repository: InMemoryVoiceInputRepository(),
      providerFactory: (_, _) => provider,
    );
    controller = TextEditingController();
    visible = ValueNotifier<bool>(true);
  });

  tearDown(() async {
    await voice.close();
    controller.dispose();
    visible.dispose();
  });

  Future<void> pump(
    WidgetTester tester, {
    bool enabled = true,
    bool wrapInTickerMode = false,
  }) async {
    final button = MirrorChatVoice(
      controller: controller,
      enabled: enabled,
      foreground: const Color(0xFF112233),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(
            child: BlocProvider.value(
              value: voice,
              child: wrapInTickerMode
                  ? ValueListenableBuilder<bool>(
                      valueListenable: visible,
                      builder: (context, show, child) =>
                          TickerMode(enabled: show, child: button),
                    )
                  : button,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.byType(MirrorChatVoice));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('matches the 48dp composer action target', (tester) async {
    await voice.load();
    await pump(tester);
    expect(
      tester.getSize(find.byType(MirrorChatVoice)),
      const Size.square(kMinInteractiveDimension),
    );
  });

  testWidgets('inserts a final transcript at the caret', (tester) async {
    await voice.load();
    controller.value = const TextEditingValue(
      text: 'abc',
      selection: TextSelection.collapsed(offset: 1),
    );
    await pump(tester);
    await start(tester);
    expect(provider.startCalls, 1);

    provider.emit('XY', isFinal: true);
    await tester.pump();
    await tester.pump();

    expect(controller.text, 'aXYbc');
    expect(controller.selection.baseOffset, 3);
  });

  testWidgets('ignores transcripts from a session it did not start', (
    tester,
  ) async {
    await voice.load();
    // Another consumer (the terminal composer's mic) owns the live session.
    await voice.startListening();
    await pump(tester);

    provider.emit('nope', isFinal: true);
    await tester.pump();
    await tester.pump();
    expect(controller.text, isEmpty);

    // Disposing this button must not kill the other consumer's recording.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(provider.stopCalls, 0);
    expect(voice.state.status, VoiceInputStatus.listening);
    await voice.stopListening();
  });

  testWidgets('dispose stops the session it started', (tester) async {
    await voice.load();
    await pump(tester);
    await start(tester);
    expect(voice.state.status, VoiceInputStatus.listening);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(provider.stopCalls, 1);
    expect(voice.state.status, VoiceInputStatus.idle);
  });

  testWidgets('tapping again stops its own session', (tester) async {
    await voice.load();
    await pump(tester);
    await start(tester);
    await start(tester);

    expect(provider.stopCalls, 1);
    expect(voice.state.status, VoiceInputStatus.idle);
  });

  testWidgets('hiding the control (TickerMode off) stops its recording', (
    tester,
  ) async {
    await voice.load();
    await pump(tester, wrapInTickerMode: true);
    await start(tester);
    expect(voice.state.status, VoiceInputStatus.listening);

    visible.value = false;
    await tester.pump();
    await tester.pump();

    expect(provider.stopCalls, 1);
    expect(voice.state.status, VoiceInputStatus.idle);
  });

  testWidgets('surface failures with localized copy', (tester) async {
    await voice.load();
    await pump(tester);
    await start(tester);

    provider.fail(const VoicePermissionDeniedException());
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Microphone access denied. Enable it in system settings.'),
      findsOneWidget,
    );
  });

  testWidgets('a disabled control ignores taps', (tester) async {
    await voice.load();
    await pump(tester, enabled: false);
    await tester.tap(find.byType(MirrorChatVoice), warnIfMissed: false);
    await tester.pump();
    await tester.pump();

    expect(provider.startCalls, 0);
    expect(voice.state.status, VoiceInputStatus.idle);
  });
}
