import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Channel served by `kotlin/com/hhoa/teampilot/MobileDownloadChannel.kt` on
/// Android and by `ios/Runner/MobileDownloadChannel.swift` on iOS.
const String mobileDownloadChannelName = 'teampilot/mobile_downloads';

/// Directory under the app cache where in-progress downloads are staged. Both
/// native halves canonicalise this path and refuse to publish anything outside
/// of it, so the channel cannot be used to read arbitrary app files; the name
/// must match `STAGING_DIR` in `MobileDownloadChannel.kt` and
/// `stagingDirectoryName` in `MobileDownloadChannel.swift`. Android requires a
/// direct child of the directory, iOS accepts anything below it (the Dart side
/// stages the export-named file in an `export-*` subdirectory).
const String mobileDownloadStagingDirName = 'teampilot_download_staging';

/// Bounded-memory export of a paired (host → phone) file download into a
/// folder the user can actually see.
///
/// Two phases keep a half-received file out of the user's Files app:
///
/// 1. [createPart] hands the downloader a unique, app-private staging file
///    under the app temp directory. Bytes are written there by the caller.
/// 2. [publish] validates the requested name, exports the staged bytes to the
///    user-visible destination and deletes the staging file only after the
///    destination was committed.
///
/// Per platform:
///
/// * Android publishes into the shared Downloads collection through MediaStore
///   (`IS_PENDING` on API 29+, app external downloads directory below that).
/// * iOS stages the part under its final file name inside the staging
///   directory and asks the native side to present
///   `UIDocumentPickerViewController(forExporting:asCopy:)`, so the user picks
///   the Files location and may cancel. A cancel keeps the received bytes.
/// * Everywhere else (macOS, desktop, host tests) the file lands in the app's
///   Documents directory.
///
/// All collaborators are injectable so the class stays unit-testable off-device.
class MobileDownloadStore {
  const MobileDownloadStore({
    MethodChannel channel = const MethodChannel(mobileDownloadChannelName),
    Future<Directory> Function()? temporaryDirectory,
    Future<Directory> Function()? documentsDirectory,
    bool? android,
    bool? ios,
  }) : _channel = channel,
       _temporaryDirectory = temporaryDirectory,
       _documentsDirectory = documentsDirectory,
       _android = android,
       _ios = ios;

  final MethodChannel _channel;
  final Future<Directory> Function()? _temporaryDirectory;
  final Future<Directory> Function()? _documentsDirectory;
  final bool? _android;
  final bool? _ios;

  bool get _isAndroid =>
      _android ?? (_ios == true ? false : Platform.isAndroid);

  bool get _isIos => _ios ?? (_android == true ? false : Platform.isIOS);

  static const int _maxFilenameLength = 120;
  static const int _maxUniqueAttempts = 200;

  /// Prefix of the per-export directory [publish] creates inside the staging
  /// directory on iOS. The staged file inside it already carries the desired
  /// name, because the document picker exports the source file under its own
  /// name.
  static const String _exportDirPrefix = 'export-';

  /// Creates a unique empty staging file for [filename] in the app temp
  /// directory and returns it. Safe to call concurrently: each call claims its
  /// own name with an exclusive create.
  Future<File> createPart(String filename) async {
    final staging = await _stagingDirectory();
    await staging.create(recursive: true);
    final stem = _partStem(filename);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (var attempt = 0; attempt < _maxUniqueAttempts; attempt++) {
      final path = _join(staging.path, '$stamp-$attempt-$stem.part');
      final part = File(path);
      try {
        await part.create(exclusive: true);
        return part;
      } on FileSystemException {
        // Name collision (or a leftover with the same microsecond stamp); retry.
      }
    }
    throw FileSystemException(
      'could not allocate a unique staged part',
      staging.path,
    );
  }

  /// Publishes [part] (which must come from [createPart]) as [filename] in the
  /// user-visible destination and returns that destination — `Downloads/name`
  /// on Android (MediaStore may dedupe the name), the path the user picked in
  /// the Files picker on iOS, or the file path in the app's Documents directory
  /// everywhere else.
  ///
  /// [part] is deleted only after the destination is committed; on failure and
  /// on an iOS picker cancel it is left intact (or restored) so the caller can
  /// retry or discard it. Nothing is ever overwritten: a taken name gets a
  /// `-1`, `-2`, … suffix or a MediaStore deduplicated name.
  Future<String> publish(File part, String filename) async {
    final name = validateFilename(filename);
    final staging = await _stagingDirectory();
    final partPath = part.path;
    if (!_samePath(part.parent.absolute.path, staging.absolute.path)) {
      throw ArgumentError.value(
        partPath,
        'part',
        'must be a staged part created by createPart',
      );
    }
    if (!await part.exists()) {
      throw ArgumentError.value(partPath, 'part', 'does not exist');
    }

    if (_isAndroid) {
      // The native side re-validates both arguments, re-checks that the path is
      // a direct child of its own canonical staging directory, and renames
      // nothing: the copy streams on a worker thread into MediaStore.
      final destination = await _publishToAndroidChannel(partPath, name);
      await _deleteQuietly(part);
      return destination;
    }
    if (_isIos) {
      return _publishToDocumentPicker(part, name);
    }
    return _publishToDocumentsAndDropPart(part, name);
  }

