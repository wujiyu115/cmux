/// Explicit result of an agent turn, reported by a CLI hook at its terminal
/// (`done`) edge.
///
/// Kept apart from [AgentSeatAttention] and from process-disconnect state: a
/// seat reaches `done` whether the turn succeeded, was cancelled by the user,
/// or failed after automatic retries were exhausted.
enum AgentTurnOutcome { completed, cancelled, failed }

/// Maps a hook-reported result word to [AgentTurnOutcome].
///
/// Only this fixed vocabulary is understood — provider error text is never
/// forwarded by a hook and never inspected here. Returns null for unknown or
/// absent values so callers can fall back to legacy signals.
AgentTurnOutcome? parseAgentTurnOutcome(Object? raw) {
  if (raw is! String) return null;
  return switch (raw.trim().toLowerCase()) {
    'completed' ||
    'complete' ||
    'success' ||
    'succeeded' ||
    'ok' ||
    'stop' ||
    'end_turn' ||
    'length' ||
    'tooluse' ||
    'tool_use' => AgentTurnOutcome.completed,
    'cancelled' ||
    'canceled' ||
    'cancel' ||
    'aborted' ||
    'abort' ||
    'interrupted' ||
    'interrupt' => AgentTurnOutcome.cancelled,
    'failed' ||
    'failure' ||
    'error' ||
    'errored' ||
    'timeout' => AgentTurnOutcome.failed,
    _ => null,
  };
}
