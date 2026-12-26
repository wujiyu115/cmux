import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'chat_image_cache.dart';
import 'chat_image_probe.dart';
import 'chat_image_source.dart';

/// Where an image is being shown: an inline preview or the on-demand original.
enum ChatImageRole { thumbnail, original }

/// Lifecycle of one preview request.
enum ChatImageStatus {
  /// Waiting for a decode slot (concurrency / byte budget).
  queued,

  /// The engine is decoding.
  decoding,

  /// [ChatImageHandle.image] holds a decoded frame.
  ready,

  /// Decoding failed; the bytes are never retried automatically.
  failed,

  /// Cancelled because the widget left the viewport or the queue overflowed.
  cancelled,
}

/// Hard limits for the preview pipeline. Every field is a ceiling, never a
/// hint: requested sizes are clamped to them and decodes are gated by them.
@immutable
class ChatImageLimits {
  const ChatImageLimits({
    this.minSide = 40,
    this.maxThumbnailSide = 384,
    this.maxThumbnailConcurrent = 3,
    this.maxOriginalSide = 2048,
    this.maxOriginalConcurrent = 1,
    this.maxSourceSide = 16384,
    this.maxSourcePixels = 64 * 1024 * 1024,
    this.maxDecodedPixels = 8 * 1024 * 1024,
    this.maxInFlightSourceBytes = 16 * 1024 * 1024,
    this.maxQueuedRequests = 24,
    this.thumbnailCacheBytes = 24 * 1024 * 1024,
    this.thumbnailCacheEntries = 128,
    this.originalCacheBytes = 48 * 1024 * 1024,
    this.originalCacheEntries = 2,
  });

  /// Smallest side a request is clamped up to.
  final int minSide;

  /// Longest decoded side for an inline preview.
  final int maxThumbnailSide;

  /// Thumbnails that may decode at the same time.
  final int maxThumbnailConcurrent;

  /// Longest decoded side for the zoomable original. A larger source is
  /// decoded down to this — the full frame is never held at native size.
  final int maxOriginalSide;

  /// Originals that may decode at the same time.
  final int maxOriginalConcurrent;

  /// Header dimensions above these are rejected before any decode starts.
  final int maxSourceSide;
  final int maxSourcePixels;

  /// Decode target is additionally clamped to this many pixels.
  final int maxDecodedPixels;

  /// Total encoded bytes that may be inside the decoder at once.
  final int maxInFlightSourceBytes;

  /// Requests waiting for a slot. Overflow cancels the oldest queued request.
  final int maxQueuedRequests;

  /// Decoded-byte (width * height * 4) budget per role.
  final int thumbnailCacheBytes;
  final int thumbnailCacheEntries;
  final int originalCacheBytes;
  final int originalCacheEntries;

  int maxSideFor(ChatImageRole role) =>
      role == ChatImageRole.thumbnail ? maxThumbnailSide : maxOriginalSide;

  int maxConcurrentFor(ChatImageRole role) => role == ChatImageRole.thumbnail
      ? maxThumbnailConcurrent
      : maxOriginalConcurrent;

  /// Clamps a requested decode side (physical pixels) into the role's range.
  int clampSide(ChatImageRole role, int side) {
    final max = maxSideFor(role);
    if (side < minSide) return minSide;
    if (side > max) return max;
    return side;
  }
}

/// One decode job, with the already-clamped target size.
@immutable
class ChatImageDecodeRequest {
  const ChatImageDecodeRequest({
    required this.source,
    required this.role,
    required this.targetWidth,
    required this.targetHeight,
  });

  final ChatImageSource source;
  final ChatImageRole role;

  /// Aspect-preserving decode target, already clamped by the limits.
  final int targetWidth;
  final int targetHeight;

  @override
  String toString() =>
      'ChatImageDecodeRequest(${role.name}, $targetWidth x $targetHeight)';
}

/// Decodes an image. Injected so tests (and the widget layer) never need the
/// real engine; the default reads only [ChatImageDecodeRequest.source] bytes.
typedef ChatImageDecode =
    Future<ui.Image> Function(ChatImageDecodeRequest request);

