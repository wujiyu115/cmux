import 'package:flutter/widgets.dart';

import '../../../../services/chat/chat_attachment.dart';

/// Receives a finished annotated screenshot plus its numbered notes. Returns
/// true when the attachment was staged in the current draft; false (draft is
/// full, or the bytes exceeded the attachment budget) keeps the editor open.
typedef ChatAnnotationAddCallback =
    bool Function(ChatAttachment image, String notes);

/// Provides the "put this annotated screenshot back into the draft" action to
/// the chat transcript without the transcript knowing about the draft.
///
/// Wrap `ChatTranscriptPane`; any image viewer below it then offers the
/// annotate action, and confirming the editor calls [onAdd].
class ChatAnnotationScope extends InheritedWidget {
  const ChatAnnotationScope({
    super.key,
    required this.onAdd,
    required super.child,
  });

  final ChatAnnotationAddCallback onAdd;

  /// Reads the current callback without registering a build dependency, so it
  /// is safe to call from a tap handler or before pushing a dialog route.
  static ChatAnnotationAddCallback? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ChatAnnotationScope>()?.onAdd;

  @override
  bool updateShouldNotify(ChatAnnotationScope oldWidget) =>
      !identical(oldWidget.onAdd, onAdd);
}
