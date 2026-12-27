import 'dart:async';
import 'dart:typed_data';

import '../../models/pane_mode.dart';
import '../terminal/terminal_session.dart';
import 'pairing_frames.dart';
import '../chat/chat_transcript_row.dart';
import 'pairing_git_view.dart';
import 'pairing_upload_receiver.dart';
import 'pairing_upload_target.dart';
import 'pairing_workspace_index.dart';
import 'pairing_chat_delta.dart';
import 'session_catalog.dart';
import 'terminal_mode_resync.dart';
import 'upload_limits.dart';

/// Encoded application frame, ready to be E2EE-boxed and put on the socket.
typedef PairingFrameSender = void Function(Uint8List frame);

/// One live mirror subscription owned by a connection: the resolved session plus
/// the tee listener and its ~5ms output-coalescing batch.
class _Subscription {
  _Subscription(this.sub, this.catalogId, this.session);

  final int sub;
  final String catalogId;
  final TerminalSession session;
  StreamSubscription<Uint8List>? listener;
  final _batch = BytesBuilder(copy: false);
  int? batchSeqEnd;
  Timer? flushTimer;

  /// Paths last advertised by `git.changes` on this subscription, mapped to
  /// whether git considers them untracked.
  ///
  /// This is the authorization list for `git.diff`: the phone may only ask for a
  /// diff of a path the host itself just offered. Without it, `git.diff` would
  /// accept any relative path and turn a paired phone into an arbitrary-file
  /// reader (`../../.ssh/id_rsa` is a valid argument to `git diff --no-index`).
  /// Per-subscription rather than per-connection so leaving a mirror drops its
  /// list with it.
  var gitFiles = const <String, bool>{};
  int previewVersion = 0;
  ({List<String> parts, String original, String scope})? preview;
  bool saving = false;

  // Stable identity for a reviewed batch, never taken from the wire. Even a
  // new subscription to the same pane receives a different callback.
  bool Function()? workbenchActive;
}

/// The pane identity comes exclusively from this connection's subscription.
typedef PairingWorkbenchCall = Future<Map<String, Object?>> Function(
  String paneId,
  String action,
  Map<String, Object?> arguments,
  bool Function() active,
);

/// A chat action on a subscribed pane, including an optional dialog ID.
typedef PairingChatAction = FutureOr<bool> Function(
  String paneId,
  String action,
  String value,
  String? requestId,
);

typedef PairingChatTranscriptProvider = ChatTranscriptSnapshot? Function(
  String paneId,
);

/// Current view advertised to the phone, independent of the launch mode.
typedef PairingPaneModeProvider = PaneMode Function(String paneId);

/// Host-wide defaults for panes a paired phone may read, and change.
///
/// These live on the desktop — they decide what the *desktop* creates next —
/// so a phone can only see or set them through the connection. Reading is a
/// plain map so the wire stays additive: an older phone ignores keys it does
/// not know, and a newer one can tell an unknown key from an absent one.
typedef PairingPaneDefaultsReader = Map<String, Object?> Function();

/// Applies [patch] (`mode`, `chatAgentCommand`) and returns the stored values,
/// so the caller renders what the host kept rather than what it sent.
typedef PairingPaneDefaultsApplier = Future<Map<String, Object?>> Function({
  required PaneMode mode,
  required String? chatAgentCommand,
});

