import 'dart:convert';

import 'chat_transcript_row.dart';

/// Explicit choices only. Default-open failures must still react to new data.
/// Owned by one paired connection. No transcript text is retained.
class MobileChatDisclosures {
  final _choices = <String, bool>{};

  bool? operator [](String key) => _choices[key];

  void operator []=(String key, bool open) {
    _choices.remove(key);
    _choices[key] = open;
    if (_choices.length > 512) _choices.remove(_choices.keys.first);
  }
}

class MobileToolRunData {
  MobileToolRunData(this.identity);
  final String identity;
  final rows = <ChatTranscriptRow>[];
  final memberIds = <String>[];
}

class MobileArchivedWorkflow {
  const MobileArchivedWorkflow(this.anchor, this.workflow);
  final String anchor;
  final ChatWorkflowState workflow;
}

/// History and live Pi messages use different message prefixes. The tool ID
/// after #tool: survives that change. Some providers reuse a call ID, so give
/// each occurrence its own identity even across non-adjacent runs.
List<Object> mobileTranscriptEntries(
  List<ChatTranscriptRow> rows,
  String scope,
) {
  final entries = <Object>[];
  final seen = <String, int>{};
  MobileToolRunData? run;
  for (final row in rows) {
    if (row.kind == ChatTranscriptRowKind.tool) {
      final marker = row.id.indexOf('#tool:');
      final provider = marker < 0 ? row.id : row.id.substring(marker + 6);
      final ordinal = seen.update(provider, (n) => n + 1, ifAbsent: () => 0);
      final identity = jsonEncode([scope, provider, ordinal]);
      if (run == null) {
        run = MobileToolRunData('run:$identity');
        entries.add(run);
      }
      run.rows.add(row);
      run.memberIds.add('tool:$identity');
    } else {
      entries.add(row);
      run = null;
    }
    if (row.workflowAfter case final archived? when archived.isNotEmpty) {
      entries.add(MobileArchivedWorkflow(row.id, archived));
      run = null;
    }
  }
  return entries;
}
