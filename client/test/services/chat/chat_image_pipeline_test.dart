import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_image_pipeline.dart';
import 'package:teampilot/services/chat/chat_image_source.dart';

import '../../support/chat_image_test_bytes.dart';

class _FakeDecoder {
  _FakeDecoder({
    this.manual = false,
    this.imageWidth = 8,
    this.imageHeight = 8,
  });

  final bool manual;
  final int imageWidth;
  final int imageHeight;
  final List<ChatImageDecodeRequest> requests = [];
  final List<Completer<ui.Image>> pending = [];
  Object? error;

  int get calls => requests.length;

  Future<ui.Image> decode(ChatImageDecodeRequest request) async {
    requests.add(request);
    if (error != null) throw error!;
    if (manual) {
      final completer = Completer<ui.Image>();
      pending.add(completer);
      return completer.future;
    }
    return testImage(width: imageWidth, height: imageHeight);
  }

  Future<void> completeNext() async {
    pending
        .removeAt(0)
        .complete(await testImage(width: imageWidth, height: imageHeight));
  }
}

bool _isTerminal(ChatImageStatus status) =>
    status == ChatImageStatus.ready ||
    status == ChatImageStatus.failed ||
    status == ChatImageStatus.cancelled;

Future<ChatImageStatus> _settle(ChatImageHandle handle) {
  if (_isTerminal(handle.status)) return Future.value(handle.status);
  final completer = Completer<ChatImageStatus>();
  void listener() {
    if (_isTerminal(handle.status)) {
      handle.removeListener(listener);
      if (!completer.isCompleted) completer.complete(handle.status);
    }
  }

  handle.addListener(listener);
  return completer.future;
}

ChatImageSource _source(int width, int height) =>
    ChatImageSource.tryFromBytes(pngBytes(width, height))!;

/// Completes pending manual decodes until every handle reaches a terminal
/// state, so no job outlives the test.
Future<void> _drainAll(
  _FakeDecoder decoder,
  Iterable<ChatImageHandle> handles,
) async {
  var guard = 0;
  while (handles.any((handle) => !_isTerminal(handle.status)) &&
      guard++ < 500) {
    await Future<void>.delayed(Duration.zero);
    if (decoder.pending.isEmpty) continue;
    await decoder.completeNext();
  }
}

