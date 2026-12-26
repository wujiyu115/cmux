import '../../../../l10n/l10n_extensions.dart';

/// Compact duration for mobile transcript rows. Seconds stay under a minute;
/// longer work uses minutes plus the remainder, matching elapsed timers.
String formatMobileChatDuration(AppLocalizations l, int seconds) {
  final total = seconds < 0 ? 0 : seconds;
  if (total < 60) return l.chatWorkflowSeconds(total);
  return l.mobileChatMinutesSeconds(total ~/ 60, total % 60);
}
