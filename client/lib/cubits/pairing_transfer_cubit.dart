import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../services/pairing/mobile_download_store.dart';
import '../services/pairing/pairing_upload_sender.dart';
import '../services/pairing/upload_limits.dart';
import '../services/pairing/upload_source.dart';

enum TransferPhase {
  idle,
  picking,
  running,
  pausing,
  paused,
  offline,
  saving,
  failed,
  complete,
}

class PairingTransferState {
  const PairingTransferState({
    this.phase = TransferPhase.idle,
    this.name = '',
    this.sent = 0,
    this.total = 0,
    this.upload = false,
    this.speed = 0,
    this.path,
    this.error,
  });
  final TransferPhase phase;
  final String name;
  final int sent, total, speed;
  final bool upload;
  final String? path, error;
  bool get active =>
      phase != TransferPhase.idle && phase != TransferPhase.complete;
}

typedef TransferUpload =
    Future<String> Function(
      String name,
      FileUploadSource source,
      void Function(int, int) progress,
    );
typedef TransferRead =
    Future<Map<String, Object?>> Function(
      String id,
      List<String> parts,
      int offset,
      String? version,
    );

/// One file per paired phone, owned by the client rather than a route. A
/// suspended transfer may only reopen against the original live catalog ID.
class PairingTransferCubit extends Cubit<PairingTransferState> {
  PairingTransferCubit({
    required this.send,
    required this.read,
    required this.pauseUpload,
    required this.cancelUpload,
    required this.discard,
    required this.online,
    this.store = const MobileDownloadStore(),
  }) : super(const PairingTransferState());
  final TransferUpload send;
  final TransferRead read;
  final void Function() pauseUpload, cancelUpload;
  final void Function(String key) discard;
  final bool Function(String id) online;
  final MobileDownloadStore store;
  String? _catalog, _version;
  String _name = '';
  FileUploadSource? _source;
  List<String> _parts = const [];
  File? _part;
  int _sent = 0, _total = 0, _speed = 0, _base = 0;
  final _clock = Stopwatch();
  bool _paused = false,
      _interrupted = false,
      _cancelled = false,
      _running = false;
  int _retries = 0;
  Timer? _retryTimer;
  bool get _halt => _cancelled || _paused || _interrupted || isClosed;
  bool get _online => _catalog != null && online(_catalog!);

  void _show(TransferPhase phase, {String? path, String? error}) {
    if (!isClosed) {
      emit(
        PairingTransferState(
          phase: phase,
          name: _name,
          sent: _sent,
          total: _total,
          upload: _source != null,
          speed: _speed,
          path: path,
          error: error,
        ),
      );
    }
  }

  void _progress(int sent, int total) {
    if (_halt) return;
    final elapsed = _clock.elapsedMilliseconds;
    final first = _total == 0 || sent < _sent;
    _total = total;
    _sent = sent;
    if (first || elapsed >= 180 || sent == total) {
      if (!first && elapsed > 0) {
        _speed = ((sent - _base) * 1000 / elapsed).round().clamp(
          0,
          pairingFileLimit,
        );
      }
      _base = sent;
      _clock.reset();
      _show(TransferPhase.running);
    }
  }

  bool _begin(String id) {
    if (isClosed || state.active || _running || !online(id)) return false;
    _catalog = id;
    _paused = _interrupted = _cancelled = false;
    _name = '';
    _sent = _total = _speed = _base = 0;
    _version = null;
    _parts = const [];
    _retries = 0;
    return true;
  }

  Future<void> pick(String id) async {
    if (!_begin(id)) return;
    _show(TransferPhase.picking);
    try {
      final picked = await FilePicker.platform.pickFiles(
        withData: false,
        allowMultiple: false,
      );
      if (_cancelled || isClosed) return;
      if (picked == null) {
        await cancel();
        return;
      }
      final file = picked.files.single;
      _name = file.name;
      if (file.path == null) throw const FormatException();
      await _prepareUpload(file.path!);
    } on Object {
      if (!_cancelled) _show(TransferPhase.failed, error: 'pick');
    }
  }

