import 'package:flutter/material.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/chat_review.dart';
import '../../services/diff/diff_model.dart';
import '../../services/diff/unified_diff_parser.dart';

/// Opens the diff review panel for [path] in [workspaceId].
///
/// [loadDiff] is called on demand (opening the panel / pressing reload), never
/// at page mount. Notes live in the workspace-scoped store and are re-checked
/// against every freshly loaded diff: anchors whose lines changed or vanished
/// are rejected and excluded from the merged draft.
Future<void> showDiffReviewSheet(
  BuildContext context, {
  required String workspaceId,
  required String path,
  required Future<String?> Function() loadDiff,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DiffReviewSheet(
      workspaceId: workspaceId,
      path: path,
      loadDiff: loadDiff,
    ),
  );
}

/// Selectable diff rows + note editor + merged editable draft + target picker.
class DiffReviewSheet extends StatefulWidget {
  const DiffReviewSheet({
    required this.workspaceId,
    required this.path,
    required this.loadDiff,
    super.key,
  });

  final String workspaceId;
  final String path;
  final Future<String?> Function() loadDiff;

  @override
  State<DiffReviewSheet> createState() => _DiffReviewSheetState();
}

class _DiffReviewSheetState extends State<DiffReviewSheet> {
  late final ChatReviewNoteStore _store = ChatReviewStores.of(
    widget.workspaceId,
  );
  final _comment = TextEditingController();
  final _draft = TextEditingController();

  DiffResult? _result;
  bool _loading = true;
  bool _failed = false;
  bool _draftEdited = false;

