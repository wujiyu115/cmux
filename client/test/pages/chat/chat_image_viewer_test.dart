import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_image_gallery.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_image_thumbnail.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_image_viewer.dart';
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

class _QueueDecoder {
  _QueueDecoder(this.images);

  final List<ui.Image> images;
  final List<ChatImageDecodeRequest> requests = [];

  int get calls => requests.length;

  Future<ui.Image> call(ChatImageDecodeRequest request) async {
    requests.add(request);
    if (images.isEmpty) throw StateError('decoder ran out of fixtures');
    return images.removeAt(0);
  }
}

class _ManualDecoder {
  final List<ChatImageDecodeRequest> requests = [];
  final List<Completer<ui.Image>> pending = [];

  int get calls => requests.length;

  Future<ui.Image> call(ChatImageDecodeRequest request) {
    requests.add(request);
    final completer = Completer<ui.Image>();
    pending.add(completer);
    return completer.future;
  }
}

class _FlakyDecoder {
  _FlakyDecoder(this.image);

  final ui.Image image;
  final List<ChatImageDecodeRequest> requests = [];

  int get calls => requests.length;

  Future<ui.Image> call(ChatImageDecodeRequest request) async {
    requests.add(request);
    if (requests.length == 1) throw StateError('corrupt payload');
    return image;
  }
}

ChatImageSource _source(int width, int height) =>
    ChatImageSource.tryFromBytes(pngBytes(width, height))!;

Future<void> _openViewer(
  WidgetTester tester, {
  required List<ChatImageSource> sources,
  required ChatImagePipeline pipeline,
}) async {
  await tester.pumpWidget(
    _wrap(
      Builder(
        builder: (context) => Align(
          alignment: Alignment.topLeft,
          child: TextButton(
            onPressed: () => showChatImagePreview(
              context,
              sources: sources,
              pipeline: pipeline,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('loads the visible original on demand and moves to the next', (
    tester,
  ) async {
    final images = <ui.Image>[];
    for (var i = 0; i < 2; i++) {
      images.add(
        (await tester.runAsync(() => testImage(width: 16, height: 16)))!,
      );
    }
    final decoder = _ManualDecoder();
    final pipeline = ChatImagePipeline(decode: decoder.call);
    addTearDown(pipeline.dispose);
    final a = _source(100, 100);
    final b = _source(101, 100);

    await _openViewer(tester, sources: [a, b], pipeline: pipeline);

    // Nothing is decoded before the viewer asks for the visible page.
    expect(find.text('Loading image…'), findsOneWidget);
    expect(decoder.calls, 1);
    final first = decoder.requests.single;
    expect(first.role, ChatImageRole.original);
    expect(identical(first.source, a), isTrue);
    expect(
      first.targetWidth,
      lessThanOrEqualTo(pipeline.limits.maxOriginalSide),
    );

    decoder.pending.removeAt(0).complete(images[0]);
    await tester.pump();
    await tester.pump();

    expect(find.byType(RawImage), findsOneWidget);
    expect(find.text('Loading image…'), findsNothing);
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    expect(viewer.minScale, 1);
    expect(viewer.maxScale, 5);
    // Swipe-to-page is enabled while the image is at 1x.
    expect(viewer.panEnabled, isFalse);
    expect(viewer.scaleEnabled, isFalse);

    // The second image is only decoded when it becomes the visible one.
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump();
    expect(decoder.calls, 2);
    expect(identical(decoder.requests.last.source, b), isTrue);
    expect(find.text('Loading image…'), findsOneWidget);

    decoder.pending.removeAt(0).complete(images[1]);
    await tester.pump();
    await tester.pump();
    expect(find.byType(RawImage), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatImageViewer), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a failed decode shows the error and retries', (tester) async {
    final image = (await tester.runAsync(
      () => testImage(width: 16, height: 16),
    ))!;
    final decoder = _FlakyDecoder(image);
    final pipeline = ChatImagePipeline(decode: decoder.call);
    addTearDown(pipeline.dispose);

    await _openViewer(tester, sources: [_source(50, 50)], pipeline: pipeline);
    await tester.pump();

    expect(find.text('Could not display this image.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(decoder.calls, 2);
    expect(find.byType(RawImage), findsOneWidget);
  });

  testWidgets('the gallery mounts only the first tiles and opens the viewer', (
    tester,
  ) async {
    final images = await tester.runAsync(() async {
      final list = <ui.Image>[];
      for (var i = 0; i < 8; i++) {
        list.add(await testImage(width: 8, height: 8));
      }
      return list;
    });
    final decoder = _QueueDecoder(images!);
    final pipeline = ChatImagePipeline(decode: decoder.call);
    addTearDown(pipeline.dispose);
    final sources = [for (var i = 0; i < 8; i++) _source(200 + i, 200)];

    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: ChatImageGallery(
            sources: sources,
            thumbnailSize: 96,
            pipeline: pipeline,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(ChatImageThumbnail), findsNWidgets(6));
    expect(find.text('+2'), findsOneWidget);
    expect(decoder.calls, 6);
    expect(
      decoder.requests.where((r) => r.role == ChatImageRole.thumbnail).length,
      6,
    );
    expect(
      decoder.requests.where((r) => r.role == ChatImageRole.original),
      isEmpty,
    );

    await tester.tap(find.byType(ChatImageThumbnail).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ChatImageViewer), findsOneWidget);
    expect(
      decoder.requests.any(
        (request) =>
            request.role == ChatImageRole.original &&
            identical(request.source, sources.first),
      ),
      isTrue,
    );
  });
}