/// Per-connection JSON-RPC + terminal I/O dispatcher (runs *inside* the E2EE
/// channel, after auth). Owns this connection's subscription book; [dispose]
/// tears every listener down so a dropped socket leaks nothing.
///
/// Requests: `session.list`, `terminal.subscribe|unsubscribe|resize`,
/// `git.changes`, `git.diff`, `upload.begin|commit|abort`, `ping`. Binary
/// [InputFrame]s carry
/// `terminal.input`; binary [UploadFrame]s carry media chunks (`_onUploadChunk`
/// acks each accepted one). Output is pushed as batched binary frames with a
/// monotonic `seq`, preceded on subscribe by one snapshot.
class PairingRpcHandler {
  PairingRpcHandler({
    required SessionCatalog catalog,
    required PairingFrameSender send,
    required PairingUploadOpener uploadOpener,
    UploadCheckpoints? checkpoints,
    String? deviceId,
    Duration batchWindow = const Duration(milliseconds: 5),
    PairingWorkspaceIndexProvider? workspaceIndex,
    PairingSessionActivator? activator,
    PairingDirBrowser? dirBrowser,
    PairingWorkspaceCreator? workspaceCreator,
    PairingGroupCreator? groupCreator,
    PairingWorkspaceDeleter? workspaceDeleter,
    PairingPaneCloser? paneCloser,
    PairingGroupIndexProvider? groupIndex,
    PairingTargetIndexProvider? targetIndex,
    PairingGitChangesProvider? gitChanges,
    PairingGitDiffProvider? gitDiff,
    PairingChatTranscriptProvider? chatTranscript,
    PairingChatAction? chatAction,
    PairingWorkbenchCall? workbench,
    PairingPaneModeProvider? paneMode,
    PairingPaneDefaultsReader? paneDefaults,
    PairingPaneDefaultsApplier? applyPaneDefaults,
    Duration activateTimeout = const Duration(seconds: 8),
    Duration activatePollInterval = const Duration(milliseconds: 40),
    PairingUploadCaps uploadCaps = const PairingUploadCaps(),
    int uploadChunkSize = uploadWireChunkSize,
    // Injection point for tests: production always builds the receiver from the
    // opener below. A fake here lets a test assert the handler's calls into it.
    PairingUploadReceiver? uploadReceiver,
  }) : _catalog = catalog,
       _send = send,
       _batchWindow = batchWindow,
       _workspaceIndex = workspaceIndex,
       _activator = activator,
       _dirBrowser = dirBrowser,
       _workspaceCreator = workspaceCreator,
       _groupCreator = groupCreator,
       _workspaceDeleter = workspaceDeleter,
       _paneCloser = paneCloser,
       _groupIndex = groupIndex,
       _targetIndex = targetIndex,
       _gitChanges = gitChanges,
       _gitDiff = gitDiff,
       _chatTranscript = chatTranscript,
       _chatAction = chatAction,
       _workbench = workbench,
       _paneMode = paneMode,
       _paneDefaults = paneDefaults,
       _applyPaneDefaults = applyPaneDefaults,
       _activateTimeout = activateTimeout,
       _activatePollInterval = activatePollInterval {
    // Built in the body, not the initializer list: the receiver's ack callback
    // is a method on this handler, so `this` has to exist first.
    _uploads =
        uploadReceiver ??
        PairingUploadReceiver(
          openTarget: uploadOpener,
          checkpoints: checkpoints,
          deviceId: deviceId,
          onAck: _sendUploadAck,
          caps: uploadCaps,
          chunkSize: uploadChunkSize,
        );
  }

  final SessionCatalog _catalog;
  final PairingFrameSender _send;
  final Duration _batchWindow;
  final PairingWorkspaceIndexProvider? _workspaceIndex;
  final PairingSessionActivator? _activator;
  final PairingDirBrowser? _dirBrowser;
  final PairingWorkspaceCreator? _workspaceCreator;
  final PairingGroupCreator? _groupCreator;
  final PairingWorkspaceDeleter? _workspaceDeleter;
  final PairingPaneCloser? _paneCloser;
  final PairingGroupIndexProvider? _groupIndex;
  final PairingTargetIndexProvider? _targetIndex;
  final PairingGitChangesProvider? _gitChanges;
  final PairingGitDiffProvider? _gitDiff;
  final PairingChatTranscriptProvider? _chatTranscript;
  final PairingChatAction? _chatAction;
  final PairingWorkbenchCall? _workbench;
  final PairingPaneModeProvider? _paneMode;
  final PairingPaneDefaultsReader? _paneDefaults;
  final PairingPaneDefaultsApplier? _applyPaneDefaults;
  final Duration _activateTimeout;
  final Duration _activatePollInterval;
  late final PairingUploadReceiver _uploads;

  final _subs = <int, _Subscription>{};
  var _nextSub = 1;
  var _disposed = false;

  void handle(PairingFrame frame) {
    if (_disposed) return;
    switch (frame) {
      case JsonFrame(:final data):
        _handleJson(data);
      case InputFrame(:final sub, :final bytes):
        final subscription = _subs[sub];
        if (subscription == null) return;
        final entry = _catalog.resolve(subscription.catalogId);
        if (entry == null || entry.session != subscription.session) return;
        if (_modeFor(entry.ref.paneId) == PaneMode.chat &&
            _chatTranscriptFor(entry.ref.paneId)?.controls != null) {
          return;
        }
        subscription.session.writeRemoteInput(bytes);
      case OutputFrame():
      case SnapshotFrame():
        // Host never receives output/snapshot frames — ignore defensively.
        break;
      case UploadFrame(:final transferId, :final chunkIndex, :final bytes):
        _onUploadChunk(transferId, chunkIndex, bytes);
    }
  }

