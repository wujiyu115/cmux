import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_annotation_editor.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_annotation_scope.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_image_viewer.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/chat_image_pipeline.dart';
import 'package:teampilot/services/chat/chat_image_source.dart';

import '../../../../support/chat_image_test_bytes.dart';

const _canvasKey = ValueKey('chat-annotation-canvas');

ChatImagePipeline _pipeline() =>
    ChatImagePipeline(decode: (request) => testImage(width: 64, height: 64));

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('only the viewer inside a scope offers the annotate action', (
    tester,
  ) async {
    final bytes = pngBytes(64, 64);
    final source = ChatImageSource.tryFromBytes(bytes, name: 'shot.png')!;
    final pipeline = _pipeline();

    await tester.pumpWidget(
      _host(
        ChatImageViewer(sources: [source], pipeline: pipeline, initialIndex: 0),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Annotate'), findsNothing);

    await tester.pumpWidget(
      _host(
        ChatAnnotationScope(
          onAdd: (_, _) => true,
          child: ChatImageViewer(
            sources: [source],
            pipeline: pipeline,
            initialIndex: 0,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Annotate'), findsOneWidget);
  });

  testWidgets('draws a numbered box, undoes it and adds the image on confirm', (
    tester,
  ) async {
    final bytes = (await tester.runAsync(
      () => realPngBytes(width: 64, height: 64),
    ))!;
    final source = ChatImageSource.tryFromBytes(bytes, name: 'shot.png')!;
    final snapshot = Uint8List.fromList(source.bytes);
    final pipeline = _pipeline();
    ChatAttachment? added;
    String? addedNotes;

    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showChatAnnotationEditor(
              context,
              source: source,
              pipeline: pipeline,
              onAdd: (image, notes) {
                added = image;
                addedNotes = notes;
                return true;
              },
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatAnnotationEditor), findsOneWidget);

    final canvas = find.byKey(_canvasKey);
    expect(canvas, findsOneWidget);
    final box = tester.getRect(canvas);
    await tester.dragFrom(
      box.topLeft + Offset(box.width * 0.2, box.height * 0.2),
      Offset(box.width * 0.3, box.height * 0.3),
    );
    await tester.pumpAndSettle();
    expect(find.text('Box 1'), findsOneWidget);
    expect(added, isNull, reason: 'nothing is created until confirmed');

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Box 1'), findsNothing);

    await tester.dragFrom(
      box.topLeft + Offset(box.width * 0.1, box.height * 0.1),
      Offset(box.width * 0.5, box.height * 0.5),
    );
    await tester.pumpAndSettle();
    expect(find.text('Box 1'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'here');
    await tester.pump();

    await tester.runAsync(() async {
      await tester.tap(find.text('Add to message'));
      for (var i = 0; i < 200 && added == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();

    expect(added, isNotNull);
    expect(added!.mime, 'image/png');
    expect(added!.name, 'annotated.png');
    expect(addedNotes, '1. here');
    expect(source.bytes, snapshot, reason: 'the original is never modified');
    expect(find.byType(ChatAnnotationEditor), findsNothing);
  });

  testWidgets('stays open when the draft refuses the attachment', (
    tester,
  ) async {
    final bytes = (await tester.runAsync(
      () => realPngBytes(width: 32, height: 32),
    ))!;
    final source = ChatImageSource.tryFromBytes(bytes, name: 'shot.png')!;
    var calls = 0;

    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showChatAnnotationEditor(
              context,
              source: source,
              pipeline: _pipeline(),
              onAdd: (_, _) {
                calls++;
                return false;
              },
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(find.text('Add to message'));
      for (var i = 0; i < 200 && calls == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.byType(ChatAnnotationEditor), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Could not add the image to the draft.'),
      ),
      findsOneWidget,
    );
  });
}
