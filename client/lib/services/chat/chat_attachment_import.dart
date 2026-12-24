import 'dart:io' show Platform;
import 'dart:typed_data';

import '../compose/compose_image_clipboard.dart';
import '../io/filesystem.dart';
import '../io/local_filesystem.dart';
import '../storage/app_storage.dart';
import '../workspace_dnd/path_namespace.dart';
import '../workspace_dnd/workspace_file_ref.dart';
import 'chat_attachment.dart';

/// Only explicit drops can cause a path to be opened. Clipboard text, even
/// when it looks like an absolute filename, belongs to the text editor.
class ChatAttachmentImport {
  const ChatAttachmentImport({
    this.clipboard = const PasteboardComposeImageClipboardReader(),
    this.hostFilesystem,
  });

  final ComposeImageClipboardReader clipboard;
  final Filesystem? hostFilesystem;

  Future<List<ChatAttachment>?> paste(List<ChatAttachment> current) async {
    final ComposeImageClipboardPayload? payload;
    try {
      payload = await clipboard.readImageBytes();
    } on Exception {
      // A missing or inaccessible image provider must not block text paste.
      return null;
    }
    if (payload == null) return null;
    return ChatAttachment.append(current, [payload], (image, remaining) async {
      if (image.bytes.length > remaining) throw const FormatException();
      final name =
          'screenshot-${DateTime.now().millisecondsSinceEpoch}.${image.extension}';
      final file = ChatAttachment.parse(name, Uint8List.fromList(image.bytes));
      if (file.mime == null) throw const FormatException();
      return file;
    });
  }

  Future<List<ChatAttachment>> drop(
    List<ChatAttachment> current,
    WorkspaceDragPayload payload,
  ) {
    final local = Platform.isWindows
        ? const PathNamespace.localWindows()
        : const PathNamespace.localPosix();
    final storage = PathNamespace.ofCurrentStorage();
    final workspaceFs = AppStorage.fs;
    final hostFs = hostFilesystem ?? LocalFilesystem();
    return ChatAttachment.append(current, payload.refs, (ref, remaining) {
      // Explorer/Finder always supplies host paths, even in a remote tab.
      // File tree paths retain the storage backend that produced them.
      final fs = ref.namespace == local
          ? hostFs
          : ref.namespace == storage
          ? workspaceFs
          : null;
      if (fs == null || ref.isDirectory) throw const FormatException();
      return _readDropped(fs, ref.nativePath, remaining);
    });
  }

  static Future<ChatAttachment> _readDropped(
    Filesystem fs,
    String path,
    int remaining,
  ) async {
    if (!fs.pathContext.isAbsolute(path)) throw const FormatException();
    final stat = await fs.stat(path);
    final size = stat.size;
    if (!stat.isFile || size == null || size <= 0 || size > remaining) {
      throw const FormatException();
    }
    // Reject partial reads or a file that grew after stat, never truncate it.
    final bytes = await fs.readBytesRange(path, 0, size + 1);
    if (bytes == null || bytes.length != size) throw const FormatException();
    return ChatAttachment.parse(
      fs.pathContext.basename(path),
      Uint8List.fromList(bytes),
    );
  }
}
