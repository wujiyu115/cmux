/// Agent CLI families with a session store on the runtime target that a
/// terminal pane can resume.
enum AgentCliFamily {
  claude,
  qoder,
  codex,
  opencode,
  ohMyPi,
  pi;

  /// Recognize a direct CLI launch. Leave wrappers and aliases unfiltered.
  static AgentCliFamily? fromCommand(String command) {
    final match = RegExp(
      r'''^(?:"([^"]+)"|'([^']+)'|(\S+))''',
    ).firstMatch(command.trim());
    if (match == null) return null;
    final executable = (match[1] ?? match[2] ?? match[3]!)
        .split(RegExp(r'[/\\]'))
        .last
        .toLowerCase()
        .replaceFirst(RegExp(r'\.(exe|cmd|bat|ps1)$'), '');
    return switch (executable) {
      'claude' => claude,
      'qodercli' || 'qoder' => qoder,
      'codex' => codex,
      'opencode' => opencode,
      'omp' || 'oh-my-pi' => ohMyPi,
      'pi' => pi,
      _ => null,
    };
  }

  /// Shell command that resumes [sessionId] in a pane running this family's
  /// CLI.
  String resumeCommand(String sessionId) => switch (this) {
    AgentCliFamily.claude => 'claude --resume $sessionId',
    AgentCliFamily.qoder => 'qodercli --resume $sessionId',
    AgentCliFamily.codex => 'codex resume $sessionId',
    AgentCliFamily.opencode => 'opencode --session $sessionId',
    AgentCliFamily.ohMyPi => 'omp --resume $sessionId',
    // `--resume` is a bare picker in pi; an exact session is `--session-id`.
    AgentCliFamily.pi => 'pi --session-id $sessionId',
  };
}

/// One resumable CLI session found on a runtime target.
class AgentCliSessionRecord {
  const AgentCliSessionRecord({
    required this.family,
    required this.sessionId,
    this.title,
    this.createdAt,
    this.updatedAt,
    this.filePath,
  });

  final AgentCliFamily family;
  final String sessionId;
  final String? title;

  /// When the CLI created this session, when the store records it (the pi
  /// families embed it in the filename, Claude-style stores stamp their first
  /// record). Null when the store does not say.
  ///
  /// This is the mark that a session belongs to *this* pane: a pane can only
  /// own a session started after its PTY. [updatedAt] cannot answer that — a
  /// session another window is still writing keeps a fresh mtime forever.
  final DateTime? createdAt;

  final DateTime? updatedAt;

  /// Absolute path of the store file holding this session, on the runtime
  /// target's own filesystem. Null when the adapter could not name it (e.g. an
  /// opencode session whose messages live in a sibling directory).
  final String? filePath;

  /// Session metadata is read from disk. Never interpolate shell syntax.
  bool get canResume =>
      RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]*$').hasMatch(sessionId);

  bool matches(String query) => [
    title ?? '',
    sessionId,
    family.name,
  ].join(' ').toLowerCase().contains(query.trim().toLowerCase());
}

/// Claude/Qoder project-directory rule: every non-alphanumeric char of the
/// cwd becomes `-` (`D:\git\mo_token` → `D--git-mo-token`).
String mungeDirectory(String cwd) =>
    cwd.trim().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '-');

/// Extracts the POSIX directory named by a raw OSC 7 payload
/// (`file://host/path`), or null when it is empty, unparseable, or a
/// drive-letter Windows path.
///
/// Unlike `TerminalSessionLinkProviders.parseOsc7Cwd` this never rewrites the
/// path through Windows `toFilePath` semantics, so WSL/SSH panes keep their
/// real `/home/…` form on a Windows host.
String? posixDirectoryFromOsc7(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'file') return null;
  final segments = uri.pathSegments;
  final path = '/${segments.join('/')}';
  if (path == '/' || path == '//') return null;
  // A local Windows pane reports `file:///D:/git/x`; that is not a POSIX
  // directory — let the caller fall back to its Windows-native cwd.
  if (RegExp(r'^/[A-Za-z]:([/$])').hasMatch(path)) return null;
  return path;
}

/// Windows stores vary drive-letter case and separators. POSIX directories
/// differing only in case can belong to separate workspaces.
bool sameCliDirectory(String a, String b) {
  String normalize(String value) {
    final path = value.trim();
    if (path.startsWith('/') && !path.startsWith('//')) {
      return path == '/' ? path : path.replaceAll(RegExp(r'/+$'), '');
    }
    return path
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'/+$'), '')
        .toLowerCase();
  }

  final na = normalize(a);
  return na.isNotEmpty && na == normalize(b);
}
