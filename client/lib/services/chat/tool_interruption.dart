/// Only structured provider fields count. Free-form output can itself contain
/// words like "aborted" even after a successful command.
bool isToolInterruptionStatus(String status) => const {
  'interrupted',
  'interrupt',
  'cancelled',
  'canceled',
  'cancel',
  'aborted',
  'abort',
  'stopped',
  'killed',
  'terminated',
}.contains(status.trim().toLowerCase());

bool toolWasInterrupted(Object? source) {
  if (source is! Map) return false;
  bool marked(Map fields) {
    for (final key in const [
      'interrupted',
      'cancelled',
      'canceled',
      'aborted',
      'stopped',
    ]) {
      if (fields[key] == true) return true;
    }
    for (final key in const [
      'status',
      'state',
      'outcome',
      'stopReason',
      'stop_reason',
    ]) {
      final value = fields[key];
      if (value is String && isToolInterruptionStatus(value)) return true;
    }
    return false;
  }

  if (marked(source)) return true;
  for (final key in const ['details', 'metadata']) {
    final nested = source[key];
    if (nested is Map && marked(nested)) return true;
  }
  return false;
}
