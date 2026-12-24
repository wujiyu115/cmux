import 'package:flutter/material.dart';

import '../../../../services/workspace_dnd/workspace_drop_target.dart';
import '../../../../services/workspace_dnd/workspace_file_ref.dart';

/// Called only by the composer's EditableText. Its standard paste action
/// owns selection replacement, text formatters and undo for ordinary text.
class ChatPasteAction extends Action<PasteTextIntent> {
  ChatPasteAction(this.paste);

  final void Function(VoidCallback pasteText) paste;

  @override
  Object? invoke(PasteTextIntent intent) {
    // Flutter clears callingAction when invoke returns, before image lookup
    // finishes. Capture the actual editor action while it is available.
    final editor = callingAction;
    paste(() => editor?.invoke(intent));
    return null;
  }
}

/// The default menu omits Paste for an image-only clipboard. Add it without
/// probing the clipboard until the user explicitly chooses Paste.
Widget chatPasteMenu(
  EditableTextState editor,
  void Function(VoidCallback) paste,
) {
  final items = [...editor.contextMenuButtonItems];
  final index = items.indexWhere(
    (item) => item.type == ContextMenuButtonType.paste,
  );
  final original = index < 0 ? null : items[index].onPressed;
  final button = ContextMenuButtonItem(
    type: ContextMenuButtonType.paste,
    onPressed: () {
      editor.hideToolbar();
      paste(() {
        if (editor.mounted) original?.call();
      });
    },
  );
  if (index < 0) {
    items.add(button);
  } else {
    items[index] = button;
  }
  return AdaptiveTextSelectionToolbar.buttonItems(
    anchors: editor.contextMenuAnchors,
    buttonItems: items,
  );
}

class ChatAttachmentDropTarget implements WorkspaceDropTarget {
  const ChatAttachmentDropTarget(this.onDrop);

  final Future<int> Function(WorkspaceDragPayload)? onDrop;

  @override
  bool accepts(DragPayloadKind kind) =>
      onDrop != null && kind == DragPayloadKind.workspaceFile;

  @override
  Future<DropOutcome> consume(WorkspaceDragPayload payload) async {
    if (!accepts(payload.kind) || payload.isEmpty) return DropOutcome.empty;
    return DropOutcome(delivered: await onDrop!(payload));
  }
}