@immutable
class ChatImageStats {
  const ChatImageStats({
    required this.thumbnailBytes,
    required this.thumbnailEntries,
    required this.originalBytes,
    required this.originalEntries,
    required this.queued,
    required this.decoding,
    required this.inFlightSourceBytes,
  });

  final int thumbnailBytes;
  final int thumbnailEntries;
  final int originalBytes;
  final int originalEntries;
  final int queued;
  final int decoding;
  final int inFlightSourceBytes;
}

/// A single preview request.
///
/// The handle owns one reference to the decoded frame; [dispose] (or [cancel])
/// releases it. Listen to it to redraw when [status]/[image] change.
class ChatImageHandle extends ChangeNotifier {
  ChatImageHandle._(
    this._pipeline,
    this.key,
    this.role,
    this.source,
    this.side,
  );

  final ChatImagePipeline _pipeline;
  final String key;
  final ChatImageRole role;
  final ChatImageSource source;

  /// The clamped decode side (physical pixels) this handle asked for.
  final int side;

  ChatImageStatus _status = ChatImageStatus.queued;
  ui.Image? _image;
  Object? _error;
  _ChatImageJob? _job;
  bool _closed = false;

  ChatImageStatus get status => _status;

  /// The decoded frame while [status] is [ChatImageStatus.ready]. Owned by the
  /// handle: usable until [dispose]/[cancel]. Never dispose it yourself.
  ui.Image? get image => _image;

  Object? get error => _error;

  bool get isReady => _status == ChatImageStatus.ready && _image != null;

  /// Offscreen: drop the queue slot, discard an in-flight decode and release
  /// the frame. Cached entries stay (they are LRU-bounded), so scrolling back
  /// hits the cache instead of decoding again.
  void cancel() {
    if (_closed) return;
    final was = _status;
    _pipeline._release(this);
    _job = null;
    _image = null;
    _error = null;
    _status = ChatImageStatus.cancelled;
    if (was != ChatImageStatus.cancelled) _notify();
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    _pipeline._release(this);
    _job = null;
    _image = null;
    _status = ChatImageStatus.cancelled;
    super.dispose();
  }

  bool get _isClosed => _closed;

  void _attach(ui.Image image, ChatImageStatus status) {
    final previous = _image;
    if (previous != null && !previous.debugDisposed) previous.dispose();
    _image = image;
    _status = status;
    _error = null;
    _job = null;
    _notify();
  }

  void _setStatus(ChatImageStatus status, {Object? error}) {
    _status = status;
    _error = error;
    _notify();
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  @override
  String toString() => 'ChatImageHandle(${role.name}, ${_status.name})';
}

/// Bounded-decode image pipeline for chat previews.
///
/// Everything it touches comes from a [ChatImageSource], so there is no network
/// path and no filesystem path anywhere in the decode chain.
class ChatImagePipeline {
  ChatImagePipeline({
    ChatImageDecode? decode,
    this.limits = const ChatImageLimits(),
  }) : _decode = decode ?? _decodeWithEngine {
    for (final role in ChatImageRole.values) {
      _caches[role] = ChatImageLruCache<ui.Image>(
        maxBytes: role == ChatImageRole.thumbnail
            ? limits.thumbnailCacheBytes
            : limits.originalCacheBytes,
        maxEntries: role == ChatImageRole.thumbnail
            ? limits.thumbnailCacheEntries
            : limits.originalCacheEntries,
        onEvict: _disposeImage,
      );
      _queues[role] = ListQueue<_ChatImageJob>();
      _running[role] = 0;
    }
  }

  static ChatImagePipeline? _shared;

  /// Process-wide pipeline used by the widgets by default.
  static ChatImagePipeline get shared => _shared ??= ChatImagePipeline();

  /// Drops the shared instance (and its cached frames). For tests and shutdown.
  static void resetShared() {
    _shared?.dispose();
    _shared = null;
  }

