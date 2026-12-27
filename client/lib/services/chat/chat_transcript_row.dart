import 'package:flutter/foundation.dart';

import 'chat_workflow.dart';

export 'chat_workflow.dart';

/// What a rendered conversation row represents.
///
/// The set is deliberately small: it is what a terminal-backed transcript can
/// recover from an agent CLI's own session store, and what both the desktop
/// pane and the phone mirror can draw without knowing the CLI.
enum ChatTranscriptRowKind {
  /// A prompt the human sent.
  user,

  /// Agent output meant for the human.
  assistant,

  /// Agent reasoning (`thinking` blocks). Collapsed by default.
  thought,

  /// One tool invocation: name plus a one-line target, expandable to detail.
  tool,

  /// Transcript-level information that is not part of the conversation
  /// (compaction boundaries, interrupted turns, …).
  notice,
}

/// One row of a terminal-backed chat transcript.
///
/// [id] is stable for the life of the underlying transcript, so a rebuild
/// re-uses its list element instead of remounting every row on each poll.
@immutable
class ChatTranscriptRow {
  const ChatTranscriptRow({
    required this.id,
    required this.kind,
    this.text = '',
    this.toolName = '',
    this.detail = '',
    bool running = false,
    bool interrupted = false,
    this.failed = false,
    this.durationMs,
    this.workflowAfter,
    this.at,
  }) : interrupted = interrupted && !failed,
       running = running && !failed && !interrupted;

  /// Durations under a second are noise in a transcript (the UI hides them),
  /// so a shorter value counts as "not known" rather than as a measurement.
  static const int minDurationMs = 1000;

  /// A usable duration in milliseconds, or null when unknown / subsecond.
  static int? normalizeDurationMs(Object? raw) {
    if (raw is! num || !raw.isFinite || raw < minDurationMs) return null;
    final value = raw.round();
    return value >= minDurationMs ? value : null;
  }

  factory ChatTranscriptRow.fromJson(Map<String, Object?> json) {
    final rawKind = json['kind'] as String? ?? '';
    final kind = ChatTranscriptRowKind.values.firstWhere(
      (value) => value.name == rawKind,
      orElse: () => ChatTranscriptRowKind.notice,
    );
    final at = json['at'];
    return ChatTranscriptRow(
      id: json['id'] as String? ?? '',
      kind: kind,
      text: json['text'] as String? ?? '',
      toolName: json['toolName'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
      running: json['running'] == true,
      failed: json['failed'] == true,
      interrupted: json['interrupted'] == true,
      durationMs: normalizeDurationMs(json['durationMs']),
      workflowAfter: ChatWorkflowState.fromJson(json['workflowAfter']),
      at: at is int
          ? DateTime.fromMillisecondsSinceEpoch(at, isUtc: true)
          : null,
    );
  }

  final String id;
  final ChatTranscriptRowKind kind;

  /// Body text: the message, the thought, or the tool detail.
  final String text;

  /// Tool name for [ChatTranscriptRowKind.tool] rows (`Bash`, `Edit`, …).
  final String toolName;

  /// One-line target shown next to [toolName] (`npm test`, `lib/main.dart`).
  final String detail;

  /// True while the tool call has no matching result yet.
  final bool running;

  /// True when the agent reported the tool call as failed (`tool_result` with
  /// `is_error`, a pi `toolResult` with `isError`, …). Sticky: once a row is
  /// known to have failed, a later update cannot make it look successful.
  final bool failed;

  /// An explicit cancellation or a tool left unfinished when its turn ended.
  final bool interrupted;

  /// How long the tool ran, when the store or the live stream told us. Only
  /// kept at [minDurationMs] or above.
  final int? durationMs;

  /// Completed subagents of an earlier turn, anchored to this transcript row.
  /// The current turn stays in [ChatControls.workflow] until it is superseded.
  final ChatWorkflowState? workflowAfter;

  final DateTime? at;

  bool get isEmpty =>
      text.trim().isEmpty && toolName.trim().isEmpty && detail.trim().isEmpty;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'text': text,
    if (toolName.isNotEmpty) 'toolName': toolName,
    if (detail.isNotEmpty) 'detail': detail,
    if (running) 'running': true,
    if (failed) 'failed': true,
    if (interrupted) 'interrupted': true,
    if (normalizeDurationMs(durationMs) case final value?) 'durationMs': value,
    if (workflowAfter case final workflow?) 'workflowAfter': workflow.toJson(),
    if (at != null) 'at': at!.millisecondsSinceEpoch,
  };