  /// Minimal safe-filename gate. Rejects empty, over-long, hidden, relative and
  /// separator/control-character names with an [ArgumentError]; the same rules
  /// are enforced natively in Android's `validateDownloadFilename` and iOS's
  /// `validateFilename`.
  static String validateFilename(String filename) {
    // A valid UTF-16 length can still exceed a 255-byte filesystem component.
    if (filename.isEmpty ||
        filename.length > _maxFilenameLength ||
        utf8.encode(filename).length > 255) {
      throw ArgumentError.value(filename, 'filename', 'length is out of range');
    }
    if (filename == '.' || filename == '..' || filename.startsWith('.')) {
      throw ArgumentError.value(
        filename,
        'filename',
        'must not be hidden or relative',
      );
    }
    if (filename.endsWith('.') || filename.endsWith(' ')) {
      throw ArgumentError.value(
        filename,
        'filename',
        'must not end with a dot or a space',
      );
    }
    var meaningful = false;
    for (final unit in filename.codeUnits) {
      if (unit == 0x2f || unit == 0x5c) {
        throw ArgumentError.value(
          filename,
          'filename',
          'must not contain path separators',
        );
      }
      if (unit == 0x00 || unit < 0x20 || unit == 0x7f) {
        throw ArgumentError.value(
          filename,
          'filename',
          'must not contain control characters',
        );
      }
      if (unit != 0x20) meaningful = true;
    }
    if (!meaningful) {
      throw ArgumentError.value(filename, 'filename', 'must not be blank');
    }
    return filename;
  }

  Future<Directory> _stagingDirectory() async {
    final root = await (_temporaryDirectory ?? getTemporaryDirectory)();
    return Directory(_join(root.path, mobileDownloadStagingDirName));
  }

  Future<String> _publishToAndroidChannel(String partPath, String name) async {
    final result = await _channel.invokeMethod<String>('publish', {
      'path': partPath,
      'filename': name,
    });
    if (result == null || result.isEmpty) {
      throw FileSystemException('publish returned no destination', partPath);
    }
    return result;
  }

  /// iOS: the user chooses the Files location through
  /// `UIDocumentPickerViewController(forExporting:asCopy:true)`.
  ///
  /// The part is first moved (staged) inside the staging directory under the
  /// desired file name, because the picker exports the source under its own
  /// name. The native side clones that file into its own temporary export
  /// directory, presents the picker and cleans the export copy up again, so
  /// nothing but the staging file survives here:
  ///
  /// * success — the staged file is deleted, the returned destination is the
  ///   path the user picked;
  /// * cancel / failure — the staged file is moved back to the part's original
  ///   path so the received bytes are kept for a retry, and the error is
  ///   rethrown to the caller.
  Future<String> _publishToDocumentPicker(File part, String name) async {
    final export = await _stageExport(part, name);
    try {
      final String? result;
      try {
        result = await _channel.invokeMethod<String>('publish', {
          'path': export.file.path,
          'filename': name,
        });
      } on MissingPluginException {
        // No native half on this build (host unit tests, unsupported target):
        // keep the pre-channel behaviour instead of failing the transfer.
        // Deliberately *not* used for PlatformException — a picker cancel or a
        // native rejection must surface to the caller, never silently drop the
        // file into the app's Documents directory.
        await _restoreStagedPart(part, export);
        return _publishToDocumentsAndDropPart(part, name);
      }
      if (result == null || result.isEmpty) {
        throw FileSystemException('publish returned no destination', part.path);
      }
      await _cleanupExport(export, keepPayload: false);
      return result;
    } catch (_) {
      await _restoreStagedPart(part, export);
      rethrow;
    }
  }

  Future<String> _publishToDocumentsAndDropPart(File part, String name) async {
    final destination = await _publishToDocuments(part, name);
    await _deleteQuietly(part);
    return destination;
  }

