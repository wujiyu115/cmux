import '../../../models/runtime_target.dart';
import '../../io/filesystem.dart';
import '../../storage/runtime_context.dart';
import 'agent_cli_session_adapter.dart';
import 'agent_cli_sessions.dart';

/// Scans the installed agent CLIs' session stores on a runtime target for
/// sessions bound to one directory, and hands out their resume commands.
class AgentCliSessionService {
  AgentCliSessionService({
    required Future<RuntimeContext> Function(RuntimeTarget target)
    resolveContext,
    List<AgentCliSessionAdapter>? adapters,
    this.profileScope = '',
    Duration timeout = const Duration(seconds: 3),
    Duration batchedTimeout = const Duration(seconds: 20),
  }) : _resolveContext = resolveContext,
       _adapters = adapters ?? defaultAgentCliSessionAdapters(),
       _timeout = timeout,
       _batchedTimeout = batchedTimeout;

  final Future<RuntimeContext> Function(RuntimeTarget target) _resolveContext;
  final List<AgentCliSessionAdapter> _adapters;
  final Duration _timeout;
  final String profileScope;

  /// Preserve the default index namespace unless the local Pi store changed.
  /// A mixed default scan must also stay separate from a Pi-only profile.
  String historyScope(RuntimeTarget target) {
    if (profileScope.isNotEmpty || target.kind != RuntimeKind.local) {
      return profileScope;
    }
    final root = _adapters
        .whereType<PiAgentCliSessionAdapter>()
        .firstOrNull
        ?.configRoot;
    return root == null || root.isEmpty
        ? ''
        : 'default:PI_CODING_AGENT_DIR=$root';
  }

  /// Budget for spawn-per-op backends (WSL): every filesystem call pays a
  /// `wsl.exe` process spend that alone can run seconds on a loaded machine,
  /// so the local [timeout] would cut off every scan.
  final Duration _batchedTimeout;

  static List<AgentCliSessionAdapter> defaultAgentCliSessionAdapters({
    Map<String, String> environment = const {},
  }) => [
    const ClaudeStyleAgentCliSessionAdapter(
      family: AgentCliFamily.claude,
      homeDotDir: '.claude',
    ),
    const ClaudeStyleAgentCliSessionAdapter(
      family: AgentCliFamily.qoder,
      homeDotDir: '.qoder',
    ),
    const OhMyPiAgentCliSessionAdapter(),
    PiAgentCliSessionAdapter(
      configRoot: environment['PI_CODING_AGENT_DIR']?.trim(),
    ),
    const CodexAgentCliSessionAdapter(),
    const OpencodeAgentCliSessionAdapter(),
  ];

  /// Named local profiles must never fall through to the default stores.
  AgentCliSessionService forProfile(Map<String, String>? environment) {
    if (environment == null) return this;
    return AgentCliSessionService(
      profileScope: [
        for (final key in const [
          'CODEX_HOME',
          'CLAUDE_CONFIG_DIR',
          'PI_CODING_AGENT_DIR',
        ])
          if (environment[key] case final root?) '$key=$root',
      ].join('\n'),
      resolveContext: (target) {
        if (target.kind != RuntimeKind.local) throw StateError('Local profile');
        return _resolveContext(target);
      },
      adapters: [
        if (environment['CODEX_HOME'] case final root?)
          CodexAgentCliSessionAdapter(configRoot: root),
        if (environment['CLAUDE_CONFIG_DIR'] case final root?)
          ClaudeStyleAgentCliSessionAdapter(
            family: AgentCliFamily.claude,
            homeDotDir: '.claude',
            configRoot: root,
          ),
        if (environment['PI_CODING_AGENT_DIR'] case final root?)
          PiAgentCliSessionAdapter(configRoot: root),
      ],
      timeout: _timeout,
      batchedTimeout: _batchedTimeout,
    );
  }

  /// Sessions across all families for [directory], newest first. Adapters run
  /// in parallel; a failing or slow adapter contributes nothing rather than
  /// failing the scan.
  Future<List<AgentCliSessionRecord>> listSessions({
    required RuntimeTarget target,
    required String directory,
    AgentCliFamily? family,
  }) async {
    final dir = directory.trim();
    if (dir.isEmpty) return const [];
    final RuntimeContext context;
    try {
      context = await _resolveContext(target);
    } on Object {
      return const [];
    }

    return _list(
      AgentCliSessionQuery(context: context, directory: dir),
      family: family,
    );
  }

  /// Each dialog owns its scan. Limit concurrent filesystem work to one
  /// directory's adapters and let the caller display each batch as it arrives.
  Stream<
    ({String directory, List<AgentCliSessionRecord> records, bool partial})
  >
  scanHistory(
    RuntimeTarget target,
    Iterable<String> directories,
    bool Function() cancelled, {
    bool indexing = false,
  }) async* {
    if (cancelled()) return;
    final context = await _resolveContext(target).timeout(_batchedTimeout);
    final shared = <String, Future<List<AgentCliSessionHead>>>{};
    for (final directory in directories) {
      if (cancelled()) return;
      var partial = false;
      final records = await _list(
        AgentCliSessionQuery(
          context: context,
          directory: directory,
          sharedHeads: shared,
          indexing: indexing,
          cancelled: cancelled,
        ),
        onFailure: () => partial = true,
      );
      if (cancelled()) return;
      yield (directory: directory, records: records, partial: partial);
    }
  }

  Future<List<AgentCliSessionRecord>> _list(
    AgentCliSessionQuery query, {
    AgentCliFamily? family,
    void Function()? onFailure,
  }) async {
    final timeout = query.indexing
        ? const Duration(minutes: 2)
        : query.context.filesystem is FsBatchOps
        ? _batchedTimeout
        : _timeout;
    final adapters = _adapters.where(
      (a) => family == null || a.family == family,
    );
    final results = await Future.wait(
      adapters.map((adapter) => _safeList(adapter, query, timeout, onFailure)),
    );
    final records = [for (final result in results) ...result];
    records.sort(_newestFirst);
    return records;
  }

  /// The runtime context [target] resolves to — the same filesystem the
  /// adapters scan. Callers that must read a store file (rather than just list
  /// it) use this instead of resolving a second context.
  Future<RuntimeContext> resolveContextFor(RuntimeTarget target) =>
      _resolveContext(target);

  /// Shell command that resumes [record] in a pane.
  String resumeCommandFor(AgentCliSessionRecord record) =>
      record.family.resumeCommand(record.sessionId);

  Future<List<AgentCliSessionRecord>> _safeList(
    AgentCliSessionAdapter adapter,
    AgentCliSessionQuery query,
    Duration timeout,
    void Function()? onFailure,
  ) async {
    try {
      return await adapter.listSessions(query).timeout(timeout);
    } on Object {
      onFailure?.call();
      return const [];
    }
  }

  int _newestFirst(AgentCliSessionRecord a, AgentCliSessionRecord b) {
    final at = a.updatedAt;
    final bt = b.updatedAt;
    if (at != null && bt != null) return bt.compareTo(at);
    if (at != null) return -1;
    if (bt != null) return 1;
    return 0;
  }
}
