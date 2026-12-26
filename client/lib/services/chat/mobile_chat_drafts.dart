import 'chat_attachment.dart';

/// Only the paired client owns these drafts. Never include them in an agent
/// launch request or send them to a different pane.
typedef MobileChatDraft = ({String text, List<ChatAttachment> files});

class MobileChatDrafts {
  final _saved = <String, MobileChatDraft>{};

  MobileChatDraft? take(String id) => _saved.remove(id);

  void save(String id, MobileChatDraft draft) {
    _saved.remove(id);
    if (draft.text.isEmpty && draft.files.isEmpty) return;
    _saved[id] = draft;
    if (_saved.length > 12) _saved.remove(_saved.keys.first);
  }

  void clear() => _saved.clear();
}
