import 'dart:convert';

import 'chat_transcript_row.dart';
import 'chat_workflow_archive.dart';

/// App-server item IDs are scoped to a turn. Keep insertion order when a final
/// item replaces streamed deltas, including interleaved command output.
class CodexTurnItems {
  final _items = <(String, String), ChatTranscriptRow>{};
  List<ChatTranscriptRow> get rows =>
      _items.values.where((r) => !r.isEmpty).toList();

  ChatTranscriptRow? find(String turn, Object? item) => _items[(turn, item)];

  void finish(String turn) {
    _items.updateAll(
      (key, row) =>
          key.$1 == turn && row.running ? row.copyWith(running: false) : row,
    );
  }

  final _archived = <(String, String)>[];
  (String, String)? _lastVisible;

  /// Called before advancing to the next turn, including during ordered replay.
  /// Keep only the anchors, so restoring a long session stays linear.
  void archiveWorkflow(String turn, ChatWorkflowState? workflow) {
    final key = _lastVisible;
    if (workflow == null || workflow.isEmpty || key == null || key.$1 != turn) {
      return;
    }
    final row = _items[key]!;
    final rows = [row];
    archiveChatWorkflow(rows, workflow);
    if (identical(rows.single, row)) return;
    _items[key] = rows.single;
    _archived.remove(key);
    _archived.add(key);
    if (_archived.length > maxArchivedWorkflows) {
      final oldest = _archived.removeAt(0);
      _items[oldest] = _items[oldest]!.copyWith(clearWorkflowAfter: true);
    }
  }

  void update(String turn, Map item, {required bool completed}) {
    final id = item['id'];
    if (id is! String || id.isEmpty) return;
    final key = (turn, id);
    final previous = _items[key];
    final kind = item['type'];
    final rowId = jsonEncode([turn, id]);
    // A replayed or duplicated item must not drop the frozen subagent summary
    // an earlier turn archived onto this row.
    final frozen = previous?.workflowAfter;
    ChatTranscriptRow text(ChatTranscriptRowKind role, String value) =>
        ChatTranscriptRow(
          id: rowId,
          kind: role,
          text: value.isEmpty ? previous?.text ?? '' : value,
          workflowAfter: frozen,
        );
    ChatTranscriptRow tool(String name, Object? detail, Object? output) =>
        ChatTranscriptRow(
          id: rowId,
          kind: ChatTranscriptRowKind.tool,
          toolName: name,
          detail: detail?.toString() ?? previous?.detail ?? '',
          text: _limit(output?.toString() ?? previous?.text ?? ''),
          running: !completed,
          workflowAfter: frozen,
        );
    final row = switch (kind) {
      'userMessage' => text(
        ChatTranscriptRowKind.user,
        _maps(item['content'])
            .where((b) => b['type'] == 'text')
            .map((b) => b['text'])
            .whereType<String>()
            .join('\n'),
      ),
      'agentMessage' || 'plan' => text(
        ChatTranscriptRowKind.assistant,
        item['text'] as String? ?? '',
      ),
      // Only the public summary belongs in a transcript.
      'reasoning' => text(
        ChatTranscriptRowKind.thought,
        (item['summary'] as List? ?? const []).whereType<String>().join('\n'),
      ),
      'commandExecution' => tool(
        'commandExecution',
        item['command'],
        item['aggregatedOutput'],
      ),
      'fileChange' => tool(
        'fileChange',
        _maps(item['changes']).map((c) => c['path']).join(', '),
        _maps(
          item['changes'],
        ).map((c) => '${c['path']}\n${c['diff'] ?? ''}').join('\n'),
      ),
      'mcpToolCall' => tool(
        '${item['server']}/${item['tool']}',
        item['arguments'],
        item['error'] ?? item['result'],
      ),
      'webSearch' => tool('webSearch', item['query'], item['action']),
      _ => null,
    };
    if (row != null) {
      if (!row.isEmpty && (previous == null || previous.isEmpty)) {
        _lastVisible = key;
      }
      _items[key] = row;
    }
  }

  void delta(String turn, String method, Map params) {
    final id = params['itemId'];
    final fragment = params['delta'];
    if (id is! String || fragment is! String) return;
    final key = (turn, id);
    final previous = _items[key];
    final kind = switch (method) {
      'item/agentMessage/delta' ||
      'item/plan/delta' => ChatTranscriptRowKind.assistant,
      'item/reasoning/summaryTextDelta' => ChatTranscriptRowKind.thought,
      'item/commandExecution/outputDelta' ||
      'item/fileChange/outputDelta' => ChatTranscriptRowKind.tool,
      _ => null,
    };
    if (kind == null || (previous != null && previous.kind != kind)) return;
    final row =
        previous ??
        ChatTranscriptRow(
          id: jsonEncode([turn, id]),
          kind: kind,
          toolName: kind == ChatTranscriptRowKind.tool
              ? method.split('/')[1]
              : '',
          running: kind == ChatTranscriptRowKind.tool,
        );
    final next = row.text + fragment;
    if (previous == null || previous.isEmpty) _lastVisible = key;
    _items[key] = row.copyWith(
      text: kind == ChatTranscriptRowKind.tool ? _limit(next) : next,
    );
  }

  static Iterable<Map> _maps(Object? list) =>
      (list as List? ?? const []).whereType<Map>();
  static String _limit(String value) =>
      value.length > 4000 ? '${value.substring(0, 4000)}…' : value;
}