  Future<void> upload(String id, String filename, String path) async {
    if (!_begin(id)) return;
    _name = filename;
    await _prepareUpload(path);
  }

  Future<void> _prepareUpload(String path) async {
    _running = true;
    FileUploadSource? source;
    try {
      source = await FileUploadSource.open(path, fileTransfer: true);
      if (_cancelled || isClosed) {
        await source.close();
        return;
      }
      _source = source;
      _total = source.length;
      if (_total > pairingFileLimit) {
        _show(TransferPhase.failed, error: 'too_large');
        return;
      }
    } on Object {
      if (!_cancelled) _show(TransferPhase.failed, error: 'pick');
      return;
    } finally {
      _running = false;
      if (_cancelled) await _clean();
    }
    if (!_cancelled) await _run();
  }

  Future<void> download(String id, List<String> parts) async {
    if (parts.isEmpty || !_begin(id)) return;
    _name = parts.last;
    _parts = List.unmodifiable(parts);
    await _run();
  }

  /// True once every received byte of the download sits on the staged part,
  /// so only the local publish (the iOS Files picker) is still outstanding.
  bool get _publishPending =>
      _source == null && _version != null && _sent == _total;

  Future<bool> _stagedComplete() async {
    final part = _part;
    if (!_publishPending || part == null) return false;
    try {
      return await part.exists() && await part.length() == _total;
    } on FileSystemException {
      return false;
    }
  }

  String _errorCode(Object error) =>
      error is PairingUploadException ? error.code : 'failed';

  void _complete(String path) {
    _paused = _interrupted = false;
    _retries = 0;
    _sent = _total;
    _show(TransferPhase.complete, path: path);
    _catalog = null;
    _source = null;
    _part = null;
  }

  /// Drops the staged bytes and restarts the download from offset zero.
  Future<void> _resetStaging() async {
    final part = _part;
    _part = null;
    _sent = 0;
    _total = 0;
    _version = null;
    _speed = 0;
    if (part != null) {
      try {
        await part.delete();
      } on FileSystemException {
        // Already gone; createPart allocates a fresh staging file anyway.
      }
    }
  }

  Future<void> _run() async {
    if (_running || _cancelled || _paused || isClosed) return;
    _running = true;
    _interrupted = false;
    _speed = 0;
    _base = _sent;
    _clock
      ..reset()
      ..start();
    final source = _source;
    try {
      if (await _stagedComplete()) {
        // The finished download is still staged: retry the local publish only.
        // No re-download, no waiting for the connection, and no automatic
        // picker presentation — only an explicit resume() reaches this.
        if (_cancelled || _paused || isClosed) return;
        _show(TransferPhase.saving);
        final path = await store.publish(_part!, _name);
        if (_cancelled || path.isEmpty) return;
        _complete(path);
        return;
      }
      if (source == null && state.phase == TransferPhase.failed) {
        // A failed partial download cannot be appended to safely.
        await _resetStaging();
      }
      if (_cancelled || _paused || isClosed) return;
      if (!_online) {
        _interrupted = true;
        return;
      }
      _show(TransferPhase.running);
      final path = source == null
          ? await _receive()
          : await send(_name, source, _progress);
      if (_cancelled || path == null) return;
      _complete(path);
    } on Object catch (error) {
      if (error is PlatformException && error.code == 'cancelled') {
        // A dismissed iOS Files picker keeps the staged bytes: pause and wait
        // for an explicit resume instead of discarding the download.
        if (_source == null) {
          _paused = true;
        } else {
          _cancelled = true;
        }
        return;
      }
      if (!_halt) {
        if (_publishPending) {
          // Publishing needs the user, so it is never retried on its own;
          // resume() retries the local publish only.
          _show(TransferPhase.failed, error: _errorCode(error));
        } else if (!_online) {
          _interrupted = true;
        } else if (_retries < 3 &&
            (_source != null
                ? error is! PairingUploadException
                : error is! FormatException)) {
          // A socket can fail just before the client state flips to reconnecting.
          // Retry a bounded number of times; a changed file still surfaces.
          _retries++;
          _interrupted = true;
        } else {
          _show(TransferPhase.failed, error: _errorCode(error));
        }
      }
    } finally {
      _clock.stop();
      await source?.close();
      _running = false;
      if (_cancelled) {
        await _clean();
      } else if (_paused) {
        _show(TransferPhase.paused);
      } else if (_interrupted) {
        _show(TransferPhase.offline);
        if (_online && _retryTimer == null) {
          _retryTimer = Timer(const Duration(milliseconds: 400), () {
            _retryTimer = null;
            if (!isClosed &&
                _online &&
                !_paused &&
                !_cancelled &&
                _interrupted &&
                !_running) {
              unawaited(_run());
            }
          });
        }
      }
    }
  }

