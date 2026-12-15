/// What a workspace terminal pane *is*, decided once when it is created.
///
/// The launch mode stays fixed. The visible view can change independently,
/// including for an existing terminal with a manually launched agent.
enum PaneMode {
  /// An interactive shell. The user types whatever they like, agent CLIs
  /// included.
  terminal,

  /// A conversation backed by a terminal session or a native Pi RPC client.
  chat;

  /// Wire/label form (`session.list` reports this).
  String get wire => name;

  /// Parses a stored or wire value, defaulting to [terminal] so an unreadable
  /// setting can never silently start an agent.
  static PaneMode parse(Object? value) {
    if (value is PaneMode) return value;
    if (value is String && value.trim().toLowerCase() == chat.wire) {
      return chat;
    }
    return terminal;
  }
}
