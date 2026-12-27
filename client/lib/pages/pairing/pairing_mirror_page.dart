import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../cubits/media_upload_cubit.dart';
import '../../services/pairing/upload_source.dart';
import '../../cubits/layout_cubit.dart';
import '../../cubits/mobile_toolbar_cubit.dart';
import '../../cubits/pairing_client_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/chat/chat_transcript_row.dart';
import '../../services/chat/pi_branch.dart';
import '../../widgets/session_pane_view.dart';
import '../home_workspace/workspace/chat/chat_transcript_pane.dart';
import '../../cubits/voice_input_cubit.dart';
import '../../repositories/mobile_toolbar_repository.dart';
import '../../services/stt/transcript_insertion.dart';
import '../../services/terminal/keyboard_inset_pty_hold.dart';
import '../../services/terminal/terminal_fonts.dart';
import '../../services/terminal/terminal_layout_coordinator.dart';
import '../../services/terminal/terminal_theme_mapper.dart';
import '../../utils/logging/logger_utils.dart';
import '../../utils/shell_quote.dart';
import '../../utils/ui/app_keys.dart';
import 'mobile_toolbar/mobile_bottom_slot.dart';
import 'mirror_actions_sheet.dart';
import 'mirror_chat_header.dart';
import 'mirror_chat_voice.dart';
import 'mobile_transfer_bar.dart';
import 'mobile_workbench.dart';
import 'mirror_diff_page.dart';
import 'pairing_reconnect_strip.dart';
import 'mirror_changes_sheet.dart';
import 'mirror_selection_bar.dart';
import 'mirror_terminal_stack.dart';
import 'pairing_nav_bar.dart';

/// Live, interactive mirror of a desktop session.
///
/// A fresh [TerminalEngine] renders the host's snapshot-then-live PTY bytes; the
/// view is **not** read-only, so keystrokes flow back to the desktop PTY as input
/// frames and viewport changes (rotation / soft keyboard) send resize frames.
/// Mirror-only: this phone never spawns a local PTY.
class PairingMirrorPage extends StatefulWidget {
  const PairingMirrorPage({super.key, this.generation = 0});
  final int generation;

  @override
  State<PairingMirrorPage> createState() => _PairingMirrorPageState();
}