  final ChatImageLimits limits;
  final ChatImageDecode _decode;

  final Map<ChatImageRole, ChatImageLruCache<ui.Image>> _caches = {};
  final Map<ChatImageRole, ListQueue<_ChatImageJob>> _queues = {};
  final Map<ChatImageRole, int> _running = {};
  final Map<String, _ChatImageJob> _jobs = {};
  int _inFlightSourceBytes = 0;

  ChatImageStats get stats => ChatImageStats(
    thumbnailBytes: _caches[ChatImageRole.thumbnail]!.byteLength,
    thumbnailEntries: _caches[ChatImageRole.thumbnail]!.length,
    originalBytes: _caches[ChatImageRole.original]!.byteLength,
    originalEntries: _caches[ChatImageRole.original]!.length,
    queued:
        _queues[ChatImageRole.thumbnail]!.length +
        _queues[ChatImageRole.original]!.length,
    decoding:
        _running[ChatImageRole.thumbnail]! + _running[ChatImageRole.original]!,
    inFlightSourceBytes: _inFlightSourceBytes,
  );

  /// Requests [source] at [role]/[targetSide] (physical pixels, clamped).
  ///
  /// A cached frame is ready synchronously. Otherwise the request is deduped
  /// against an identical in-flight one and queued behind the role's
  /// concurrency and byte budgets.
  ChatImageHandle request(
    ChatImageSource source, {
    required ChatImageRole role,
    required int targetSide,
  }) {
    final side = limits.clampSide(role, targetSide);
    final key = _keyFor(role, source, side);
    final handle = ChatImageHandle._(this, key, role, source, side);

    final cached = _caches[role]![key];
    if (cached != null) {
      handle._attach(cached.clone(), ChatImageStatus.ready);
      return handle;
    }

    final existing = _jobs[key];
    if (existing != null) {
      existing.handles.add(handle);
      handle._job = existing;
      handle._status = existing.status;
      return handle;
    }

    final job = _ChatImageJob(key, source, role, side)..handles.add(handle);
    handle._job = job;
    _jobs[key] = job;
    _queues[role]!.addLast(job);
    _enforceQueueLimit(role);
    _pump(role);
    return handle;
  }

  /// Drops every cached frame (frees the decoded images).
  void clearCaches() {
    for (final cache in _caches.values) {
      cache.clear();
    }
  }

  /// Releases cached frames. Outstanding handles keep their own reference and
  /// finish normally.
  void dispose() {
    clearCaches();
  }

  // -- internals -------------------------------------------------------------

  static String _keyFor(ChatImageRole role, ChatImageSource source, int side) =>
      '${role.name}:$side:${source.key}';

  void _release(ChatImageHandle handle) {
    final image = handle._image;
    handle._image = null;
    if (image != null) _disposeImage(image);
    final job = handle._job;
    handle._job = null;
    if (job == null) return;
    job.handles.remove(handle);
    if (job.handles.isNotEmpty || job.abandoned) return;
    job.abandoned = true;
    _queues[job.role]!.remove(job);
    if (identical(_jobs[job.key], job)) _jobs.remove(job.key);
  }

  void _enforceQueueLimit(ChatImageRole role) {
    final queue = _queues[role]!;
    while (queue.length > limits.maxQueuedRequests) {
      _abandon(queue.first);
    }
  }

  void _abandon(_ChatImageJob job) {
    _queues[job.role]!.remove(job);
    if (identical(_jobs[job.key], job)) _jobs.remove(job.key);
    job.abandoned = true;
    final handles = job.handles.toList(growable: false);
    job.handles.clear();
    for (final handle in handles) {
      if (handle._isClosed) continue;
      handle._job = null;
      handle._setStatus(ChatImageStatus.cancelled);
    }
  }

