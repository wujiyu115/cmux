import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_image_thumbnail.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_inline_image.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_markdown.dart';
import 'package:teampilot/services/chat/chat_image_pipeline.dart';
import 'package:teampilot/services/chat/chat_image_source.dart';
import 'package:teampilot/theme/app_typography_scale.dart';

import '../../support/chat_image_test_bytes.dart';

Widget _wrap(Widget child) {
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
      child: Scaffold(body: child),
    ),
  );
}

class _RecordingDecoder {
  _RecordingDecoder(this.image, {this.failure});

  final ui.Image image;
  final Object? failure;
  final List<ChatImageDecodeRequest> requests = [];

  int get calls => requests.length;

  Future<ui.Image> call(ChatImageDecodeRequest request) async {
    requests.add(request);
    if (failure != null) throw failure!;
    return image;
  }
}

ChatImageSource _source(int w, int h) =>
    ChatImageSource.tryFromBytes(pngBytes(w, h))!;

void main() {
  testWidgets(
    'Markdown uses the bounded preview only for inline data, never external paths',
    (tester) async {
      final raw = (await tester.runAsync(() => realPngBytes()))!;
      final uri = 'data:image/png;base64,${base64Encode(raw)}';
      await tester.pumpWidget(
        _wrap(
          ChatMarkdown(
            source:
                '![inline]($uri)\n\n![external](https://invalid.local/photo.png)\n\n![disk](file:///sample.png)',
            style: const TextStyle(),
          ),
        ),
      );
      expect(find.byType(ChatInlineImage), findsOneWidget);
      expect(find.textContaining('external'), findsOneWidget);
      expect(find.textContaining('disk'), findsOneWidget);
      for (
        var i = 0;
        i < 50 && find.byType(ChatImageThumbnail).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byType(ChatImageThumbnail), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('requests a bounded thumbnail and paints the decoded frame', (
    tester,
  ) async {
    final image = (await tester.runAsync(
      () => testImage(width: 8, height: 8),
    ))!;
    final decoder = _RecordingDecoder(image);
    final pipeline = ChatImagePipeline(decode: decoder.call);
    addTearDown(pipeline.dispose);
    var tapped = 0;

    await tester.pumpWidget(
      _wrap(
        Center(
          child: ChatImageThumbnail(
            source: _source(2000, 1000),
            width: 100,
            height: 100,
            pipeline: pipeline,
            onTap: () => tapped++,
          ),
        ),
      ),
    );

    // Placeholder first, then the frame once the (injected) decode resolves.
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.byType(RawImage), findsNothing);

    await tester.pump();
    await tester.pump();

    expect(decoder.calls, 1);
    final request = decoder.requests.single;
    expect(request.role, ChatImageRole.thumbnail);
    final ratio = tester.view.devicePixelRatio;
    final expectedSide = math.min(
      (100 * ratio).round(),
      pipeline.limits.maxThumbnailSide,
    );
    expect(request.targetWidth, expectedSide);
    // 2:1 source keeps its aspect ratio.
    expect(request.targetHeight, request.targetWidth ~/ 2);

    expect(find.byIcon(Icons.image_outlined), findsNothing);
    final raw = tester.widget<RawImage>(find.byType(RawImage));
    expect(raw.image, isNotNull);
    expect(raw.image!.width, 8);

    await tester.tap(find.byType(ChatImageThumbnail));
    expect(tapped, 1);

    // Leaving the tree releases the handle; the cached frame stays.
    await tester.pumpWidget(_wrap(const SizedBox.shrink()));
    expect(pipeline.stats.thumbnailEntries, 1);
  });

  testWidgets('an inactive thumbnail requests nothing until it is activated', (
    tester,
  ) async {
    final image = (await tester.runAsync(() => testImage()))!;
    final decoder = _RecordingDecoder(image);
    final pipeline = ChatImagePipeline(decode: decoder.call);
    addTearDown(pipeline.dispose);
    final source = _source(120, 120);

    Widget build({required bool active}) => _wrap(
      Center(
        child: ChatImageThumbnail(
          source: source,
          width: 80,
          height: 80,
          active: active,
          pipeline: pipeline,
        ),
      ),
    );

    await tester.pumpWidget(build(active: false));
    await tester.pump();
    expect(decoder.calls, 0);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);

    await tester.pumpWidget(build(active: true));
    await tester.pump();
    await tester.pump();
    expect(decoder.calls, 1);
    expect(find.byType(RawImage), findsOneWidget);

    // Going inactive again cancels the request and releases the frame.
    await tester.pumpWidget(build(active: false));
    await tester.pump();
    expect(find.byType(RawImage), findsNothing);
  });

  testWidgets('defers the first request while a list is scrolling', (
    tester,
  ) async {
    final image = (await tester.runAsync(() => testImage()))!;
    final decoder = _RecordingDecoder(image);
    final pipeline = ChatImagePipeline(decode: decoder.call);
    addTearDown(pipeline.dispose);
    final source = _source(120, 120);

    await tester.pumpWidget(
      _wrap(
        ListView.builder(
          itemCount: 2,
          itemBuilder: (context, index) => index == 0
              ? const SizedBox(height: 1000)
              : Center(
                  child: ChatImageThumbnail(
                    source: source,
                    width: 80,
                    height: 80,
                    pipeline: pipeline,
                  ),
                ),
        ),
      ),
    );
    await tester.pump();
    expect(decoder.calls, 0);

    // Bring the thumbnail into view without releasing the drag: it is mounted
    // but the list is still scrolling, so no decode is started.
    final gesture = await tester.startGesture(const Offset(400, 300));
    await gesture.moveBy(const Offset(0, -500));
    await tester.pump();
    expect(find.byType(ChatImageThumbnail), findsOneWidget);
    expect(decoder.calls, 0);

    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pump();
    expect(decoder.calls, 1);
    expect(find.byType(RawImage), findsOneWidget);
  });

  testWidgets('shows a broken-image placeholder when decoding fails', (
    tester,
  ) async {
    final image = (await tester.runAsync(() => testImage()))!;
    final decoder = _RecordingDecoder(image, failure: StateError('nope'));
    final pipeline = ChatImagePipeline(decode: decoder.call);
    addTearDown(pipeline.dispose);

    await tester.pumpWidget(
      _wrap(
        Center(
          child: ChatImageThumbnail(
            source: _source(60, 60),
            width: 60,
            height: 60,
            pipeline: pipeline,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    expect(find.byType(RawImage), findsNothing);
  });
}
