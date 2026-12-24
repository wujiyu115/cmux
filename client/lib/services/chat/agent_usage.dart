import 'chat_transcript_row.dart';

typedef UsageSource = ({
  String target,
  String? profile,
  String pane,
  ChatTranscriptSnapshot snapshot,
});
typedef UsageAccount = ({String target, String? profile, String family});

/// Multiple panes can resume the same cumulative thread. Use its largest
/// reported count once per runtime, profile and CLI.
Map<UsageAccount, int> openChatUsage(Iterable<UsageSource> sources) {
  final threads = <(UsageAccount, bool, String), int>{};
  for (final item in sources) {
    final state = item.snapshot;
    final count = state.controls?.totalTokens;
    if (count == null || count < 0) continue;
    final account = (
      target: item.target,
      profile: item.profile,
      family: state.family ?? '',
    );
    final id = state.sessionId;
    final key = (account, id == null, id ?? item.pane);
    if ((threads[key] ?? -1) < count) threads[key] = count;
  }
  final totals = <UsageAccount, int>{};
  for (final entry in threads.entries) {
    totals.update(
      entry.key.$1,
      (n) => n + entry.value,
      ifAbsent: () => entry.value,
    );
  }
  return totals;
}