class _PairingMirrorPageState extends State<PairingMirrorPage>
    with WidgetsBindingObserver {
  late TerminalEngine _engine;
  late TerminalController _controller;
  late final MobileToolbarCubit _toolbar;

  /// Reaches [TerminalViewState.beginPtyHold] — the only way to bracket the
  /// soft-keyboard animation from out here.
  var _terminalViewKey = GlobalKey<TerminalViewState>();

  /// Last theme handed to the engine, so a rebuild that changed nothing about the
  /// colours does not re-enter the Rust side.
  TerminalTheme? _appliedTheme;

  /// Number of changed files in the mirrored pane's repository, or null when it
  /// is unknown (not a repo, host too old, request failed).
  ///
  /// Read once on open and then only when the pane's agent finishes a turn: each
  /// read is a `git status` on the host, and between turns the answer does not
  /// change on its own.
  final _changeCount = ValueNotifier<int?>(null);
  String _branch = '';
  Timer? _changeDebounce;
  int _changeTicket = 0;
  bool _turnEnded = false;
  bool _gitRunning = false;
  bool _gitDirty = false;

  void _queueChanges() {
    _changeDebounce ??= Timer(const Duration(milliseconds: 220), () {
      _changeDebounce = null;
      if (mounted) unawaited(_refreshChangeCount());
    });
  }

  /// Earlier Pi user messages the phone may fork from. Only the session id
  /// travels: the host owns the directory, the target and the Pi child.
  Future<List<PiForkMessage>?> _listForkMessages(
    PairingClientCubit cubit,
    String id,
  ) async {
    final sessionId = _chatRows.value.sessionId;
    if (sessionId == null) return null;
    final result = await cubit.workbench(id, 'forkMessages', {
      'sessionId': sessionId,
    });
    if (!mounted || cubit.state.activeCatalogId != id) return null;
    final items = result['messages'];
    if (items is! List) return null;
    return [
      for (final item in items.whereType<Map>())
        if (item['entryId'] is String)
          PiForkMessage(
            entryId: item['entryId'] as String,
            text: '${item['text'] ?? ''}',
          ),
    ];
  }

  /// Forks the mirrored local Pi session at [entryId] and opens the new pane.
  /// Same stale check as the whole-session clone: a mirror that moved to
  /// another pane mid-call must not yank the phone somewhere else.
  Future<bool> _forkFrom(
    PairingClientCubit cubit,
    String id,
    String entryId,
  ) async {
    final sessionId = _chatRows.value.sessionId;
    if (sessionId == null) return false;
    final result = await cubit.workbench(id, 'fork', {
      'sessionId': sessionId,
      'entryId': entryId,
    });
    if (!mounted ||
        cubit.state.activeCatalogId != id ||
        result['catalogId'] is! String) {
      return false;
    }
    await cubit.openSession(result['catalogId'] as String);
    return cubit.state.activeCatalogId == result['catalogId'];
  }

  /// Whether the mirrored pane is a conversation on the desktop, and its rows.
  /// Polled: the desktop can flip the pane at any moment, and one call answers
  /// both "which mode" and "what is in it".
  bool _chatActions = false;
  bool _workbench = false;
  bool _composerSupport = false;
  bool _readingChat = false;
  bool _switchingView = false;
  int _viewGeneration = 0;
  final _chatMode = ValueNotifier<bool>(false);
  final _chatRows = ValueNotifier<ChatTranscriptSnapshot>(
    const ChatTranscriptSnapshot(),
  );
  Timer? _chatPoll;
  StreamSubscription<void>? _changeHints;

  /// Turns the IME animation's per-frame insets into one PTY resize.
  late final _keyboardHold = KeyboardInsetPtyHold(
    target: () {
      final state = _terminalViewKey.currentState;
      return state == null ? null : ptyHoldTargetFor(state);
    },
  );

  /// The composer's draft outlives the panel: flipping to the key bar unmounts
  /// the panel, and the half-typed command has to still be there on the way
  /// back. It dies with the page, which is why it is not persisted.
  final _composerText = TextEditingController();
  final _composerFocus = FocusNode();
  StreamSubscription<Uint8List>? _hostOutput;
  StreamSubscription<Uint8List>? _localInput;
  StreamSubscription<String>? _transcripts;

  /// Picks and uploads one image at a time; created here so `image_picker`
  /// stays out of the cubit and the cubit stays testable.
  late final MediaUploadCubit _upload;
  StreamSubscription<String>? _uploadPaths;

  /// Borrowed from the pairing shell — the page only ever stops it, never
  /// closes it. Captured here because [dispose] cannot `context.read`.
  late final VoiceInputCubit _voice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = TerminalEngine(config: TerminalConfig.defaults());
    _controller = TerminalController();

    final cubit = context.read<PairingClientCubit>();
    // Host → engine: snapshot then live bytes, already ordered by the host.
    final sub = cubit.activeSubscription;
    _hostOutput = sub?.output.listen(_engine.feed);

    // Toolbar keys bypass the engine and go straight out as input frames, so
    // they work whether or not the terminal holds focus. Created before the
    // engine's own output is wired up, because that wiring reads through it.
    _toolbar = MobileToolbarCubit(
      repository: SharedPrefsMobileToolbarRepository(
        context.read<SharedPreferences>(),
      ),
      sendInput: cubit.sendInput,
    );
    _toolbar.load();

    // Engine → host: keystrokes / paste / mouse reports become input frames.
    //
    // Routed through the toolbar so an armed Ctrl / Alt applies to the *soft
    // keyboard* too. The key caps cover no letters, so `Ctrl+C` typed on the
    // phone keyboard has no other way to become 0x03 — see
    // [MobileToolbarCubit.consumeModifiers].
    _localInput = _engine.output.listen(
      (bytes) => cubit.sendInput(_toolbar.consumeModifiers(bytes)),
    );

    _voice = context.read<VoiceInputCubit>();
    // Recognized speech goes into the composer's controller, not into cubit
    // state: a per-result emit would rebuild the panel on every spoken word.
    _transcripts = _voice.transcripts.listen((text) {
      if (_chatMode.value) return;
      _composerText.value = insertTranscript(_composerText.value, text);
    });

    _upload = MediaUploadCubit(
      pickMedia: _pickMedia,
      upload: cubit.uploadMedia,
      cancelUpload: cubit.cancelUpload,
    );
    // The host decides the path; the phone never guesses it. Quote it so a cwd
    // containing a space still yields one shell argument.
    _uploadPaths = _upload.paths.listen((path) {
      _composerText.value = insertTranscript(
        _composerText.value,
        '${shellQuotePath(path)} ',
      );
    });

    _changeHints = cubit.gitRefreshHints.listen((_) => _queueChanges());
    unawaited(_refreshChangeCount());
    _chatPoll = Timer.periodic(
      const Duration(milliseconds: 1000),
      (_) => unawaited(_refreshChatView()),
    );
    unawaited(_refreshChatView());
  }

  @override
  void didUpdateWidget(PairingMirrorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.generation == oldWidget.generation) return;
    _viewGeneration++;
    _readingChat = _switchingView = false;
    final cubit = context.read<PairingClientCubit>();
    _changeTicket++;
    _gitRunning = _gitDirty = false;
    _changeDebounce?.cancel();
    _changeDebounce = null;
    final previousEngine = _engine;
    final previousController = _controller;
    unawaited(_hostOutput?.cancel());
    unawaited(_localInput?.cancel());
    // The new snapshot replays raw terminal bytes and needs a clean engine.
    // Keep chat, drafts and toolbar owned by this page across the handoff.
    _terminalViewKey = GlobalKey<TerminalViewState>();
    _engine = TerminalEngine(
      config: terminalConfigFromTheme(_resolveTerminalTheme()),
    );
    _controller = TerminalController();
    _hostOutput = cubit.activeSubscription?.output.listen(_engine.feed);
    _localInput = _engine.output.listen(
      (bytes) => cubit.sendInput(_toolbar.consumeModifiers(bytes)),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previousController.dispose();
      previousEngine.dispose();
    });
    unawaited(_refreshChatView());
    unawaited(_refreshChangeCount());
  }

  /// A successful chat.action means the host wrote the request. Wait for the
  /// agent's own state before unlocking send with a different model or effort.
  Future<bool> _chatAction(
    String action,
    String value,
    String? requestId,
  ) async {
    final client = context.read<PairingClientCubit>();
    final setting = action == 'model' || action == 'effort';
    if (!setting) return client.chatAction(action, value, requestId);
    final id = client.state.activeCatalogId;
    final generation = _viewGeneration;
    final initial = _chatRows.value;
    if (initial.busy || !_chatMode.value || id == null) return false;
    if (!await client.chatAction(action, value, requestId)) return false;
    for (var attempt = 0; attempt < 12; attempt++) {
      if (attempt != 0) {
        await Future<void>.delayed(
          Duration(milliseconds: attempt < 4 ? 180 : 550),
        );
      }
      if (!mounted ||
          generation != _viewGeneration ||
          client.state.activeCatalogId != id ||
          client.state.reconnecting ||
          !_chatMode.value) {
        return false;
      }
      await _refreshChatView();
      if (!mounted ||
          generation != _viewGeneration ||
          client.state.activeCatalogId != id ||
          !_chatMode.value) {
        return false;
      }
      final latest = _chatRows.value;
      final c = latest.controls;
      if (latest.sessionId != initial.sessionId ||
          c == null ||
          c.failed ||
          latest.family != initial.family) {
        return false;
      }
      if (c.ready && (action == 'model' ? c.model : c.effort) == value) {
        return true;
      }
      if (c.error != null && c.error != initial.controls?.error) return false;
    }
    return false;
  }

  Future<void> _switchView() async {
    final client = context.read<PairingClientCubit>();
    final id = client.state.activeCatalogId;
    if (!_workbench ||
        _switchingView ||
        client.state.reconnecting ||
        id == null) {
      return;
    }
    final target = _chatMode.value ? 'terminal' : 'chat';
    final generation = ++_viewGeneration;
    _readingChat = false;
    setState(() => _switchingView = true);
    FocusScope.of(context).unfocus();
    _voice.stopListening();
    try {
      final result = await client.workbench(id, 'view', {'mode': target});
      if (result['mode'] != target) throw StateError('View change rejected');
    } on Object {
      if (mounted &&
          generation == _viewGeneration &&
          client.state.activeCatalogId == id) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.mobileWorkbenchFailed)),
        );
      }
    } finally {
      if (mounted && generation == _viewGeneration) {
        await _refreshChatView(afterSwitch: true);
        if (mounted && generation == _viewGeneration) {
          setState(() => _switchingView = false);
        }
      }
    }
  }

  Future<void> _refreshChatView({bool afterSwitch = false}) async {
    if (_readingChat || (_switchingView && !afterSwitch)) return;
    final generation = _viewGeneration;
    _readingChat = true;
    final client = context.read<PairingClientCubit>();
    final id = client.state.activeCatalogId;
    try {
      final view = await client.chatView();
      if (!mounted ||
          generation != _viewGeneration ||
          view == null ||
          client.state.activeCatalogId != id) {
        return;
      }
      if (_chatActions != view.actions ||
          _workbench != view.workbench ||
          _composerSupport != view.composer) {
        setState(() {
          _chatActions = view.actions;
          _workbench = view.workbench;
          _composerSupport = view.composer;
        });
      }
      final old = _chatRows.value;
      final next = view.transcript;
      if (next != null && !identical(old, next)) {
        if (next.busy ||
            old.sessionId != next.sessionId ||
            next.controls?.failed == true) {
          if (_turnEnded) setState(() => _turnEnded = false);
        } else if (old.busy ||
            (old.rows.isNotEmpty &&
                next.rows.length > old.rows.length &&
                next.rows.last.kind == ChatTranscriptRowKind.assistant)) {
          _turnEnded = true;
          _changeCount.value = null;
          _queueChanges();
        }
      }
      if (_chatMode.value != view.isChat) {
        _voice.stopListening();
        _chatMode.value = view.isChat;
      }
      if (!view.isChat) return;
      _chatRows.value =
          view.transcript ??
          const ChatTranscriptSnapshot(
            unavailable: ChatTranscriptUnavailable.noSessionFile,
          );
    } finally {
      if (generation == _viewGeneration) _readingChat = false;
    }
  }

  Future<void> _refreshChangeCount() async {
    if (_gitRunning) {
      _gitDirty = true;
      return;
    }
    _gitRunning = true;
    final ticket = ++_changeTicket;
    final changes = await context.read<PairingClientCubit>().gitChanges();
    if (!mounted || ticket != _changeTicket) return;
    _gitRunning = false;
    if (_gitDirty) {
      _gitDirty = false;
      _queueChanges();
      return;
    }
    final branch = changes?.branch ?? '';
    if (branch != _branch) setState(() => _branch = branch);
    _changeCount.value = changes == null || !changes.isRepository
        ? null
        : changes.files.length;
  }

  /// Reconfigures the engine whenever the resolved terminal theme changes.
  ///
  /// The colours have to reach the *engine*, not just [TerminalView]: the area
  /// outside the cell grid — the sub-cell remainder the viewport resolver centres
  /// — is cleared engine-side from its config, so a mirror left on
  /// `TerminalConfig.defaults()` framed the grid in the default background no
  /// matter what Flutter painted behind it. The desktop path does the same thing
  /// through `TerminalSession.applyTerminalTheme`.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = _resolveTerminalTheme();
    if (theme.background == _appliedTheme?.background) return;
    _appliedTheme = theme;
    _engine.reconfigure(terminalConfigFromTheme(theme));
  }

  TerminalTheme _resolveTerminalTheme() {
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return teampilotTerminalTheme(
      Theme.of(context).colorScheme,
      isDark: Theme.of(context).brightness == Brightness.dark,
      mode: context
          .watch<LayoutCubit>()
          .state
          .preferences
          .resolveColorTheme(platformDark: platformDark)
          .terminalMode,
    );
  }

  /// The soft keyboard does not arrive in one step — see [KeyboardInsetPtyHold]
  /// for why every frame of that animation must not become its own SIGWINCH.
  /// Read from [View] rather than `MediaQuery`: this fires before the inherited
  /// widget is rebuilt, so the MediaQuery value here is still the old one.
  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!mounted) return;
    final view = View.of(context);
    _keyboardHold.onInsetChanged(
      view.viewInsets.bottom / view.devicePixelRatio,
    );
  }

  /// One gallery pick, as many files as the sheet allows — images and videos
  /// together, uploaded one at a time by the cubit.
  ///
  /// `pickMultipleMedia` rather than a separate video button: one tap, one
  /// sheet, and the phone's own picker already distinguishes the two kinds and
  /// allows multi-select (PHPicker on iOS, the photo picker / GET_CONTENT on
  /// Android). It requires iOS 14, which is why the deployment target was
  /// raised.
  ///
  /// The only place `image_picker` is used, so the cubit takes plain callbacks and
  /// stays testable. [XFile.name] is already a bare filename with no directory
  /// part; the host validates it independently, so both checks exist.
  ///
  /// Deliberately *not* `readAsBytes()`: a 512 MiB video read into a `Uint8List`
  /// on a phone is an out-of-memory kill, which is the whole reason the upload
  /// streams. `XFile.path` is a real path — image_picker copies the picked asset
  /// into the app cache before returning.
  ///
  /// `requestFullMetadata: false` skips the iOS photo-library permission prompt
  /// (PHPicker needs none) and costs nothing here: no resize or re-encode is
  /// requested either way.
  Future<List<PickedMedia>> _pickMedia() async {
    final picked = await ImagePicker().pickMultipleMedia(
      requestFullMetadata: false,
    );
    if (picked.isEmpty) {
      // Also what a platform picker that fails to return a path looks like, so
      // it is worth a line: on the cubit side an empty pick is silent (it means
      // "user backed out"), which makes a broken picker indistinguishable from
      // a cancelled one.
      AppLogger.instance.i('Media pick returned nothing');
      return const [];
    }
    final media = <PickedMedia>[];
    try {
      for (final file in picked) {
        final source = await FileUploadSource.open(file.path);
        AppLogger.instance.i(
          'Media picked: name=${file.name} bytes=${source.length} '
          'mime=${file.mimeType} path=${file.path}',
        );
        media.add(PickedMedia(filename: file.name, source: source));
      }
    } on Object {
      // A later file failing to open must not leak the handles already taken.
      for (final opened in media) {
        await opened.source.close();
      }
      rethrow;
    }
    return media;
  }

  /// Copies the touch selection to the system clipboard and clears it.
  ///
  /// Empty selections are skipped rather than clobbering whatever the user had
  /// on the clipboard. Clearing after the copy matches the desktop flow, where
  /// a completed copy ends the selection — and on a phone it also removes the
  /// chip, which is the only signal that the copy landed.
  Future<void> _copySelection() async {
    final text = _controller.readSelectionText();
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    _controller.clearSelection();
  }

  /// Second-level menu behind the nav bar's more icon: git changes for the
  /// mirrored pane's repo, or a jump back to the live edge of the scrollback.
  Future<void> _openWorkbench() async {
    final cubit = context.read<PairingClientCubit>();
    final id = cubit.state.activeCatalogId;
    if (id == null || cubit.state.reconnecting) return;
    FocusScope.of(context).unfocus();
    _voice.stopListening();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MobileWorkbench(
          cubit: cubit,
          catalogId: id,
          chat: _chatMode.value,
          supported: _workbench,
        ),
      ),
    );
    if (mounted) {
      unawaited(_refreshChatView());
      unawaited(_refreshChangeCount());
    }
  }

  Future<void> _showActionsMenu() async {
    final action = await showMirrorActionsSheet(
      context,
      changeCount: _changeCount.value,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case MirrorAction.gitDiff:
        unawaited(
          showMirrorChangesSheet(context, context.read<PairingClientCubit>()),
        );
      case MirrorAction.scrollToLatest:
        unawaited(_controller.scrollToBottom());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Before the terminal view goes: a flush here would push a grid nobody is
    // looking at any more.
    _keyboardHold.dispose();
    _hostOutput?.cancel();
    _localInput?.cancel();
    // Cancel before disposing the controller: an in-flight result must not
    // write into a disposed controller. Stop the mic (never close — the shell
    // owns the cubit); one of the four paths that must not leave it hot.
    _transcripts?.cancel();
    // Same reason as the transcript subscription: an upload can still land a
    // path after this page is torn down, and that path must not be written into
    // an already-disposed controller — so cancel before _composerText.dispose().
    _uploadPaths?.cancel();
    _changeDebounce?.cancel();
    _changeHints?.cancel();
    _chatPoll?.cancel();
    _chatMode.dispose();
    _chatRows.dispose();
    _changeCount.dispose();
    _voice.stopListening();
    _controller.dispose();
    _engine.dispose();
    _composerText.dispose();
    _composerFocus.dispose();
    _toolbar.close();
    _upload.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PairingClientCubit>();
    // The desktop's tab label for the mirrored pane, not the OSC title the
    // running program last set (a bare cwd basename like `flutter_alacritty`).
    // Renames on the desktop flow through here live; the OSC title is only the
    // fallback for a tree that does not know this pane.
    final paneTitle = context.select<PairingClientCubit, String?>(
      (c) => c.state.mirroredPaneTitle,
    );
    // The same theme the desktop pane passes, so the mirror renders the app's
    // terminal colours instead of the engine's built-in defaults.
    final terminalTheme = _resolveTerminalTheme();
    final offline = context.select<PairingClientCubit, bool>(
      (c) => c.state.reconnecting,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          // The fourth path that must not leave the microphone hot.
          _voice.stopListening();
          cubit.leaveMirror();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        key: AppKeys.pairingMirrorPage,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ValueListenableBuilder<String>(
                valueListenable: _engine.title,
                builder: (context, title, _) => ValueListenableBuilder<bool>(
                  valueListenable: _chatMode,
                  builder: (context, chat, _) => chat
                      ? MirrorChatHeader(
                          title: paneTitle ?? title,
                          branch: _branch,
                          offline: offline,
                          switchView: !_workbench ? null : _switchView,
                          workbench: _openWorkbench,
                          more: ValueListenableBuilder<int?>(
                            valueListenable: _changeCount,
                            builder: (context, count, _) => MirrorChangesAction(
                              count: count,
                              onTap: _showActionsMenu,
                            ),
                          ),
                        )
                      : PairingNavBar(
                          title: paneTitle ?? title,
                          onBack: cubit.leaveMirror,
                          // Changed files are reachable from *here* rather than only
                          // from the workspace list: the reader is watching an agent
                          // work in this terminal, and leaving the mirror to see what it
                          // touched is exactly the trip worth avoiding.
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_workbench)
                                ValueListenableBuilder<bool>(
                                  valueListenable: _chatMode,
                                  builder: (context, chat, _) => IconButton(
                                    tooltip: chat
                                        ? context.l10n.mobileToTerminal
                                        : context.l10n.mobileToChat,
                                    icon: Icon(
                                      chat
                                          ? Icons.terminal
                                          : Icons.forum_outlined,
                                      size: 22,
                                    ),
                                    onPressed: offline || _switchingView
                                        ? null
                                        : _switchView,
                                  ),
                                ),
                              IconButton(
                                tooltip: context.l10n.mobileWorkbench,
                                icon: const Icon(
                                  Icons.dashboard_customize_outlined,
                                  size: 22,
                                ),
                                onPressed: offline ? null : _openWorkbench,
                              ),
                              ValueListenableBuilder<int?>(
                                valueListenable: _changeCount,
                                builder: (context, count, _) =>
                                    MirrorChangesAction(
                                      count: count,
                                      onTap: () => _showActionsMenu(),
                                    ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
              PairingReconnectStrip(cubit: cubit),
              MobileTransferBar(cubit: cubit.transfers),
              Expanded(
                // Both devices observe the same host-confirmed view.
                child: ValueListenableBuilder<bool>(
                  valueListenable: _chatMode,
                  builder: (context, isChat, _) {
                    if (isChat) {
                      final id = cubit.state.activeCatalogId;
                      final assist = _composerSupport && !offline && id != null;
                      // Forking stays host-side: the phone only ever learns
                      // that this pane is a local Pi with a session id.
                      final local =
                          assist && _chatRows.value.controls?.remote != true;
                      final forkable =
                          local &&
                          _chatRows.value.family == 'pi' &&
                          _chatRows.value.sessionId != null;
                      return SessionPaneView(
                        key: ValueKey(id),
                        chat: true,
                        child: ChatTranscriptPane(
                          transcript: _chatRows,
                          mobile: true,
                          mobileDrafts: cubit.chatDrafts,
                          mobileDisclosures: cubit.chatDisclosures,
                          loadAgentOptions: _workbench && !offline && id != null
                              ? () async {
                                  final result = await cubit.workbench(
                                    id,
                                    'agentOptions',
                                  );
                                  if (mounted &&
                                      cubit.state.activeCatalogId == id) {
                                    unawaited(_refreshChatView());
                                  }
                                  return result;
                                }
                              : null,
                          switchAgent: _workbench && !offline && id != null
                              ? (choice) async {
                                  if (!mounted ||
                                      !_chatMode.value ||
                                      cubit.state.activeCatalogId != id) {
                                    return false;
                                  }
                                  await _voice.stopListening();
                                  if (!mounted ||
                                      !_chatMode.value ||
                                      cubit.state.activeCatalogId != id) {
                                    return false;
                                  }
                                  return cubit.switchChatAgent(
                                    id,
                                    choice.value,
                                    launch: choice.launch,
                                  );
                                }
                              : null,
                          mobileVoice: (controller, enabled, foreground) =>
                              MirrorChatVoice(
                                controller: controller,
                                enabled: enabled,
                                foreground: foreground,
                              ),
                          onShowTerminal: _workbench && !offline
                              ? _switchView
                              : null,
                          workspaceId: offline ? null : mirrorDraftScope(cubit),
                          label: id,
                          searchFiles: assist
                              ? (q) async {
                                  final data = await cubit.workbench(
                                    id,
                                    'mentions',
                                    {'query': q},
                                  );
                                  return (data['items'] as List)
                                      .whereType<String>()
                                      .toList();
                                }
                              : null,
                          listTemplates: assist
                              ? () async {
                                  final data = await cubit.workbench(
                                    id,
                                    'templates',
                                  );
                                  return [
                                    for (final item
                                        in (data['items'] as List)
                                            .whereType<Map>())
                                      item.cast<String, String>(),
                                  ];
                                }
                              : null,
                          onTemplateUsed: assist
                              ? (scope, templateId) async {
                                  await cubit.workbench(id, 'templateUsed', {
                                    'scope': scope,
                                    'id': templateId,
                                  });
                                }
                              : null,
                          sideQuestion: local
                              ? (sid, ticket, question) async {
                                  if (!mounted ||
                                      cubit.state.activeCatalogId != id) {
                                    return false;
                                  }
                                  final result = await cubit
                                      .workbench(id, 'sideQuestion', {
                                        'sessionId': sid,
                                        'ticket': ticket,
                                        'question': question,
                                      });
                                  final next = result['catalogId'];
                                  if (!mounted ||
                                      cubit.state.activeCatalogId != id ||
                                      next is! String) {
                                    return false;
                                  }
                                  await cubit.openSession(next);
                                  return cubit.state.activeCatalogId == next;
                                }
                              : null,
                          saveTemplate: assist
                              ? (item) async =>
                                    (await cubit.workbench(id, 'saveTemplate', {
                                      'item': item,
                                    }))['ok'] ==
                                    true
                              : null,
                          fork: local
                              ? () async {
                                  final result = await cubit.workbench(
                                    id,
                                    'fork',
                                    {'sessionId': _chatRows.value.sessionId},
                                  );
                                  if (!mounted ||
                                      cubit.state.activeCatalogId != id ||
                                      result['catalogId'] is! String) {
                                    return false;
                                  }
                                  await cubit.openSession(
                                    result['catalogId'] as String,
                                  );
                                  return cubit.state.activeCatalogId ==
                                      result['catalogId'];
                                }
                              : null,
                          listForkMessages: forkable
                              ? () => _listForkMessages(cubit, id)
                              : null,
                          forkFrom: forkable
                              ? (entryId) => _forkFrom(cubit, id, entryId)
                              : null,
                          changes: ValueListenableBuilder<int?>(
                            valueListenable: _changeCount,
                            builder: (context, count, _) {
                              if (offline ||
                                  !_turnEnded ||
                                  count == null ||
                                  count == 0) {
                                return const SizedBox.shrink();
                              }
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: ActionChip(
                                  avatar: const Icon(Icons.difference_outlined),
                                  label: Text(
                                    context.l10n.chatTurnChangesWorktreeCount(
                                      count,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onPressed: () =>
                                      showMirrorChangesSheet(context, cubit),
                                ),
                              );
                            },
                          ),
                          canSend: !offline,
                          // The host built this pane as a conversation, so its
                          // agent is running even while the store still has no
                          // file for it (`pi` writes one at the first prompt).
                          // Without this the phone would read "no session file"
                          // as "no agent" and lock the composer on a pane that is
                          // perfectly able to take a prompt.
                          agentStarting: true,
                          background: Theme.of(context).colorScheme.surface,
                          foreground: Theme.of(context).colorScheme.onSurface,
                          onAction: _chatActions && !offline
                              ? _chatAction
                              : null,
                          onSend: (text) =>
                              cubit.sendInput(utf8.encode('$text\r')),
                        ),
                      );
                    }
                    return SessionPaneView(
                      key: ValueKey(cubit.state.activeCatalogId),
                      chat: false,
                      child: MirrorTerminalStack(
                        // The grid can only be a whole number of cells, so the resolver
                        // hands the sub-cell remainder back as centered padding
                        // (`viewport_resolver.dart`) — up to a cell of width split left
                        // and right, and a row of height split top and bottom. That is
                        // unavoidable; what made it *visible* is that the remainder is
                        // cleared by the engine, not by Flutter, so it took the colour
                        // from the engine's config rather than from anything painted
                        // behind it. So the colour has to be set in two places, and
                        // measuring showed both are needed: the engine's config (see
                        // [didChangeDependencies]) covers the remainder inside its
                        // surface, and this box covers the frame *outside* that surface —
                        // 23 logical rows at the top and ~14 at each side, which was
                        // still showing the Scaffold's black once the first half was
                        // fixed. Same packed RGB feeds both, so they cannot disagree.
                        terminal: ColoredBox(
                          color: Color(0xFF000000 | terminalTheme.background),
                          child: TerminalView(
                            _engine,
                            key: _terminalViewKey,
                            controller: _controller,
                            theme: terminalTheme,
                            // Without this the view falls back to TerminalStyle.defaults(),
                            // whose family is 'monospace' — a fontconfig generic that iOS
                            // cannot resolve, so glyphs come from the proportional system
                            // face while cells are sized from that same face's 'W'
                            // advance. Narrow glyphs then float in oversized cells. The
                            // desktop terminal has always passed this; the mirror did not.
                            textStyle: appTerminalTextStyle(context),
                            autofocus: true,
                            // Zero padding so the grid fills the full phone width; the
                            // resolver's sub-cell remainder is the only inset left.
                            padding: EdgeInsets.zero,
                            onPtyResize: cubit.sendResize,
                          ),
                        ),
                        // A phone has no Ctrl+Shift+C and no right-click menu, so the
                        // touch selection a long press starts needs its own exit: the
                        // chip appears while a selection is live and copies it out.
                        overlay: ListenableBuilder(
                          listenable: _controller,
                          builder: (context, _) => _controller.selectionActive
                              ? MirrorSelectionBar(onCopy: _copySelection)
                              : const SizedBox.shrink(),
                        ),
                      ),
                    );
                  },
                ),
              ),
              // The chat view brings its own composer; the terminal toolbar's
              // keys and media shortcuts only make sense over the grid.
              ValueListenableBuilder<bool>(
                valueListenable: _chatMode,
                builder: (context, isChat, child) => isChat
                    ? const SizedBox.shrink()
                    : AbsorbPointer(absorbing: offline, child: child!),
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider.value(value: _toolbar),
                    BlocProvider.value(value: _voice),
                    BlocProvider.value(value: _upload),
                  ],
                  child: MobileBottomSlot(
                    controller: _composerText,
                    focusNode: _composerFocus,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