  /// [failed] can only ever be turned on and [durationMs] keeps an earlier
  /// measurement when the update does not carry a usable one, so a late
  /// rewrite of the same row never erases a known failure or timing.
  ChatTranscriptRow copyWith({
    String? text,
    String? detail,
    bool? running,
    bool? failed,
    bool? interrupted,
    int? durationMs,
    ChatWorkflowState? workflowAfter,
    bool clearWorkflowAfter = false,
    DateTime? at,
  }) => ChatTranscriptRow(
    id: id,
    kind: kind,
    text: text ?? this.text,
    toolName: toolName,
    detail: detail ?? this.detail,
    running: running ?? this.running,
    failed: this.failed || (failed ?? false),
    interrupted: this.interrupted || (interrupted ?? false),
    durationMs: normalizeDurationMs(durationMs) ?? this.durationMs,
    workflowAfter: clearWorkflowAfter
        ? null
        : workflowAfter ?? this.workflowAfter,
    at: at ?? this.at,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatTranscriptRow &&
          other.id == id &&
          other.kind == kind &&
          other.text == text &&
          other.toolName == toolName &&
          other.detail == detail &&
          other.running == running &&
          other.failed == failed &&
          other.interrupted == interrupted &&
          other.durationMs == durationMs &&
          other.workflowAfter == workflowAfter &&
          other.at == at;

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    text,
    toolName,
    detail,
    running,
    failed,
    interrupted,
    durationMs,
    workflowAfter,
    at,
  );

  @override
  String toString() => 'ChatTranscriptRow(${kind.name}, $id)';
}

/// Why a pane has no transcript to show.
enum ChatTranscriptUnavailable {
  /// The pane has no cwd yet (no session started).
  noDirectory,

  /// None of the installed CLIs wrote a session for this panes's cwd.
  noSessionFile,

  /// A session was found, but its store format has no parser yet.
  unsupportedFamily,

  /// The transcript exists but could not be read.
  readFailed,
}

/// Immutable snapshot handed to the UI and, unchanged, to the paired phone.
@immutable
class ChatTranscriptSnapshot {
  const ChatTranscriptSnapshot({
    this.rows = const [],
    this.unavailable,
    this.sessionId,
    this.family,
    this.busy = false,
    this.borrowed = false,
    this.controls,
  });

  final List<ChatTranscriptRow> rows;
  final ChatTranscriptUnavailable? unavailable;

  /// CLI session id backing this transcript, when one was resolved.
  final String? sessionId;

  /// Store family that produced [rows] (`claude`, `qoder`, …).
  final String? family;

  /// True while the newest turn has no closing boundary yet.
  final bool busy;

  /// The session was not started by this pane's PTY — it was adopted only
  /// because its file is still being written (a `--resume`d session looks the
  /// same). Worth saying out loud: a prompt here may not reach this agent.
  final bool borrowed;

  /// Present only for structured sessions. The phone uses the same choices.
  final ChatControls? controls;

  bool get isEmpty => rows.isEmpty;

  bool get isAvailable => unavailable == null;

  Map<String, Object?> toJson({bool includeRows = true}) => {
    if (includeRows) 'rows': [for (final row in rows) row.toJson()],
    if (unavailable != null) 'unavailable': unavailable!.name,
    if (sessionId != null) 'sessionId': sessionId,
    if (family != null) 'family': family,
    if (busy) 'busy': true,
    if (borrowed) 'borrowed': true,
    if (controls != null) 'controls': controls!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatTranscriptSnapshot &&
          other.unavailable == unavailable &&
          other.sessionId == sessionId &&
          other.family == family &&
          other.busy == busy &&
          other.controls == controls &&
          other.borrowed == borrowed &&
          listEquals(other.rows, rows);

  @override
  int get hashCode => Object.hash(
    unavailable,
    sessionId,
    family,
    busy,
    borrowed,
    controls,
    Object.hashAll(rows),
  );
}

@immutable
class ChatControls {
  const ChatControls({
    this.efforts = const [],
    this.effort,
    this.totalTokens,
    this.contextPercent,
    this.files = false,
    this.images = false,
    this.ready = false,
    this.failed = false,
    this.remote = false,
    this.model,
    this.models = const [],
    this.commands = const [],
    this.dialog,
    this.error,
    this.workflow,
    this.turnOutcome,
    this.sideTicket,
    this.outbox = const [],
    this.outboxRevision = 0,
    this.outboxPaused = false,
    this.outboxSending = false,
    this.outboxSupported = false,
    this.piPhase,
    this.pendingSteers = 0,
    this.pendingFollowUps = 0,
  });