  ChatReviewSide _side = ChatReviewSide.right;
  int? _anchorRow;
  int? _focusRow;
  String? _targetId;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStoreChanged);
    _load();
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChanged);
    _comment.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    setState(() {});
    _syncDraft();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final diff = await widget.loadDiff();
    if (!mounted) return;
    final result = parseUnifiedDiffToResult(diff ?? '');
    _store.revalidatePath(widget.path, result);
    setState(() {
      _loading = false;
      _failed = diff == null;
      _result = result;
      _anchorRow = null;
      _focusRow = null;
    });
    _syncDraft();
  }

  void _syncDraft() {
    if (_draftEdited) return;
    final next = _store.draftFor(widget.path);
    if (_draft.text == next) return;
    _draft.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  List<DiffRow> get _rows => _result?.rows ?? const <DiffRow>[];

  /// 1-based line number of [row] on [side], or null for a filler row.
  int? _lineNo(DiffRow row, ChatReviewSide side) =>
      side == ChatReviewSide.left ? row.leftLineNo : row.rightLineNo;

  String? _text(DiffRow row, ChatReviewSide side) =>
      side == ChatReviewSide.left ? row.leftText : row.rightText;

  /// Selected row span resolved to a line range on the active side.
  (int, int)? get _selection {
    final anchor = _anchorRow;
    if (anchor == null) return null;
    final focus = _focusRow ?? anchor;
    final lo = anchor <= focus ? anchor : focus;
    final hi = anchor <= focus ? focus : anchor;
    int? start;
    int? end;
    for (var i = lo; i <= hi && i < _rows.length; i++) {
      final lineNo = _lineNo(_rows[i], _side);
      if (lineNo == null) continue;
      start ??= lineNo;
      if (end == null || lineNo > end) end = lineNo;
      if (lineNo < start) start = lineNo;
    }
    if (start == null || end == null) return null;
    return (start, end);
  }

  void _tapRow(int index) {
    setState(() {
      if (_anchorRow == null) {
        _anchorRow = index;
        _focusRow = index;
        // Pick a side that actually exists on the tapped row.
        final row = _rows[index];
        if (_lineNo(row, _side) == null) {
          _side = _side == ChatReviewSide.left
              ? ChatReviewSide.right
              : ChatReviewSide.left;
        }
      } else if (_anchorRow == index && _focusRow == index) {
        _anchorRow = null;
        _focusRow = null;
      } else {
        _focusRow = index;
      }
    });
  }

  void _setSide(ChatReviewSide side) {
    if (_side == side) return;
    setState(() => _side = side);
  }

  void _addNote() {
    final result = _result;
    final selected = _selection;
    final comment = _comment.text.trim();
    if (result == null || selected == null || comment.isEmpty) return;
    final note = captureChatReviewNote(
      result: result,
      id: _store.nextId(),
      path: widget.path,
      side: _side,
      startLine: selected.$1,
      endLine: selected.$2,
      comment: comment,
    );
    if (note == null) return;
    _store.add(note);
    _comment.clear();
    setState(() {
      _anchorRow = null;
      _focusRow = null;
      _draftEdited = false;
    });
    _syncDraft();
  }

  ChatReviewDeliveryResult _send() {
    final text = _draft.text.trim();
    if (text.isEmpty) {
      return const ChatReviewDeliveryResult(
        ChatReviewDeliveryStatus.emptyDraft,
      );
    }
    final targets = ChatReviewDrafts.instance.targetsFor(widget.workspaceId);
    if (targets.isEmpty) {
      return const ChatReviewDeliveryResult(ChatReviewDeliveryStatus.noTarget);
    }
    final chosen = _targetId;
    if (chosen == null) {
      return ChatReviewDrafts.instance.deliverToCurrentSession(
        workspaceId: widget.workspaceId,
        text: text,
      );
    }
    return ChatReviewDrafts.instance.deliver(
      workspaceId: widget.workspaceId,
      text: text,
      paneId: chosen,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final notes = _store.notesFor(widget.path);
    final rejected = _store.rejectedFor(widget.path);
    final targets = ChatReviewDrafts.instance.targetsFor(widget.workspaceId);
    final selected = _selection;
    final commentReady = selected != null && _comment.text.trim().isNotEmpty;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.86,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, l10n, notes.length),
              if (rejected.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    rejected
                        .map(
                          (check) =>
                              check.status == ChatReviewNoteStatus.changed
                              ? l10n.chatReviewStaleChanged
                              : l10n.chatReviewStaleRemoved,
                        )
                        .join(' · '),
                    style: TextStyle(color: cs.error, fontSize: 12),
                  ),
                ),
              Expanded(child: _rowsPane(context, l10n, cs, selected)),
              if (notes.isNotEmpty) _notesStrip(context, l10n, cs, notes),
              _composer(context, l10n, cs, selected, commentReady),
              _sendBar(context, l10n, cs, targets),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppLocalizations l10n, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${l10n.chatReviewTitle} · $count',
              style: Theme.of(context).textTheme.titleSmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: l10n.gitRefresh,
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
    );
  }

  Widget _rowsPane(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
    (int, int)? selected,
  ) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed || _rows.isEmpty) {
      return Center(
        child: Text(
          _failed ? l10n.pairingDiffFailed : l10n.diffNoChanges,
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              ChoiceChip(
                label: Text(l10n.chatReviewSideLeft),
                selected: _side == ChatReviewSide.left,
                onSelected: (_) => _setSide(ChatReviewSide.left),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(l10n.chatReviewSideRight),
                selected: _side == ChatReviewSide.right,
                onSelected: (_) => _setSide(ChatReviewSide.right),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.chatReviewSelectHint,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _rows.length,
            itemBuilder: (context, index) => _row(context, cs, index, selected),
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ColorScheme cs,
    int index,
    (int, int)? selected,
  ) {
    final row = _rows[index];
    final lineNo = _lineNo(row, _side);
    final inSelection =
        lineNo != null &&
        selected != null &&
        lineNo >= selected.$1 &&
        lineNo <= selected.$2;
    final anchor = _anchorRow;
    final active =
        anchor != null &&
        index >= (anchor <= (_focusRow ?? anchor) ? anchor : _focusRow!) &&
        index <=
            (anchor <= (_focusRow ?? anchor) ? (_focusRow ?? anchor) : anchor);
    final bg = inSelection
        ? cs.primary.withValues(alpha: 0.22)
        : switch (row.kind) {
            DiffRowKind.insert => cs.primary.withValues(alpha: 0.10),
            DiffRowKind.delete => cs.error.withValues(alpha: 0.10),
            _ => null,
          };
    final numbering = StringBuffer();
    if (row.leftLineNo != null) numbering.write('${row.leftLineNo} ');
    if (row.rightLineNo != null) numbering.write('${row.rightLineNo} ');
    final text = _text(row, _side) ?? row.rightText ?? row.leftText ?? '';
    return InkWell(
      onTap: () => _tapRow(index),
      child: Container(
        color: bg,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 56,
              child: Text(
                numbering.toString().trim(),
                style: TextStyle(
                  fontSize: 11,
                  color: active ? cs.primary : cs.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
          ],
        ),
      ),
    );
  }

  Widget _notesStrip(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
    List<ChatReviewNote> notes,
  ) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InputChip(
                label: Text(
                  '${note.side == ChatReviewSide.left ? 'L' : 'R'}${note.startLine}-${note.endLine}: ${note.comment}',
                  overflow: TextOverflow.ellipsis,
                ),
                onDeleted: () => _store.remove(widget.path, note.id),
              ),
            ),
        ],
      ),
    );
  }

  Widget _composer(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
    (int, int)? selected,
    bool commentReady,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _comment,
              decoration: InputDecoration(
                isDense: true,
                hintText: selected == null
                    ? l10n.chatReviewSelectHint
                    : '${l10n.chatReviewCommentHint} (${selected.$1}-${selected.$2})',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: commentReady ? _addNote : null,
            child: Text(l10n.chatReviewAddNote),
          ),
        ],
      ),
    );
  }

  Widget _sendBar(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
    List<ChatReviewTarget> targets,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _draft,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: l10n.chatReviewDraftLabel,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => _draftEdited = true,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (targets.length > 1)
                Expanded(
                  child: DropdownButton<String>(
                    value: targets.any((t) => t.paneId == _targetId)
                        ? _targetId
                        : targets.first.paneId,
                    isExpanded: true,
                    items: [
                      for (final target in targets)
                        DropdownMenuItem(
                          value: target.paneId,
                          child: Text(
                            target.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _targetId = value),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    targets.isEmpty
                        ? l10n.chatReviewNoTarget
                        : targets.first.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () {
                  final result = _send();
                  if (!context.mounted) return;
                  final message = result.isOk
                      ? l10n.chatReviewSent
                      : result.status == ChatReviewDeliveryStatus.noTarget
                      ? l10n.chatReviewNoTarget
                      : l10n.chatReviewSendFailed;
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(message)));
                  if (result.isOk) Navigator.of(context).maybePop();
                },
                icon: const Icon(Icons.send, size: 16),
                label: Text(l10n.chatReviewSendToChat),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