  /// Moves [part] into a fresh directory inside the staging directory so the
  /// exported file already carries the desired [name]. Moving is a rename
  /// (same filesystem, no data copy); a rename that the filesystem refuses
  /// falls back to a streaming copy.
  Future<({Directory directory, File file})> _stageExport(
    File part,
    String name,
  ) async {
    final staging = await _stagingDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (var attempt = 0; attempt < _maxUniqueAttempts; attempt++) {
      final directory = Directory(
        _join(staging.path, '$_exportDirPrefix$stamp-$attempt'),
      );
      final staged = File(_join(directory.path, name));
      if (await directory.exists() || await staged.exists()) continue;
      try {
        await directory.create(recursive: true);
      } on FileSystemException {
        continue;
      }
      try {
        await part.rename(staged.path);
      } on FileSystemException {
        try {
          await part.copy(staged.path);
        } catch (_) {
          await _cleanupExport((
            directory: directory,
            file: staged,
          ), keepPayload: false);
          rethrow;
        }
        await _deleteQuietly(part);
      }
      return (directory: directory, file: staged);
    }
    throw FileSystemException('could not stage the export file', staging.path);
  }

  /// After a cancel or a native failure the staged export is moved back to the
  /// part's original path, so the received bytes survive for a retry.
  Future<void> _restoreStagedPart(
    File part,
    ({Directory directory, File file}) export,
  ) async {
    var restored = false;
    try {
      if (await export.file.exists() && !await part.exists()) {
        await export.file.rename(part.path);
      }
      restored = await part.exists();
    } on FileSystemException {
      // Leave the staged bytes where they are rather than dropping the
      // download; the staging directory is app-private and reclaimed by the OS.
    }
    await _cleanupExport(export, keepPayload: !restored);
  }

  /// Drops the staged export copy. With [keepPayload] the staged file is kept
  /// and only an already empty directory is removed.
  static Future<void> _cleanupExport(
    ({Directory directory, File file}) export, {
    required bool keepPayload,
  }) async {
    try {
      if (!keepPayload && await export.file.exists()) {
        await export.file.delete();
      }
      if (!await export.directory.exists()) return;
      if (keepPayload && await export.file.exists()) return;
      await export.directory.delete();
    } on FileSystemException {
      // Cleanup is best effort: the export already reached the destination (or
      // the payload is preserved), so a leftover empty directory is harmless.
    }
  }

  /// Desktop / host fallback: the app's Documents directory. `part.copy`
  /// streams in native code, so the memory cost is independent of the file
  /// size.
  Future<String> _publishToDocuments(File part, String name) async {
    final documents =
        await (_documentsDirectory ?? getApplicationDocumentsDirectory)();
    await documents.create(recursive: true);
    final dot = name.lastIndexOf('.');
    final hasExtension = dot > 0 && dot < name.length - 1;
    final stem = hasExtension ? name.substring(0, dot) : name;
    final extension = hasExtension ? name.substring(dot) : '';
    for (var attempt = 0; attempt < _maxUniqueAttempts; attempt++) {
      final candidateName = attempt == 0 ? name : '$stem-$attempt$extension';
      final candidate = File(_join(documents.path, candidateName));
      try {
        // Claim the name atomically so we never overwrite or follow a link.
        await candidate.create(exclusive: true);
      } on FileSystemException {
        continue;
      }
      try {
        await part.copy(candidate.path);
        return candidate.path;
      } catch (_) {
        await _deleteQuietly(candidate);
        rethrow;
      }
    }
    throw FileSystemException('no free destination name', documents.path);
  }

  static String _partStem(String filename) {
    final cleaned = filename
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^\.+'), '');
    if (cleaned.isEmpty) return 'download';
    return cleaned.length <= 40 ? cleaned : cleaned.substring(0, 40);
  }

  static String _join(String directory, String child) =>
      directory.endsWith(Platform.pathSeparator)
      ? '$directory$child'
      : '$directory${Platform.pathSeparator}$child';

  static bool _samePath(String a, String b) {
    String normalize(String value) {
      var normalized = value.replaceAll('\\', '/');
      while (normalized.length > 1 && normalized.endsWith('/')) {
        normalized = normalized.substring(0, normalized.length - 1);
      }
      return Platform.isWindows ? normalized.toLowerCase() : normalized;
    }

    return normalize(a) == normalize(b);
  }

  static Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      await entity.delete();
    } on FileSystemException {
      // The staged file is already gone (or the OS reclaimed it); the publish
      // itself succeeded, so a failed cleanup must not turn into a failed export.
    }
  }
}