  final List<String> efforts;
  final String? effort;
  final int? totalTokens, contextPercent;
  final bool files;
  final bool images;
  final bool ready;
  final bool failed;
  final bool remote;
  final String? model;
  final List<String> models;
  final List<String> commands;
  final Map<String, Object?>? dialog;
  final String? error;

  /// Delegated subagent tasks of the current turn (Claude only). Bounded:
  /// counts, phase per task and a short summary — never the raw stream.
  final ChatWorkflowState? workflow;

  /// Native Pi recovery activity while busy. Not a request for permission.
  final String? piPhase;
  final String? turnOutcome;
  final String? sideTicket;
  final List<String> outbox;
  final int outboxRevision;
  final bool outboxPaused, outboxSending, outboxSupported;
  final int pendingSteers, pendingFollowUps;

  factory ChatControls.fromJson(Map<String, Object?> data) => ChatControls(
    efforts:
        (data['efforts'] as List?)?.whereType<String>().toList() ?? const [],
    effort: data['effort'] as String?,
    totalTokens: data['totalTokens'] as int?,
    contextPercent: data['contextPercent'] as int?,
    files: data['files'] == true,
    images: data['images'] == true,
    ready: data['ready'] == true,
    failed: data['failed'] == true,
    remote: data['remote'] == true,
    model: data['model'] as String?,
    models: (data['models'] as List?)?.whereType<String>().toList() ?? const [],
    commands:
        (data['commands'] as List?)?.whereType<String>().toList() ?? const [],
    dialog: (data['dialog'] as Map?)?.cast<String, Object?>(),
    error: data['error'] as String?,
    workflow: ChatWorkflowState.fromJson(data['workflow']),
    turnOutcome: data['turnOutcome'] as String?,
    sideTicket: data['sideTicket'] as String?,
    outbox:
        (data['outbox'] as List?)?.whereType<String>().toList(
          growable: false,
        ) ??
        const [],
    outboxRevision: data['outboxRevision'] as int? ?? 0,
    outboxPaused: data['outboxPaused'] == true,
    outboxSending: data['outboxSending'] == true,
    outboxSupported: data['outboxRevision'] is int,
    piPhase: data['piPhase'] as String?,
    pendingSteers: ((data['pendingSteers'] as num?)?.toInt() ?? 0).clamp(0, 16),
    pendingFollowUps: ((data['pendingFollowUps'] as num?)?.toInt() ?? 0).clamp(
      0,
      16,
    ),
  );

  Map<String, Object?> toJson() => {
    'efforts': efforts,
    'effort': effort,
    'totalTokens': totalTokens,
    'contextPercent': contextPercent,
    'files': files,
    'images': images,
    'ready': ready,
    'failed': failed,
    if (remote) 'remote': true,
    'model': model,
    'models': models,
    'commands': commands,
    'dialog': dialog,
    'error': error,
    if (workflow case final state?) 'workflow': state.toJson(),
    if (turnOutcome != null) 'turnOutcome': turnOutcome,
    if (sideTicket != null) 'sideTicket': sideTicket,
    if (outboxSupported) 'outboxRevision': outboxRevision,
    if (outbox.isNotEmpty) 'outbox': outbox,
    if (outboxPaused) 'outboxPaused': true,
    if (outboxSending) 'outboxSending': true,
    if (piPhase != null) 'piPhase': piPhase,
    if (pendingSteers > 0) 'pendingSteers': pendingSteers,
    if (pendingFollowUps > 0) 'pendingFollowUps': pendingFollowUps,
  };
}