  void _pump(ChatImageRole role) {
    final queue = _queues[role]!;
    final maxConcurrent = limits.maxConcurrentFor(role);
    while (queue.isNotEmpty && _running[role]! < maxConcurrent) {
      final job = queue.first;
      final bytes = job.source.byteLength;
      if (_inFlightSourceBytes > 0 &&
          _inFlightSourceBytes + bytes > limits.maxInFlightSourceBytes) {
        break;
      }
      queue.removeFirst();
      _start(job);
    }
  }

  void _start(_ChatImageJob job) {
    _running[job.role] = _running[job.role]! + 1;
    _inFlightSourceBytes += job.source.byteLength;
    job.status = ChatImageStatus.decoding;
    for (final handle in job.handles.toList(growable: false)) {
      if (handle._isClosed) continue;
      handle._setStatus(ChatImageStatus.decoding);
    }
    unawaited(_run(job));
  }

  Future<void> _run(_ChatImageJob job) async {
    ui.Image? image;
    Object? error;
    try {
      final request = _prepare(job);
      image = await _decode(request);
    } catch (e) {
      error = e;
    }
    _finish(job, image, error);
  }

  ChatImageDecodeRequest _prepare(_ChatImageJob job) {
    final size = chatImageProbe(job.source.bytes);
    if (size == null) {
      throw const FormatException('Unsupported or truncated image header');
    }
    final limits = this.limits;
    if (size.width > limits.maxSourceSide ||
        size.height > limits.maxSourceSide ||
        size.pixels > limits.maxSourcePixels) {
      throw const FormatException('Image dimensions exceed the preview limit');
    }
    final pixelCap = math.sqrt(limits.maxDecodedPixels / size.pixels);
    final scale = math.min(
      1.0,
      math.min(job.side / size.longestSide, pixelCap),
    );
    final targetWidth = math.max(1, (size.width * scale).round());
    final targetHeight = math.max(1, (size.height * scale).round());
    return ChatImageDecodeRequest(
      source: job.source,
      role: job.role,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
  }

  void _finish(_ChatImageJob job, ui.Image? image, Object? error) {
    _running[job.role] = _running[job.role]! - 1;
    _inFlightSourceBytes -= job.source.byteLength;
    if (identical(_jobs[job.key], job)) _jobs.remove(job.key);

    final handles = job.handles
        .where((handle) => !handle._isClosed)
        .toList(growable: false);
    job.handles.clear();

    if (job.abandoned || handles.isEmpty) {
      if (image != null) _disposeImage(image);
    } else if (image == null) {
      for (final handle in handles) {
        handle._setStatus(
          ChatImageStatus.failed,
          error: error ?? StateError('Image decode failed'),
        );
      }
    } else {
      final cache = _caches[job.role]!;
      final cost = image.width * image.height * 4;
      final stored = cache.put(job.key, image, cost: cost);
      final cached = stored ? cache.peek(job.key) : null;
      if (cached != null) {
        for (final handle in handles) {
          handle._attach(cached.clone(), ChatImageStatus.ready);
        }
      } else {
        // Too large for the cache budget: every handle takes its own reference
        // and the pipeline drops its original one.
        for (final handle in handles) {
          handle._attach(image.clone(), ChatImageStatus.ready);
        }
        _disposeImage(image);
      }
    }
    _pump(job.role);
  }

  static Future<ui.Image> _decodeWithEngine(
    ChatImageDecodeRequest request,
  ) async {
    final codec = await ui.instantiateImageCodec(
      request.source.bytes,
      targetWidth: request.targetWidth,
      targetHeight: request.targetHeight,
    );
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }

  /// A frame the pipeline owns is disposed exactly once; a frame that was
  /// already disposed (e.g. engine teardown) is ignored.
  static void _disposeImage(ui.Image image) {
    if (image.debugDisposed) return;
    image.dispose();
  }
}

class _ChatImageJob {
  _ChatImageJob(this.key, this.source, this.role, this.side);

  final String key;
  final ChatImageSource source;
  final ChatImageRole role;
  final int side;
  final Set<ChatImageHandle> handles = {};
  ChatImageStatus status = ChatImageStatus.queued;
  bool abandoned = false;
}