void main() {
  ensureChatImageTestBinding();

  test(
    'clamps the side and keeps the aspect ratio in the decode request',
    () async {
      final decoder = _FakeDecoder();
      final pipeline = ChatImagePipeline(decode: decoder.decode);
      final handle = pipeline.request(
        _source(2000, 1000),
        role: ChatImageRole.thumbnail,
        targetSide: 10000,
      );
      expect(handle.side, pipeline.limits.maxThumbnailSide);
      expect(await _settle(handle), ChatImageStatus.ready);
      final request = decoder.requests.single;
      expect(request.targetWidth, pipeline.limits.maxThumbnailSide);
      expect(request.targetHeight, pipeline.limits.maxThumbnailSide ~/ 2);
      expect(handle.image!.width, 8);
      handle.dispose();
    },
  );

  test('clamps tiny requests up to minSide', () async {
    final decoder = _FakeDecoder();
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final handle = pipeline.request(
      _source(200, 200),
      role: ChatImageRole.thumbnail,
      targetSide: 4,
    );
    expect(handle.side, pipeline.limits.minSide);
    await _settle(handle);
    handle.dispose();
  });

  test('clamps the decoded pixels for a huge original', () async {
    final decoder = _FakeDecoder();
    final pipeline = ChatImagePipeline(
      decode: decoder.decode,
      limits: const ChatImageLimits(maxDecodedPixels: 1000),
    );
    final handle = pipeline.request(
      _source(4000, 2000),
      role: ChatImageRole.original,
      targetSide: 2048,
    );
    await _settle(handle);
    final request = decoder.requests.single;
    // sqrt(1000 / 8_000_000) wins over the side ratio.
    expect(request.targetWidth * request.targetHeight, lessThanOrEqualTo(1000));
    expect(request.targetWidth, greaterThanOrEqualTo(35));
    expect(request.targetWidth / request.targetHeight, closeTo(2, 0.1));
    handle.dispose();
  });

  test(
    'a cached frame is ready synchronously and never decodes twice',
    () async {
      final decoder = _FakeDecoder();
      final pipeline = ChatImagePipeline(decode: decoder.decode);
      final source = _source(16, 16);
      final first = pipeline.request(
        source,
        role: ChatImageRole.thumbnail,
        targetSide: 128,
      );
      expect(await _settle(first), ChatImageStatus.ready);
      final second = pipeline.request(
        source,
        role: ChatImageRole.thumbnail,
        targetSide: 128,
      );
      expect(second.status, ChatImageStatus.ready);
      expect(second.image, isNotNull);
      expect(identical(second.image, first.image), isFalse);
      expect(decoder.calls, 1);
      expect(pipeline.stats.thumbnailEntries, 1);
      first.dispose();
      second.dispose();
    },
  );

  test('dedupes concurrent requests for the same key', () async {
    final decoder = _FakeDecoder(manual: true);
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final source = _source(16, 16);
    final a = pipeline.request(
      source,
      role: ChatImageRole.thumbnail,
      targetSide: 128,
    );
    final b = pipeline.request(
      source,
      role: ChatImageRole.thumbnail,
      targetSide: 128,
    );
    expect(decoder.calls, 1);
    await decoder.completeNext();
    expect(await _settle(a), ChatImageStatus.ready);
    expect(await _settle(b), ChatImageStatus.ready);
    expect(a.image, isNotNull);
    expect(b.image, isNotNull);
    a.dispose();
    b.dispose();
  });

  test('caps thumbnail and original concurrency', () async {
    final decoder = _FakeDecoder(manual: true);
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final handles = [
      for (var i = 0; i < 5; i++)
        pipeline.request(
          _source(10 + i, 10),
          role: ChatImageRole.thumbnail,
          targetSide: 64,
        ),
    ];
    await Future<void>.delayed(Duration.zero);
    expect(decoder.calls, pipeline.limits.maxThumbnailConcurrent);
    expect(pipeline.stats.queued, 2);
    expect(pipeline.stats.decoding, 3);

    await decoder.completeNext();
    expect(await _settle(handles[0]), ChatImageStatus.ready);
    await Future<void>.delayed(Duration.zero);
    expect(decoder.calls, 4);

    await _drainAll(decoder, handles.skip(1));
    for (final handle in handles) {
      handle.dispose();
    }
  });

  test('originals decode one at a time', () async {
    final decoder = _FakeDecoder(manual: true);
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final a = pipeline.request(
      _source(10, 10),
      role: ChatImageRole.original,
      targetSide: 1024,
    );
    final b = pipeline.request(
      _source(11, 10),
      role: ChatImageRole.original,
      targetSide: 1024,
    );
    await Future<void>.delayed(Duration.zero);
    expect(decoder.calls, 1);
    await decoder.completeNext();
    expect(await _settle(a), ChatImageStatus.ready);
    await Future<void>.delayed(Duration.zero);
    await decoder.completeNext();
    expect(await _settle(b), ChatImageStatus.ready);
    a.dispose();
    b.dispose();
  });

  test('cancelling a queued request never calls the decoder', () async {
    final decoder = _FakeDecoder(manual: true);
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final handles = [
      for (var i = 0; i < 4; i++)
        pipeline.request(
          _source(10 + i, 10),
          role: ChatImageRole.thumbnail,
          targetSide: 64,
        ),
    ];
    // 3 decode, the 4th is queued.
    handles[3].cancel();
    expect(handles[3].status, ChatImageStatus.cancelled);
    expect(pipeline.stats.queued, 0);
    await _drainAll(decoder, handles.take(3));
    expect(decoder.calls, 3);
    for (final handle in handles) {
      handle.dispose();
    }
  });

  test(
    'cancelling an in-flight request discards and disposes the frame',
    () async {
      final decoder = _FakeDecoder(manual: true);
      final pipeline = ChatImagePipeline(decode: decoder.decode);
      final source = _source(20, 20);
      final handle = pipeline.request(
        source,
        role: ChatImageRole.thumbnail,
        targetSide: 64,
      );
      await Future<void>.delayed(Duration.zero);
      handle.dispose();
      final completer = decoder.pending.removeAt(0);
      final image = await testImage(width: 8, height: 8);
      completer.complete(image);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(image.debugDisposed, isTrue);
      expect(pipeline.stats.thumbnailEntries, 0);
      expect(pipeline.stats.decoding, 0);

      final retry = pipeline.request(
        source,
        role: ChatImageRole.thumbnail,
        targetSide: 64,
      );
      await Future<void>.delayed(Duration.zero);
      expect(decoder.calls, 2);
      retry.dispose();
      if (decoder.pending.isNotEmpty) {
        decoder.pending.removeAt(0).complete(await testImage());
      }
      await Future<void>.delayed(Duration.zero);
    },
  );

  test('a failed decode reports the error and can be retried', () async {
    final decoder = _FakeDecoder()..error = StateError('bad bytes');
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final source = _source(20, 20);
    final first = pipeline.request(
      source,
      role: ChatImageRole.thumbnail,
      targetSide: 64,
    );
    expect(await _settle(first), ChatImageStatus.failed);
    expect(first.error, isA<StateError>());
    expect(first.image, isNull);
    expect(pipeline.stats.thumbnailEntries, 0);
    first.dispose();

    decoder.error = null;
    final second = pipeline.request(
      source,
      role: ChatImageRole.thumbnail,
      targetSide: 64,
    );
    expect(await _settle(second), ChatImageStatus.ready);
    expect(second.image, isNotNull);
    second.dispose();
  });

  test('rejects an implausible header before decoding', () async {
    final decoder = _FakeDecoder();
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final handle = pipeline.request(
      _source(20000, 100),
      role: ChatImageRole.thumbnail,
      targetSide: 128,
    );
    expect(await _settle(handle), ChatImageStatus.failed);
    expect(decoder.calls, 0);
    handle.dispose();
  });

  test('rejects bytes without a readable header', () async {
    final decoder = _FakeDecoder();
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    // A valid PNG signature truncated before the IHDR dimensions.
    final truncated = pngBytes(10, 10).sublist(0, 18);
    final source = ChatImageSource.tryFromBytes(truncated)!;
    final handle = pipeline.request(
      source,
      role: ChatImageRole.thumbnail,
      targetSide: 64,
    );
    expect(await _settle(handle), ChatImageStatus.failed);
    expect(decoder.calls, 0);
    handle.dispose();
  });

  test('queue overflow cancels the oldest queued request', () async {
    final decoder = _FakeDecoder(manual: true);
    final pipeline = ChatImagePipeline(
      decode: decoder.decode,
      limits: const ChatImageLimits(
        maxQueuedRequests: 2,
        maxThumbnailConcurrent: 1,
      ),
    );
    final handles = [
      for (var i = 0; i < 5; i++)
        pipeline.request(
          _source(30 + i, 30),
          role: ChatImageRole.thumbnail,
          targetSide: 64,
        ),
    ];
    // 1 decoding + 2 queued survive; the two oldest queued requests were
    // dropped while the two newest stayed queued.
    expect(handles[1].status, ChatImageStatus.cancelled);
    expect(handles[2].status, ChatImageStatus.cancelled);
    expect(handles[3].status, ChatImageStatus.queued);
    expect(handles[4].status, ChatImageStatus.queued);
    await _drainAll(decoder, [handles[0], handles[3], handles[4]]);
    expect(decoder.calls, 3);
    for (final handle in handles) {
      handle.dispose();
    }
  });

  test(
    'the original cache keeps only the configured number of frames',
    () async {
      final decoder = _FakeDecoder();
      final pipeline = ChatImagePipeline(
        decode: decoder.decode,
        limits: const ChatImageLimits(originalCacheEntries: 1),
      );
      final a = pipeline.request(
        _source(100, 100),
        role: ChatImageRole.original,
        targetSide: 512,
      );
      expect(await _settle(a), ChatImageStatus.ready);
      a.dispose();
      final b = pipeline.request(
        _source(101, 100),
        role: ChatImageRole.original,
        targetSide: 512,
      );
      expect(await _settle(b), ChatImageStatus.ready);
      b.dispose();
      expect(pipeline.stats.originalEntries, 1);

      final again = pipeline.request(
        _source(100, 100),
        role: ChatImageRole.original,
        targetSide: 512,
      );
      expect(await _settle(again), ChatImageStatus.ready);
      expect(decoder.calls, 3);
      again.dispose();
    },
  );

  test(
    'a frame too big for the cache is still delivered to its handles',
    () async {
      final decoder = _FakeDecoder(imageWidth: 16, imageHeight: 16);
      final pipeline = ChatImagePipeline(
        decode: decoder.decode,
        limits: const ChatImageLimits(thumbnailCacheBytes: 4),
      );
      final handle = pipeline.request(
        _source(64, 64),
        role: ChatImageRole.thumbnail,
        targetSide: 128,
      );
      expect(await _settle(handle), ChatImageStatus.ready);
      final image = handle.image!;
      expect(image.width, 16);
      expect(pipeline.stats.thumbnailEntries, 0);
      handle.dispose();
      expect(image.debugDisposed, isTrue);
    },
  );

  test('clearCaches drops cached frames', () async {
    final decoder = _FakeDecoder();
    final pipeline = ChatImagePipeline(decode: decoder.decode);
    final handle = pipeline.request(
      _source(80, 80),
      role: ChatImageRole.thumbnail,
      targetSide: 64,
    );
    expect(await _settle(handle), ChatImageStatus.ready);
    handle.dispose();
    expect(pipeline.stats.thumbnailEntries, 1);
    pipeline.clearCaches();
    expect(pipeline.stats.thumbnailEntries, 0);
    expect(pipeline.stats.thumbnailBytes, 0);
  });
}