  void _handleJson(Map<String, Object?> data) {
    final id = data['id'];
    final method = data['method'];
    if (method is! String) return;
    final params = data['params'] is Map
        ? (data['params'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    switch (method) {
      case 'session.list':
        _replyResult(id, {'sessions': _sessionList()});
      case 'workspace.list':
        _workspaceList(id);
      case 'fs.browse':
        _browseDir(id, params);
      case 'workspace.create':
        _createWorkspace(id, params);
      case 'group.create':
        _createGroup(id, params);
      case 'workspace.delete':
        // Async like workspace.create: the deleter awaits disk + sessions.
        unawaited(_deleteWorkspace(id, params));
      case 'terminal.close':
        unawaited(_closeTerminal(id, params));
      case 'session.activate':
        _activate(id, params);
      case 'session.launch':
        final launch = params['launch'];
        if (launch is! String ||
            !isPairingLaunch(launch) ||
            _workbench == null) {
          _replyError(id, 'session.launch unsupported');
          return;
        }
        unawaited(_activate(id, params, launch: launch));
      case 'workbench.call':
        unawaited(_workbenchCall(id, params));
      case 'terminal.subscribe':
        _subscribe(id, params);
      case 'chat.read':
        _chatRead(id, params);
      case 'chat.action':
        unawaited(_handleChatAction(id, params));
      case 'terminal.unsubscribe':
        _unsubscribe(params);
        _replyResult(id, const {'ok': true});
      case 'terminal.resize':
        _resize(params);
        _replyResult(id, const {'ok': true});
      case 'git.changes':
        unawaited(_gitChangesFor(id, params));
      case 'git.diff':
        unawaited(_gitDiffFor(id, params));
      case 'upload.begin':
        // `_handleJson` is sync; begin awaits opening the destination.
        unawaited(_uploadBegin(id, params));
      case 'upload.commit':
        // `_handleJson` is sync; the commit awaits the final flush and rename.
        unawaited(_uploadCommit(id, params));
      case 'upload.pause':
        unawaited(_uploadPause(id, params));
      case 'upload.abort':
        _uploadAbort(id, params);
      case 'ping':
        _replyResult(id, const {'pong': true});
      case 'settings.paneDefaults.get':
        _paneDefaultsGet(id);
      case 'settings.paneDefaults.set':
        // Applying is persisted on the host, so it never completes inline.
        unawaited(_paneDefaultsSet(id, params));
      default:
        _replyError(id, 'unknown method: $method');
    }
  }

  List<Map<String, Object?>> _sessionList() => [
    for (final entry in _catalog.list())
      {
        'catalogId': entry.ref.catalogId,
        'title': entry.ref.title,
        'subtitle': entry.ref.subtitle,
        'cols': entry.session.viewWidth,
        'rows': entry.session.viewHeight,
        // The desktop decides whether a pane is a terminal or a conversation;
        // the phone only renders what it is told.
        'mode': _modeFor(entry.ref.paneId).wire,
      },
  ];

  ChatTranscriptSnapshot? _chatTranscriptFor(String paneId) =>
      _chatTranscript?.call(paneId);

  PaneMode _modeFor(String paneId) =>
      _paneMode?.call(paneId) ?? PaneMode.terminal;

  /// What a pane the desktop creates next will be, and the command a
  /// conversation pane runs. Read by the phone's settings screen.
  void _paneDefaultsGet(Object? id) {
    final reader = _paneDefaults;
    if (reader == null) {
      _replyError(id, 'unknown method: settings.paneDefaults.get');
      return;
    }
    _replyResult(id, reader());
  }

  /// Sets the defaults for panes the *desktop* creates from now on. Existing
  /// panes keep the mode they were created in — the phone can change what is
  /// next, never what is already on screen.
  Future<void> _paneDefaultsSet(Object? id, Map<String, Object?> params) async {
    final apply = _applyPaneDefaults;
    if (apply == null) {
      _replyError(id, 'unknown method: settings.paneDefaults.set');
      return;
    }
    final mode = params['mode'];
    if (mode is! String) {
      _replyError(id, 'settings.paneDefaults.set requires mode');
      return;
    }
    final command = params['chatAgentCommand'];
    try {
      final applied = await apply(
        mode: PaneMode.parse(mode),
        chatAgentCommand: command is String ? command : null,
      );
      _replyResult(id, applied);
    } on Object catch (error) {
      _replyError(id, 'settings.paneDefaults.set failed: $error');
    }
  }

  /// Resolve against the caller's active mirror before dispatching a request.
  Future<void> _handleChatAction(
    Object? id,
    Map<String, Object?> params,
  ) async {
    final sub = _subs[params['sub']];
    final entry = sub == null ? null : _catalog.resolve(sub.catalogId);
    final action = params['action'];
    final value = params['value'];
    final requestId = params['requestId'];
    if (_chatAction == null ||
        entry == null ||
        sub == null ||
        entry.session != sub.session ||
        _modeFor(entry.ref.paneId) != PaneMode.chat ||
        action is! String ||
        value is! String ||
        (requestId != null && requestId is! String)) {
      _replyError(id, 'chat.action rejected');
      return;
    }
    bool accepted;
    try {
      final result = _chatAction(
        entry.ref.paneId,
        action,
        value,
        requestId as String?,
      );
      accepted = result is bool ? result : await result;
    } on Object {
      accepted = false;
    }
    if (_disposed) return;
    if (!accepted ||
        !identical(_subs[sub.sub], sub) ||
        !identical(_catalog.resolve(sub.catalogId)?.session, sub.session) ||
        _modeFor(entry.ref.paneId) != PaneMode.chat) {
      _replyError(id, 'chat.action rejected');
      return;
    }
    _replyResult(id, const {'ok': true});
  }

  bool Function() _workbenchGuard(_Subscription sub) =>
      () =>
          !_disposed &&
          identical(_subs[sub.sub], sub) &&
          identical(_catalog.resolve(sub.catalogId)?.session, sub.session);

  Future<void> _workbenchCall(Object? id, Map<String, Object?> params) async {
    final call = _workbench;
    final sub = _subs[params['sub']];
    final entry = sub == null ? null : _catalog.resolve(sub.catalogId);
    final action = params['action'];
    if (call == null ||
        sub == null ||
        entry == null ||
        sub.session != entry.session ||
        action is! String) {
      _replyError(id, 'workbench.call unavailable');
      return;
    }
    final active = sub.workbenchActive ??= _workbenchGuard(sub);
    final save = action == 'save';
    if ((save || action == 'files') && sub.saving) {
      _replyError(id, 'file busy');
      return;
    }
    final version = action == 'files'
        ? ++sub.previewVersion
        : sub.previewVersion;
    if (save) sub.saving = true;
    try {
      if (action == 'files') sub.preview = null;
      final preview = sub.preview;
      if (save && (preview == null || params['version'] != version)) {
        throw StateError('stale file');
      }
      final result = await call(
        entry.ref.paneId,
        action,
        save
            ? {
                'parts': preview!.parts,
                'original': preview.original,
                'scope': preview.scope,
                'text': params['text'],
              }
            : params,
        active,
      );
      if (_disposed) return;
      if (result['catalogId'] case final String next) {
        final opened = await _awaitCatalog(next);
        if (opened == null || opened.ref.workspaceId != entry.ref.workspaceId) {
          throw StateError('missing');
        }
      }
      if (!active()) throw StateError('stale');
      if (action == 'files' &&
          result['text'] is String &&
          result['scope'] is String) {
        if (sub.previewVersion != version) throw StateError('stale preview');
        sub.preview = (
          parts: List<String>.from(params['parts'] as List),
          original: result['text'] as String,
          scope: result['scope'] as String,
        );
        _replyResult(id, {'text': result['text'], 'version': version});
      } else {
        if (save) sub.preview = null;
        _replyResult(id, result);
      }
    } on Object {
      if (!_disposed) _replyError(id, 'workbench.call rejected');
    } finally {
      if (save) sub.saving = false;
    }
  }

  // One base per connection. Release it on unsubscribe, pane loss or teardown.
  ChatTranscriptSnapshot? _lastChat;
  String? _lastChatId;
  int _chatRevision = 0;

  void _chatRead(Object? id, Map<String, Object?> params) {
    final catalogId = params['catalogId'];
    if (catalogId is! String || catalogId.isEmpty) {
      _replyError(id, 'chat.read requires catalogId');
      return;
    }
    final entry = _catalog.resolve(catalogId);
    if (entry == null) {
      if (_lastChatId == catalogId) _lastChat = null;
      _replyError(id, 'chat.read: unknown session');
      return;
    }
    final snapshot = _chatTranscriptFor(entry.ref.paneId);
    final base =
        _lastChatId == catalogId && params['ifRevision'] == _chatRevision
        ? _lastChat
        : null;
    final unchanged = snapshot != null && identical(base, snapshot);
    final delta =
        !unchanged && snapshot != null && base != null && params['delta'] == 1
        ? PairingChatDelta.encode(base, snapshot, _chatRevision)
        : null;
    if (delta != null &&
        params['outboxRef'] == true &&
        snapshot?.controls?.outbox.isNotEmpty == true &&
        identical(snapshot?.controls?.outbox, base?.controls?.outbox) &&
        snapshot?.controls?.outboxRevision == base?.controls?.outboxRevision) {
      (delta['controls'] as Map).remove('outbox');
      delta['outboxRef'] = true;
    }
    if (!unchanged) {
      _lastChatId = catalogId;
      _lastChat = snapshot;
      _chatRevision++;
    }
    _replyResult(id, {
      'mode': _modeFor(entry.ref.paneId).wire,
      if (_chatAction != null) 'actions': true,
      if (_workbench != null) ...{'workbench': true, 'composer': true},
      if (snapshot != null) 'revision': _chatRevision,
      if (unchanged)
        'unchanged': true
      else if (delta != null)
        'delta': delta
      else if (snapshot != null)
        'transcript': snapshot.toJson(),
    });
  }

  /// Full workspace tree: every workspace from disk with its live terminal panes
  /// merged in from the [SessionCatalog]. Workspaces with nothing running are
  /// still listed — the phone can open a terminal in them via `session.activate`.
  Future<void> _workspaceList(Object? id) async {
    final provider = _workspaceIndex;
    if (provider == null) {
      _replyError(id, 'workspace.list unsupported');
      return;
    }
    List<PairingWorkspaceInfo> workspaces;
    List<PairingGroupInfo> groups;
    List<PairingTargetInfo> targets;
    try {
      workspaces = await provider();
      groups = _groupIndex == null ? const [] : await _groupIndex();
      // Inside this try on purpose: enumerating machines shells out to the host
      // (`wsl.exe -l -q`), so a hiccup there must surface as one clean
      // `workspace.list failed:` rather than an unhandled async error.
      targets = _targetIndex == null ? const [] : await _targetIndex();
    } on Object catch (e) {
      _replyError(id, 'workspace.list failed: $e');
      return;
    }
    if (_disposed) return;

    // Snapshot the live catalog once so every workspace reads the same view.
    final live = _catalog.list();

    final out = <Map<String, Object?>>[];
    for (final ws in workspaces) {
      final panes = <Map<String, Object?>>[
        for (final entry in live)
          if (entry.ref.workspaceId == ws.workspaceId)
            {
              'paneId': entry.ref.paneId,
              'title': entry.ref.title,
              'subtitle': entry.ref.subtitle,
              'live': true,
              'mode': _modeFor(entry.ref.paneId).wire,
              'catalogId': entry.ref.catalogId,
              'cols': entry.session.viewWidth,
              'rows': entry.session.viewHeight,
            },
      ];
      out.add({
        'workspaceId': ws.workspaceId,
        'title': ws.title,
        'groupId': ws.groupId,
        'panes': panes,
      });
    }
    _replyResult(id, {
      'workspaces': out,
      'groups': [
        for (final g in groups) {'id': g.id, 'name': g.name, 'order': g.order},
      ],
      // Absent-vs-empty is the whole compatibility story: a host without a
      // target index sends `[]`, the phone hides its machine selector, and
      // neither side sends a targetId. See [PairingTargetInfo].
      'targets': [
        for (final t in targets) {'id': t.id, 'label': t.label, 'kind': t.kind},
      ],
    });
  }

  /// Lists directories host-side so the phone can pick an existing folder when
  /// creating a workspace. `path` null means a sensible root for the target;
  /// `targetId` absent means the host's default plane. Neither is validated here —
  /// this handler has no target catalog, so an unknown id is the bootstrap
  /// closure's to reject, and its throw lands in the catch below.
  Future<void> _browseDir(Object? id, Map<String, Object?> params) async {
    final browser = _dirBrowser;
    if (browser == null) {
      _replyError(id, 'fs.browse unsupported');
      return;
    }
    final path = params['path'] is String ? params['path'] as String : null;
    final targetId = params['targetId'] is String
        ? params['targetId'] as String
        : null;
    PairingDirListing listing;
    try {
      listing = await browser(path, targetId: targetId);
    } on Object catch (e) {
      _replyError(id, 'fs.browse failed: $e');
      return;
    }
    if (_disposed) return;
    _replyResult(id, {
      'path': listing.path,
      'parent': listing.parent,
      'dirs': listing.dirs,
      // Windows-only drive roots. Always present (empty elsewhere) so the phone
      // can treat "no roots" as "this machine has none" rather than "this host
      // is old"; a phone that ignores the key behaves exactly as before.
      'roots': listing.roots,
    });
  }

  /// Creates a workspace host-side over the client-picked folder, optionally
  /// titled, filed under a group, and bound to a machine (`targetId`, absent =
  /// the host's default plane). Same non-validation of `targetId` as
  /// [_browseDir].
  Future<void> _createWorkspace(Object? id, Map<String, Object?> params) async {
    final creator = _workspaceCreator;
    if (creator == null) {
      _replyError(id, 'workspace.create unsupported');
      return;
    }
    final folderPath = params['folderPath'];
    if (folderPath is! String || folderPath.isEmpty) {
      _replyError(id, 'workspace.create requires folderPath');
      return;
    }
    final title = params['title'] is String ? params['title'] as String : null;
    final groupId = params['groupId'] is String
        ? params['groupId'] as String
        : null;
    final targetId = params['targetId'] is String
        ? params['targetId'] as String
        : null;
    String workspaceId;
    try {
      workspaceId = await creator(
        folderPath: folderPath,
        title: title,
        groupId: groupId,
        targetId: targetId,
      );
    } on Object catch (e) {
      _replyError(id, 'workspace.create failed: $e');
      return;
    }
    if (_disposed) return;
    _replyResult(id, {'workspaceId': workspaceId});
  }

  /// Creates a workspace group host-side and returns the id.
  Future<void> _createGroup(Object? id, Map<String, Object?> params) async {
    final creator = _groupCreator;
    if (creator == null) {
      _replyError(id, 'group.create unsupported');
      return;
    }
    final name = params['name'];
    if (name is! String || name.trim().isEmpty) {
      _replyError(id, 'group.create requires name');
      return;
    }
    String groupId;
    try {
      groupId = await creator(name.trim());
    } on Object catch (e) {
      _replyError(id, 'group.create failed: $e');
      return;
    }
    if (_disposed) return;
    _replyResult(id, {'groupId': groupId});
  }

  /// Deletes a workspace host-side. The provider treats unknown ids as a
  /// no-op, so this is idempotent — a reply race with a second delete lands
  /// as a plain `ok`.
  Future<void> _deleteWorkspace(Object? id, Map<String, Object?> params) async {
    final deleter = _workspaceDeleter;
    if (deleter == null) {
      _replyError(id, 'workspace.delete unsupported');
      return;
    }
    final workspaceId = params['workspaceId'];
    if (workspaceId is! String || workspaceId.isEmpty) {
      _replyError(id, 'workspace.delete requires workspaceId');
      return;
    }
    try {
      await deleter(workspaceId);
    } on Object catch (e) {
      _replyError(id, 'workspace.delete failed: $e');
      return;
    }
    if (_disposed) return;
    _replyResult(id, const {'ok': true});
  }

  /// Closes one terminal pane host-side. Unknown pane ids are the provider's
  /// no-op, mirroring [_deleteWorkspace]'s idempotence.
  Future<void> _closeTerminal(Object? id, Map<String, Object?> params) async {
    final closer = _paneCloser;
    if (closer == null) {
      _replyError(id, 'terminal.close unsupported');
      return;
    }
    final paneId = params['paneId'];
    if (paneId is! String || paneId.isEmpty) {
      _replyError(id, 'terminal.close requires paneId');
      return;
    }
    try {
      await closer(paneId);
    } on Object catch (e) {
      _replyError(id, 'terminal.close failed: $e');
      return;
    }
    if (_disposed) return;
    _replyResult(id, const {'ok': true});
  }

  /// Opens/reuses a terminal host-side, then waits (bounded) for it to appear
  /// live in the catalog before returning its catalogId so the client can
  /// immediately `terminal.subscribe`.
  Future<void> _activate(
    Object? id,
    Map<String, Object?> params, {
    String? launch,
  }) async {
    final activator = _activator;
    if (activator == null) {
      _replyError(id, 'session.activate unsupported');
      return;
    }
    final workspaceId = params['workspaceId'];
    if (workspaceId is! String) {
      _replyError(id, 'session.activate requires workspaceId');
      return;
    }
    final request = PairingActivationRequest(
      workspaceId: workspaceId,
      launch: launch,
      paneId: launch == null && params['paneId'] is String
          ? params['paneId'] as String
          : null,
    );

    PairingActivationResult? result;
    try {
      result = await activator(request);
    } on Object catch (e) {
      _replyError(id, 'session.activate failed: $e');
      return;
    }
    if (_disposed) return;
    if (result == null) {
      _replyError(id, 'activation returned no session');
      return;
    }

    final entry = await _awaitCatalog(result.catalogId);
    if (_disposed) return;
    if (entry == null) {
      _replyError(id, 'session did not become live: ${result.catalogId}');
      return;
    }
    _replyResult(id, {
      'catalogId': entry.ref.catalogId,
      'cols': entry.session.viewWidth,
      'rows': entry.session.viewHeight,
      'fallback': result.fallback,
    });
  }

  /// Polls the catalog until [catalogId] resolves to a live session or the
  /// activate timeout elapses. [SessionCatalog.resolve] only ever returns
  /// running sessions, so a non-null result is a reliable liveness signal.
  Future<SessionCatalogEntry?> _awaitCatalog(String catalogId) async {
    final deadline = _activateTimeout.inMicroseconds;
    var waited = 0;
    while (!_disposed) {
      final entry = _catalog.resolve(catalogId);
      if (entry != null) return entry;
      if (waited >= deadline) return null;
      await Future<void>.delayed(_activatePollInterval);
      waited += _activatePollInterval.inMicroseconds;
    }
    return null;
  }

  void _subscribe(Object? id, Map<String, Object?> params) {
    final catalogId = params['catalogId'];
    if (catalogId is! String) {
      _replyError(id, 'terminal.subscribe requires catalogId');
      return;
    }
    final entry = _catalog.resolve(catalogId);
    if (entry == null) {
      _replyError(id, 'no such session: $catalogId');
      return;
    }
    final session = entry.session;
    final sub = _nextSub++;
    final record = _Subscription(sub, catalogId, session);
    _subs[sub] = record;
    // The desktop pane yields the grid while this phone mirrors it.
    session.attachMirror();

    // Attach the tee listener BEFORE snapshotting so no bytes slip through the
    // gap; the client dedups by seq against the snapshot high-water mark.
    record.listener = session.mirrorOutput.listen(
      (bytes) => _onOutput(record, bytes),
      onDone: () => _closeSub(sub, 'ended'),
    );
    final snap = session.recentBuffer?.snapshot();
    final seq = snap?.seq ?? 0;
    _replyResult(id, {
      'sub': sub,
      'cols': session.viewWidth,
      'rows': session.viewHeight,
      'seq': seq,
    });
    // The mode resync goes *first*, and goes out even when the ring is empty:
    // the snapshot is raw bytes with no state in it, so without this a fresh
    // mirror engine keeps whatever modes it booted with. See
    // [terminalModeResync] for why the cursor is the visible symptom.
    final resync = terminalModeResync(cursorVisible: session.cursorVisible);
    final body = BytesBuilder(copy: false)..add(resync);
    if (snap != null) body.add(snap.bytes);
    _send(PairingCodec.encodeSnapshot(sub, seq, body.takeBytes()));
  }

  void _onOutput(_Subscription record, Uint8List bytes) {
    record._batch.add(bytes);
    record.batchSeqEnd = record.session.recentBuffer?.seq;
    record.flushTimer ??= Timer(_batchWindow, () => _flush(record));
  }

  void _flush(_Subscription record) {
    record.flushTimer = null;
    if (record._batch.isEmpty) return;
    final bytes = record._batch.takeBytes();
    final seq = record.batchSeqEnd;
    record.batchSeqEnd = null;
    if (seq == null) {
      // A ring-less session has no cumulative byte counter; omit seq so peers
      // treat this as unsequenced legacy output rather than a bogus watermark.
      _send(PairingCodec.encodeOutput(record.sub, bytes.length, bytes));
      return;
    }
    _send(PairingCodec.encodeOutput(record.sub, seq, bytes));
  }

  void _unsubscribe(Map<String, Object?> params) {
    final sub = params['sub'];
    if (sub is int) _closeSub(sub, 'client');
  }

  void _resize(Map<String, Object?> params) {
    final sub = params['sub'];
    final cols = params['cols'];
    final rows = params['rows'];
    if (sub is! int || cols is! int || rows is! int) return;
    _subs[sub]?.session.onMirrorPtyResize(cols, rows);
  }

  void _closeSub(int sub, String reason) {
    final record = _subs.remove(sub);
    if (record == null) return;
    if (_lastChatId == record.catalogId) _lastChat = null;
    record.flushTimer?.cancel();
    record.listener?.cancel();
    // Last phone off this terminal releases the desktop back to its own grid.
    record.session.detachMirror();
    _send(
      PairingCodec.encodeJson({
        'method': 'terminal.closed',
        'params': {'sub': sub, 'reason': reason},
      }),
    );
  }

  /// The mirrored pane behind [sub]: the workspace that owns it and the
  /// directory it is sitting in. Null when the phone names a subscription this
  /// connection does not have, or one whose catalog entry has since gone.
  ({String workspaceId, String cwd})? _paneOf(Object? sub) {
    final record = sub is int ? _subs[sub] : null;
    if (record == null) return null;
    final entry = _catalog.resolve(record.catalogId);
    if (entry == null) return null;
    return (
      workspaceId: entry.ref.workspaceId,
      cwd: record.session.runtimeTarget.workingDirectory,
    );
  }

  /// Changed files in the repository the mirrored pane is sitting in, so the
  /// phone can review what an agent did without leaving the terminal.
  ///
  /// The pane — not a phone-supplied path — decides which repository this is;
  /// see [PairingGitChangesProvider].
  Future<void> _gitChangesFor(Object? id, Map<String, Object?> params) async {
    final provider = _gitChanges;
    if (provider == null) {
      _replyError(id, 'git.changes unsupported');
      return;
    }
    final sub = params['sub'];
    final pane = _paneOf(sub);
    if (pane == null) {
      _replyError(id, 'git.changes failed: no such subscription');
      return;
    }
    PairingGitChanges changes;
    try {
      changes = await provider(workspaceId: pane.workspaceId, cwd: pane.cwd);
    } on Object catch (e) {
      _replyError(id, 'git.changes failed: $e');
      return;
    }
    if (_disposed) return;
    // Recorded before replying so a phone that pipelines its first `git.diff`
    // behind this response cannot lose the race against its own authorization.
    _subs[sub as int]?.gitFiles = {
      for (final file in changes.files) file.path: file.untracked,
    };
    _replyResult(id, changes.toJson());
  }

  /// Unified diff (working tree vs HEAD) of one path from the list this
  /// subscription was last given. An unknown path is refused rather than
  /// forwarded — see [_Subscription.gitFiles].
  Future<void> _gitDiffFor(Object? id, Map<String, Object?> params) async {
    final provider = _gitDiff;
    if (provider == null) {
      _replyError(id, 'git.diff unsupported');
      return;
    }
    final sub = params['sub'];
    final path = params['path'];
    final record = sub is int ? _subs[sub] : null;
    final pane = _paneOf(sub);
    if (record == null || pane == null || path is! String) {
      _replyError(id, 'git.diff failed: no such subscription');
      return;
    }
    final untracked = record.gitFiles[path];
    if (untracked == null) {
      _replyError(id, 'git.diff failed: path not in changes');
      return;
    }
    String diff;
    try {
      diff = await provider(
        workspaceId: pane.workspaceId,
        cwd: pane.cwd,
        path: path,
        untracked: untracked,
      );
    } on Object catch (e) {
      _replyError(id, 'git.diff failed: $e');
      return;
    }
    if (_disposed) return;
    _replyResult(id, {'diff': diff});
  }

  /// Upload replies carry success in the *result* envelope rather than the
  /// JSON-RPC `error` field: [_replyError] sends a bare string that the client
  /// turns into `Exception(message)`, so a structured code could not survive
  /// the trip. Do not "fix" this back to the error channel.
  Future<void> _uploadPause(Object? id, Map<String, Object?> params) async {
    final transferId = params['transferId'];
    if (transferId is int) await _uploads.pause(transferId);
    if (!_disposed) _replyResult(id, const {'ok': true});
  }

  Future<void> _uploadBegin(Object? id, Map<String, Object?> params) async {
    final sub = params['sub'];
    final filename = params['filename'];
    final size = params['size'];
    final record = sub is int ? _subs[sub] : null;
    if (record == null || filename is! String || size is! int) {
      _replyResult(id, const {'ok': false, 'code': 'no_target'});
      return;
    }
    final entry = _catalog.resolve(record.catalogId);
    if (entry == null || entry.session != record.session) {
      _replyResult(id, const {'ok': false, 'code': 'no_target'});
      return;
    }
    // Awaits: begin resolves the pane's machine and creates the part-file, so
    // `no_target` comes back before any bytes cross the network.
    final result = await _uploads.begin(
      workspaceId: entry.ref.workspaceId,
      cwd: record.session.runtimeTarget.workingDirectory,
      pane: record.session,
      resumeKey: params['resumeKey'] is String
          ? params['resumeKey'] as String
          : null,
      fileTransfer: params['fileTransfer'] == true,
      filename: filename,
      size: size,
    );
    if (_disposed) return;
    _replyResult(
      id,
      result.isOk
          ? {
              'ok': true,
              'transferId': result.transferId,
              'chunkSize': result.chunkSize,
              if (params['resumeKey'] != null) 'offset': result.offset,
              if (result.landed != null) 'landed': result.landed,
            }
          : {'ok': false, 'code': result.code},
    );
  }

  /// The receiver acks, not this method: a chunk that triggers a flush is acked
  /// only after the write lands, which a return value cannot express. Rejected
  /// chunks still produce no ack — acking one would let the phone keep streaming
  /// into a dead transfer.
  void _onUploadChunk(int transferId, int chunkIndex, Uint8List bytes) =>
      _uploads.chunk(transferId, chunkIndex, bytes);

  void _sendUploadAck(int transferId, int received) {
    if (_disposed) return;
    _send(
      PairingCodec.encodeJson({
        'method': 'upload.ack',
        'params': {'transferId': transferId, 'received': received},
      }),
    );
  }

  Future<void> _uploadCommit(Object? id, Map<String, Object?> params) async {
    final transferId = params['transferId'];
    if (transferId is! int) {
      _replyResult(id, const {'ok': false, 'code': 'unknown_transfer'});
      return;
    }
    final result = await _uploads.commit(transferId);
    _replyResult(
      id,
      result.isOk
          ? {'ok': true, 'path': result.path}
          : {'ok': false, 'code': result.code},
    );
  }

  /// Always replies `ok`, including for an id the receiver has never heard of.
  ///
  /// The phone aborts because the user tapped cancel; it has nothing useful to do
  /// with a failure, and the benign race — the commit already landed, so the
  /// transfer is gone — must not surface as an error.
  void _uploadAbort(Object? id, Map<String, Object?> params) {
    final transferId = params['transferId'];
    if (transferId is int) unawaited(_uploads.abandon(transferId));
    if (params['resumeKey'] case final String key) {
      unawaited(_uploads.discardPaused(key));
    }
    _replyResult(id, const {'ok': true});
  }

  void _replyResult(Object? id, Map<String, Object?> result) {
    if (id == null) return;
    _send(PairingCodec.encodeJson({'id': id, 'result': result}));
  }

  void _replyError(Object? id, String message) {
    if (id == null) return;
    _send(PairingCodec.encodeJson({'id': id, 'error': message}));
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _lastChat = null;
    // Every unfinished transfer owns a part-file in the user's working
    // directory, so abandoning is primarily about deleting those — a connection
    // that drops mid-upload must not leave a 300 MB `.tp-upload` behind. It also
    // releases the buffered tail each transfer still holds.
    unawaited(_uploads.disconnect());
    for (final record in _subs.values) {
      record.flushTimer?.cancel();
      record.listener?.cancel();
      // Covers dropped link / crash / auth failure / server shutdown — the
      // desktop must never stay locked because a phone went away silently.
      record.session.detachMirror();
    }
    _subs.clear();
  }
}
