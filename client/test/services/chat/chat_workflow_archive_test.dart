import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_workflow_archive.dart';
import 'package:teampilot/services/chat/mobile_chat_disclosures.dart';
import 'package:teampilot/services/pairing/pairing_chat_delta.dart';

const _finished = ChatWorkflowAgent(
  id: 'worker',
  title: 'Check tests',
  type: 'review',
  phase: ChatWorkflowPhase.completed,
  summary: 'All good.',
  startedAtMs: 1000,
  settledAtMs: 6000,
);
const _live = ChatWorkflowAgent(id: 'later', phase: ChatWorkflowPhase.running);
const _group = ChatWorkflowState(agents: [_finished]);
ChatTranscriptRow _tool(int i) => ChatTranscriptRow(
  id: 'm$i#tool:$i',
  kind: ChatTranscriptRowKind.tool,
  toolName: 'Read',
  text: 'Test output for the read call number $i',
);
ChatTranscriptSnapshot _snapshot(List<ChatTranscriptRow> rows) =>
    ChatTranscriptSnapshot(sessionId: 'same', family: 'pi', rows: rows);

void main() {
  test(
    'archive retains settled agents only, with immutable previous snapshots',
    () {
      final rows = [_tool(0)];
      final old = rows.first;
      expect(old.toJson().containsKey('workflowAfter'), isFalse);
      archiveChatWorkflow(rows, const ChatWorkflowState(agents: [_live]));
      expect(rows.single, same(old));
      archiveChatWorkflow(
        rows,
        const ChatWorkflowState(agents: [_finished, _live]),
      );
      final archived = rows.single;
      expect(old.workflowAfter, isNull);
      expect(archived.workflowAfter, _group);
      expect(archived.copyWith(text: 'new').workflowAfter, _group);
      expect(
        ChatTranscriptRow.fromJson(jsonDecode(jsonEncode(archived.toJson()))),
        archived,
      );
      archiveChatWorkflow(rows, _group);
      expect(rows.single, same(archived));
    },
  );
  test('archive limit removes only the metadata, never the chat rows', () {
    final rows = <ChatTranscriptRow>[];
    for (var i = 0; i < maxArchivedWorkflows + 5; i++) {
      rows.add(_tool(i));
      archiveChatWorkflow(rows, _group);
    }
    expect(rows.take(5), [for (var i = 0; i < 5; i++) _tool(i)]);
    expect(
      rows.where((row) => row.workflowAfter != null),
      hasLength(maxArchivedWorkflows),
    );
    expect(rows.last.workflowAfter, _group);
  });
  test(
    'pairing delta carries frozen groups even with unchanged text and a new message',
    () {
      final old = _snapshot([_tool(0), _tool(1)]);
      final updated = [...old.rows];
      archiveChatWorkflow(updated, _group);
      updated.add(_tool(2));
      final patch = PairingChatDelta.encode(old, _snapshot(updated), 5)!;
      expect(patch['keep'], 1);
      final result = PairingChatDelta.apply(
        old,
        5,
        jsonDecode(jsonEncode(patch)),
      );
      expect(result, updated);
      final entries = mobileTranscriptEntries(result, 'pane');
      expect(entries, hasLength(3));
      expect((entries.first as MobileToolRunData).rows, hasLength(2));
      expect((entries[1] as MobileArchivedWorkflow).workflow, _group);
      expect((entries.last as MobileToolRunData).rows.single, updated.last);
    },
  );
}
