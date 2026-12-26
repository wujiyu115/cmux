import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../widgets/app_toast/app_toast.dart';

/// A chat draft that can receive an explicit editor/terminal selection.
class ChatSelectionTarget {
  const ChatSelectionTarget({
    required this.owner,
    required this.workspaceId,
    required this.label,
    required this.insert,
  });

  final Object owner;
  final String workspaceId;

  /// Human-readable target shown in the picker (e.g. session title).
  final String label;

  /// Inserts [text] into this target's draft without sending. Returns true
  /// when the draft accepted the insertion.
  final bool Function(String text) insert;
}

/// Explicit selection-to-chat-draft channel shared by editor and terminal
/// context menus. Chat panes register themselves; menus only ever insert into
/// a target registered for the same workspace, and never send.
abstract final class ChatSelection {
  /// Upper bound for one inserted selection so huge scrollback stays bounded.
  static const int maxTextLength = 8000;

  static final LinkedHashMap<Object, ChatSelectionTarget> _targets =
      LinkedHashMap<Object, ChatSelectionTarget>.identity();

  static void register(
    Object owner,
    String workspaceId,
    String label,
    bool Function(String) insert,
  ) {
    final id = workspaceId.trim();
    if (id.isEmpty) return;
    final name = label.trim();
    _targets[owner] = ChatSelectionTarget(
      owner: owner,
      workspaceId: id,
      label: name.isEmpty ? id : name,
      insert: insert,
    );
  }

  static void unregister(Object owner) {
    _targets.remove(owner);
  }

  static List<ChatSelectionTarget> targetsFor(String workspaceId) {
    final id = workspaceId.trim();
    if (id.isEmpty) return const <ChatSelectionTarget>[];
    return _targets.values
        .where((target) => target.workspaceId == id)
        .toList(growable: false);
  }

  static bool hasTargetsFor(String workspaceId) =>
      targetsFor(workspaceId).isNotEmpty;

  /// Trims and caps selection text before insertion.
  static String normalize(String text) {
    final trimmed = text.trim();
    if (trimmed.length <= maxTextLength) return trimmed;
    return trimmed.substring(0, maxTextLength);
  }

  /// Inserts into exactly [target]. Refuses a target that was unregistered or
  /// replaced by another pane while the picker was open.
  static bool insertInto(ChatSelectionTarget target, String text) {
    final normalized = normalize(text);
    if (normalized.isEmpty) return false;
    if (!identical(_targets[target.owner], target)) return false;
    return target.insert(normalized);
  }

  /// Shows the target picker for [workspaceId], then inserts [text] into the
  /// chosen target's draft. Cancelling or an empty selection inserts nothing.
  static Future<bool> addFromMenu({
    required BuildContext context,
    required String workspaceId,
    required String text,
    required Offset globalPosition,
  }) async {
    final normalized = normalize(text);
    if (normalized.isEmpty) {
      AppToast.show(
        context,
        message: context.l10n.chatSelectionEmpty,
        record: false,
      );
      return false;
    }
    final targets = targetsFor(workspaceId);
    if (targets.isEmpty) {
      AppToast.show(
        context,
        message: context.l10n.chatSelectionNoTarget,
        record: false,
      );
      return false;
    }
    final selected = await showTpActionMenuFromSpecs<int>(
      context: context,
      globalPosition: globalPosition,
      specs: <TpActionMenuSpec>[
        for (var i = 0; i < targets.length; i++)
          TpActionMenuSpec.item(
            value: i,
            icon: Icons.chat_bubble_outline,
            label: targets[i].label,
          ),
      ],
    );
    if (selected == null || selected < 0 || selected >= targets.length) {
      return false;
    }
    final inserted = insertInto(targets[selected], normalized);
    if (!context.mounted) return inserted;
    AppToast.show(
      context,
      message: inserted
          ? context.l10n.chatSelectionInserted
          : context.l10n.chatSelectionNoTarget,
      variant: inserted ? TpToastVariant.success : TpToastVariant.info,
      record: false,
    );
    return inserted;
  }
}
