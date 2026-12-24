import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

class _Picker extends FilePicker {
  List<String> names = [];

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(allowMultiple, isTrue);
    expect(withReadStream, isTrue);
    if (names.isEmpty) return null;
    return FilePickerResult([
      for (final name in names)
        PlatformFile(
          name: name,
          size: name.length,
          readStream: Stream.value(utf8.encode(name)),
        ),
    ]);
  }
}

void main() {
  testWidgets(
    'append, reject, remove, retry and clear a batch in a narrow pane',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      FilePicker? original;
      try {
        original = FilePicker.platform;
      } on Error {
        // Plugin registration is optional in a widget test.
      }
      final picker = _Picker();
      FilePicker.platform = picker;
      addTearDown(() {
        if (original != null) FilePicker.platform = original;
      });
      final transcript = ValueNotifier(
        const ChatTranscriptSnapshot(
          controls: ChatControls(ready: true, files: true),
        ),
      );
      addTearDown(transcript.dispose);
      final calls = <String>[];
      final ack = Completer<bool>();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: ChatTranscriptPane(
              transcript: transcript,
              canSend: true,
              onAction: (action, value, id) async {
                expect(action, 'attach');
                calls.add(value);
                return calls.length == 1 ? await ack.future : true;
              },
            ),
          ),
        ),
      );
      Future<void> pick(List<String> names) async {
        picker.names = names;
        await tester.tap(find.byIcon(Icons.attach_file));
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField), 'go');
      await pick(['a.txt', 'b.txt']);
      await pick([]);
      await pick(['c.txt', 'GIF89a']);
      expect(find.text('c.txt'), findsNothing);
      expect(find.textContaining('Could not add'), findsOneWidget);
      expect(find.text('a.txt'), findsOneWidget);
      expect(find.text('b.txt'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();
      expect(find.text('b.txt'), findsNothing);
      await pick(['c.txt']);
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump();
      expect(calls, hasLength(1));
      expect(
        ChatAttachment.decode(calls.single)!.$1,
        'go\n\n[a.txt]\na.txt\n\n[c.txt]\nc.txt',
      );
      ack.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('a.txt'), findsOneWidget);
      expect(find.text('c.txt'), findsOneWidget);
      expect(find.text('go'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pumpAndSettle();
      expect(calls, [calls.first, calls.first]);
      expect(find.text('a.txt'), findsNothing);
      expect(find.text('c.txt'), findsNothing);
      expect(find.text('go'), findsNothing);
    },
  );
}