  Future<String?> _receive() async {
    MobileDownloadStore.validateFilename(_name);
    final part = _part ??= await store.createPart(_name);
    final output = await part.open(mode: FileMode.append);
    try {
      if (await output.length() != _sent) {
        throw StateError('Local file changed');
      }
      while (!_halt) {
        final result = await read(_catalog!, _parts, _sent, _version);
        if (_halt) return null;
        final size = result['size'] as int;
        final version = result['version'] as String;
        if (size < 0 ||
            size > pairingFileLimit ||
            _sent > size ||
            (_version != null && (_version != version || size != _total))) {
          throw const FormatException();
        }
        final encoded = result['data'] as String;
        if (encoded.length > 350_000) throw const FormatException();
        final bytes = base64Decode(encoded);
        if (bytes.length > 256 << 10 ||
            _sent + bytes.length > size ||
            (bytes.isEmpty && _sent != size)) {
          throw const FormatException();
        }
        _version = version;
        await output.writeFrom(bytes);
        final end = _sent + bytes.length;
        if (_halt) {
          _sent = end;
          _total = size;
          return null;
        }
        _progress(end, size);
        if (end == size) break;
      }
      await output.flush();
    } finally {
      await output.close();
    }
    if (_halt) return null;
    _show(TransferPhase.saving);
    return store.publish(part, _name);
  }

  void connectionChanged() {
    if (_catalog == null || _cancelled || _paused || isClosed) return;
    if (!_online && state.phase == TransferPhase.running) {
      _interrupted = true;
      _show(TransferPhase.offline);
      if (_source != null) pauseUpload();
    } else if (_online &&
        state.phase == TransferPhase.offline &&
        !_running &&
        _retryTimer == null) {
      unawaited(_run());
    }
  }

  void pause() {
    if (state.phase != TransferPhase.running) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _paused = true;
    _show(TransferPhase.pausing);
    if (_source != null) pauseUpload();
  }

  Future<void> resume() async {
    if (_running ||
        ![
          TransferPhase.paused,
          TransferPhase.failed,
          TransferPhase.offline,
        ].contains(state.phase) ||
        _catalog == null ||
        (_source == null && _parts.isEmpty) ||
        _total > pairingFileLimit) {
      return;
    }
    _retryTimer?.cancel();
    _retryTimer = null;
    _paused = false;
    _retries = 0;
    await _run();
  }

  Future<void> cancel() async {
    if (state.phase == TransferPhase.saving) return;
    _cancelled = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_source != null) {
      cancelUpload();
      discard(_source!.resumeKey);
    }
    if (!_running) {
      await _clean();
    } else {
      _show(TransferPhase.pausing);
    }
  }

  Future<void> _clean() async {
    final part = _part;
    final source = _source;
    _part = null;
    _source = null;
    _catalog = null;
    await source?.close();
    if (part != null) {
      try {
        await part.delete();
      } on FileSystemException {
        // Publishing may already have moved the part to its destination.
      }
    }
    if (!isClosed) emit(const PairingTransferState());
  }

  @override
  Future<void> close() async {
    await cancel();
    return super.close();
  }
}
