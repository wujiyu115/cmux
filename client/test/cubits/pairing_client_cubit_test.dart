import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/services/pairing/agent_notice_message.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/services/pairing/pairing_offer.dart';
import 'package:teampilot/services/pairing/pairing_upload_sender.dart';
import 'package:teampilot/services/pairing/upload_source.dart';

/// Hand-rolled fake so the cubit runs its full flow without a real socket.
class _FakePairingClient extends PairingClient {
  _FakePairingClient({
    this.result = const PairingAuthResult(
      deviceId: 'device-1',
      hostName: 'My Desktop',
      deviceToken: 'token-1',
    ),
    this.sessions = const [],
    this.workspaces = const [],
    this.connectError,
    this.activateError,
    this.activateResult = const PairingActivateResult(
      catalogId: 'ws:p1',
      cols: 80,
      rows: 24,
    ),
  });

  final PairingAuthResult result;
  final List<PairingSessionSummary> sessions;
  List<PairingWorkspaceNode> workspaces;
  final Object? connectError;
  final Object? activateError;
  final PairingActivateResult activateResult;

  final _logCtrl = StreamController<String>.broadcast();
  final _stageCtrl = StreamController<PairingStageEvent>.broadcast();
  final _changedCtrl = StreamController<void>.broadcast();
  final _agentNoticeCtrl = StreamController<PairingAgentNotice>.broadcast();
  final _disconnectedCtrl = StreamController<void>.broadcast();
  final List<(int, Uint8List)> sentInput = [];
  final List<(int, int, int)> sentResize = [];
  final List<(int, String, Uint8List)> uploads = [];
  String uploadPath = '/home/me/pics/photo.png';
  final List<int> unsubscribed = [];
  int listWorkspacesCalls = 0;
  Completer<void>? listingGate;
  Completer<void>? subscriptionGate;
  bool closed = false;

  /// (folderPath, title, groupId, targetId)
  final List<(String, String?, String?, String?)> createdWorkspaces = [];
  final List<String> createdGroups = [];

  /// Sentinel, not null: these distinguish "never called" from "called with
  /// null", and null is the meaningful value for both.
  String? lastBrowsePath = 'unset';
  String? lastBrowseTargetId = 'unset';

  void pushSessionsChanged() => _changedCtrl.add(null);

  void pushAgentNotice(PairingAgentNotice notice) =>
      _agentNoticeCtrl.add(notice);

  /// What the resume probe should report. [pingGate], when set, parks the
  /// probe's answer until the test completes it, so a socket-death event can
  /// be flushed mid-probe.
  bool pingSucceeds = true;
  Completer<bool>? pingGate;
  int pingCalls = 0;

  @override
  Future<bool> ping() async {
    pingCalls++;
    final gate = pingGate;
    if (gate != null) return gate.future;
    return pingSucceeds;
  }

  /// Whether the cubit still holds its agent-notice subscription. The fake's
  /// controller is closed by [close], so "did the cubit cancel?" has to be read
  /// off the listener count rather than by pushing after teardown.
  bool get agentNoticeHasListener => _agentNoticeCtrl.hasListener;

  /// When set, `terminal.subscribe` throws — the host's `no such session` for a
  /// pane that died between the notification and the tap.
  Object? subscribeError;

  @override
  Stream<String> get log => _logCtrl.stream;

  @override
  Stream<PairingStageEvent> get stages => _stageCtrl.stream;

  @override
  Stream<void> get sessionsChanged => _changedCtrl.stream;

  @override
  Stream<PairingAgentNotice> get agentNotices => _agentNoticeCtrl.stream;

  @override
  Stream<void> get disconnected => _disconnectedCtrl.stream;

  /// Simulates the socket dying on its own (unanswered keepalive / FIN).
  void pushDisconnected() => _disconnectedCtrl.add(null);

  bool get disconnectedHasListener => _disconnectedCtrl.hasListener;

  @override
  Future<PairingAuthResult> connect({
    required List<String> wsUrls,
    required String token,
    required String hostPublicKeyB64,
    String? deviceId,
    String deviceName = 'Mobile device',
  }) async {
    _logCtrl.add('Connecting…');
    // Mirrors the real client's stage emissions so the cubit's rail state and
    // failure attribution are exercised.
    _stage(PairingStage.connect, PairingStageStatus.active);
    if (connectError != null) throw connectError!;
    _stage(PairingStage.connect, PairingStageStatus.done);
    _stage(PairingStage.secureChannel, PairingStageStatus.active);
    _stage(PairingStage.secureChannel, PairingStageStatus.done);
    _stage(PairingStage.authenticate, PairingStageStatus.active);
    _stage(PairingStage.authenticate, PairingStageStatus.done);
    connectedUrl = wsUrls.isEmpty ? null : wsUrls.first;
    return result;
  }

  void _stage(PairingStage stage, PairingStageStatus status) =>
      _stageCtrl.add(PairingStageEvent(stage, status));

  @override
  Future<List<PairingSessionSummary>> listSessions() async => sessions;

  /// What `workspace.list` advertises as the desktop's machines. Empty by
  /// default — the shape a desktop that predates machine selection sends.
  List<PairingTarget> targets = const [];

  @override
  Future<PairingWorkspaceListing> listWorkspaces() async {
    listWorkspacesCalls++;
    if (listingGate case final gate?) await gate.future;
    return PairingWorkspaceListing(
      workspaces: workspaces,
      groups: const [],
      targets: targets,
    );
  }

  @override
  Future<PairingDirListing> browseDir({String? path, String? targetId}) async {
    lastBrowsePath = path;
    lastBrowseTargetId = targetId;
    return const PairingDirListing(
      path: '/home/me',
      parent: '/home',
      dirs: ['a', 'b'],
    );
  }

  @override
  Future<String> createWorkspace({
    required String folderPath,
    String? title,
    String? groupId,
    String? targetId,
  }) async {
    createdWorkspaces.add((folderPath, title, groupId, targetId));
    return 'ws-new';
  }

  /// When set, `group.create` throws this instead of succeeding — how a host
  /// that does not know the method behaves.
  String? createGroupError;

  @override
  Future<String> createGroup(String name) async {
    final failure = createGroupError;
    if (failure != null) throw Exception(failure);
    createdGroups.add(name);
    return 'g-new';
  }

  final List<String> deletedWorkspaces = [];

  /// When set, `workspace.delete` throws this instead of succeeding — how a
  /// host that predates the method answers.
  String? deleteWorkspaceError;

  @override
  Future<void> deleteWorkspace(String workspaceId) async {
    final failure = deleteWorkspaceError;
    if (failure != null) throw Exception(failure);
    deletedWorkspaces.add(workspaceId);
  }

  final List<String> closedTerminals = [];

  String? closeTerminalError;

  @override
  Future<void> closeTerminal(String paneId) async {
    final failure = closeTerminalError;
    if (failure != null) throw Exception(failure);
    closedTerminals.add(paneId);
  }

  /// What `chat.read` should answer, and how it should fail when it does.
  PairingChatView chatViewResult = const PairingChatView.terminal();
  Object? chatViewError;
  int chatViewCalls = 0;

  @override
  Future<PairingChatView> chatView(String catalogId) async {
    chatViewCalls++;
    final error = chatViewError;
    if (error != null) throw error;
    return chatViewResult;
  }

  @override
  Future<PairingActivateResult> activateSession({
    required String workspaceId,
    String? paneId,
  }) async {
    if (activateError != null) throw activateError!;
    return activateResult;
  }

  final List<String> subscribed = [];
  final pendingPanel = Completer<Map<String, Object?>>();
  @override
  Future<Map<String, Object?>> workbench(
    int sub,
    String action,
    Map<String, Object?> arguments,
  ) => pendingPanel.future;

  @override
  Future<PairingSubscription> subscribe(String catalogId) async {
    subscribed.add(catalogId);
    if (subscriptionGate case final gate?) await gate.future;
    if (subscribeError != null) throw subscribeError!;
    final controller = StreamController<Uint8List>.broadcast();
    addTearDown(controller.close);
    return PairingSubscription(42, controller);
  }

  @override
  void unsubscribe(int sub) => unsubscribed.add(sub);

  @override
  void sendInput(int sub, Uint8List data) => sentInput.add((sub, data));

  @override
  void sendResize(int sub, int cols, int rows) =>
      sentResize.add((sub, cols, rows));

  @override
  Future<String> uploadFile({
    required int sub,
    required String filename,
    required UploadSource source,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploads.add((sub, filename, await source.read(source.length)));
    return uploadPath;
  }

  @override
  Future<void> close() async {
    closed = true;
    if (!_logCtrl.isClosed) await _logCtrl.close();
    if (!_stageCtrl.isClosed) await _stageCtrl.close();
    if (!_changedCtrl.isClosed) await _changedCtrl.close();
    if (!_agentNoticeCtrl.isClosed) await _agentNoticeCtrl.close();
    if (!_disconnectedCtrl.isClosed) await _disconnectedCtrl.close();
  }
}

PairingWorkspaceNode _wsNode({
  String id = 'wsA',
  List<PairingSessionNode> panes = const [],
}) => PairingWorkspaceNode(workspaceId: id, title: 'Workspace A', panes: panes);

PairingOffer _makeOffer() => const PairingOffer(
  version: 1,
  wsUrls: ['ws://192.168.1.9:5555/pair/ws'],
  token: 'code',
  hostPublicKeyB64: 'PK',
  expiresAtMs: 0,
);

void main() {
  group('PairingClientCubit', () {
    test('loadPairedDesktops seeds the state list', () async {
      final settings = InMemoryPairingSettingsRepository(
        pairedDesktops: const [
          PairedDesktop(
            id: 'd1',
            name: 'Home',
            wsUrls: ['ws://x'],
            hostPublicKeyB64: 'pk',
            deviceToken: 't',
          ),
        ],
      );
      final cubit = PairingClientCubit(settings: settings);
      addTearDown(cubit.close);
      await cubit.loadPairedDesktops();
      expect(cubit.state.pairedDesktops, hasLength(1));
      expect(cubit.state.pairedDesktops.single.name, 'Home');
    });

    test(
      'happy path: idle → confirming → connected, persists desktop',
      () async {
        final settings = InMemoryPairingSettingsRepository();
        final fake = _FakePairingClient(
          result: const PairingAuthResult(
            deviceId: 'device-1',
            hostName: 'My Desktop',
            deviceToken: 'token-1',
          ),
          workspaces: [
            _wsNode(
              panes: const [
                PairingSessionNode(
                  workspaceId: 'wsA',
                  title: 'shell',
                  subtitle: '',
                  live: true,
                  paneId: 'p1',
                  catalogId: 'ws:p1',
                ),
              ],
            ),
          ],
        );
        final cubit = PairingClientCubit(
          settings: settings,
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);

        cubit.beginPairing(_makeOffer());
        expect(cubit.state.phase, PairingClientPhase.confirmAwaiting);

        final phases = expectLater(
          cubit.stream.map((s) => s.phase),
          emitsThrough(PairingClientPhase.connected),
        );
        await cubit.confirmPairing();
        await phases;

        expect(cubit.state.phase, PairingClientPhase.connected);
        expect(cubit.state.activeHostName, 'My Desktop');
        expect(cubit.state.workspaces, hasLength(1));
        expect(cubit.state.workspaces.single.panes, hasLength(1));
        expect(cubit.state.pendingOffer, isNull);

        final saved = await settings.loadPairedDesktops();
        expect(saved, hasLength(1));
        expect(saved.single.id, 'device-1');
        expect(saved.single.deviceToken, 'token-1');
      },
    );

    test('connect failure moves to error phase and logs it', () async {
      final settings = InMemoryPairingSettingsRepository();
      final fake = _FakePairingClient(connectError: Exception('boom'));
      final cubit = PairingClientCubit(
        settings: settings,
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      expect(cubit.state.phase, PairingClientPhase.error);
      expect(cubit.state.error, contains('boom'));
      expect(cubit.state.logs.any((l) => l.contains('Error')), isTrue);
      expect(fake.closed, isTrue);
      expect(await settings.loadPairedDesktops(), isEmpty);
    });

    test('a successful connect walks every stage to done', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      expect(cubit.state.stageStatuses, PairingClientState.idleStages);

      await cubit.confirmPairing();
      await Future<void>.delayed(Duration.zero);

      expect(
        cubit.state.stageStatuses,
        List.filled(PairingStage.values.length, PairingStageStatus.done),
      );
      expect(cubit.state.activeHostUrl, 'ws://192.168.1.9:5555/pair/ws');
    });

    test('a thrown connect fails the stage that was in flight', () async {
      final fake = _FakePairingClient(connectError: Exception('no route'));
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      await Future<void>.delayed(Duration.zero);

      expect(
        cubit.state.stageStatuses[PairingStage.connect.index],
        PairingStageStatus.fail,
      );
      // Later stages never started, so they stay untouched.
      expect(
        cubit.state.stageStatuses[PairingStage.authenticate.index],
        PairingStageStatus.idle,
      );
    });

    test('workspace pins are local to a pairing, survive reconnect and serialize concurrent edits', () async {
      final settings = InMemoryPairingSettingsRepository();
      final cubit = PairingClientCubit(
        settings: settings,
        clientFactory: () => _FakePairingClient(
          workspaces: const [
            PairingWorkspaceNode(workspaceId: 'a', title: 'A'),
            PairingWorkspaceNode(workspaceId: 'b', title: 'B'),
          ],
        ),
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      final initial = cubit.state.pairedDesktops.single;
      final legacy = initial.toJson()..remove('newTabMode');
      expect(PairedDesktop.fromJson(legacy)!.newTabMode, PaneMode.chat);
      expect(await cubit.toggleWorkspacePin('unknown'), isFalse);
      expect(
        await Future.wait([
          cubit.toggleWorkspacePin('a'),
          cubit.toggleWorkspacePin('b'),
          cubit.setNewTabMode(PaneMode.terminal),
        ]),
        [true, true, true],
      );
      final stored = (await settings.loadPairedDesktops()).single;
      expect(
        PairedDesktop.fromJson(stored.toJson())!.newTabMode,
        PaneMode.terminal,
      );
      expect(PairedDesktop.fromJson(stored.toJson())!.pinnedWorkspaceIds, {
        'a',
        'b',
      });
      expect(
        PairedDesktop.fromJson(initial.toJson())!.pinnedWorkspaceIds,
        isEmpty,
      );
      await cubit.connectToDesktop(
        const PairedDesktop(
          id: 'other',
          name: 'Other',
          wsUrls: ['ws://other'],
          hostPublicKeyB64: 'other-key',
          deviceToken: 'other-token',
        ),
      );
      expect(cubit.pinnedWorkspaceIds, isEmpty);
      expect(cubit.newTabMode, PaneMode.chat);
      await cubit.connectToDesktop(initial);
      expect(cubit.newTabMode, PaneMode.terminal);
      expect(await cubit.setNewTabMode(PaneMode.chat), isTrue);
      expect(cubit.newTabMode, PaneMode.chat);
      expect(cubit.pinnedWorkspaceIds, {'a', 'b'});
      await cubit.toggleWorkspacePin('b');
      expect(cubit.pinnedWorkspaceIds, {'a'});
    });

    test('both connect paths stamp lastConnectedAt', () async {
      final settings = InMemoryPairingSettingsRepository();
      final cubit = PairingClientCubit(
        settings: settings,
        clientFactory: _FakePairingClient.new,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      final firstStamp =
          (await settings.loadPairedDesktops()).single.lastConnectedAt;
      expect(firstStamp, isNotNull);

      final stored = cubit.state.pairedDesktops.single.copyWith(
        lastConnectedAt: DateTime(2020),
      );
      await settings.savePairedDesktops([stored]);
      await cubit.connectToDesktop(stored);

      final reconnected = (await settings.loadPairedDesktops()).single;
      expect(reconnected.lastConnectedAt!.isAfter(DateTime(2020)), isTrue);
    });

    test('reconnect names the host before the handshake finishes', () async {
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => _FakePairingClient(connectError: Exception('x')),
      );
      addTearDown(cubit.close);

      await cubit.connectToDesktop(
        const PairedDesktop(
          id: 'd1',
          name: 'Studio',
          wsUrls: ['ws://x'],
          hostPublicKeyB64: 'pk',
          deviceToken: 't',
        ),
      );

      expect(cubit.state.activeHostName, 'Studio');
    });

    test('retry after a failed reconnect redials the same desktop', () async {
      final desktop = const PairedDesktop(
        id: 'd1',
        name: 'Studio',
        wsUrls: ['ws://x'],
        hostPublicKeyB64: 'pk',
        deviceToken: 't',
      );
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => _FakePairingClient(connectError: Exception('x')),
      );
      addTearDown(cubit.close);

      await cubit.connectToDesktop(desktop);
      expect(cubit.state.phase, PairingClientPhase.error);

      // The retry button's call: no offer survives a reconnect-path failure,
      // so this must fall back to redialing rather than returning silently.
      final dials = expectLater(
        cubit.stream.map((s) => s.phase),
        emitsThrough(PairingClientPhase.confirmConnecting),
      );
      await cubit.confirmPairing();
      await dials;

      expect(cubit.state.phase, PairingClientPhase.error);
      expect(cubit.state.activeHostName, 'Studio');
      expect(cubit.state.logs.where((l) => l.contains('Error')), isNotEmpty);
    });

    test(
      'retry after a failed reconnect connects when the host answers',
      () async {
        const desktop = PairedDesktop(
          id: 'd1',
          name: 'Studio',
          wsUrls: ['ws://x'],
          hostPublicKeyB64: 'pk',
          deviceToken: 't',
        );
        // First dial fails, every later one succeeds — the "host came back"
        // shape the retry button exists for.
        var dial = 0;
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => dial++ == 0
              ? _FakePairingClient(connectError: Exception('down'))
              : _FakePairingClient(),
        );
        addTearDown(cubit.close);

        await cubit.connectToDesktop(desktop);
        expect(cubit.state.phase, PairingClientPhase.error);

        await cubit.confirmPairing();

        expect(cubit.state.phase, PairingClientPhase.connected);
      },
    );

    test('retry with no offer and no attempted desktop is a no-op', () async {
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
      );
      addTearDown(cubit.close);

      // Error with no offer and no _lastDesktop: nothing to redial, and the
      // call must not emit or throw.
      cubit.emit(
        const PairingClientState(
          phase: PairingClientPhase.error,
          error: 'boom',
        ),
      );
      final before = cubit.state;
      await cubit.confirmPairing();

      expect(identical(cubit.state, before), isTrue);
    });

    test('restoreDesktop puts back a removed desktop once', () async {
      const desktop = PairedDesktop(
        id: 'd1',
        name: 'Home',
        wsUrls: ['ws://x'],
        hostPublicKeyB64: 'pk',
        deviceToken: 't',
      );
      final settings = InMemoryPairingSettingsRepository(
        pairedDesktops: const [desktop],
      );
      final cubit = PairingClientCubit(settings: settings);
      addTearDown(cubit.close);
      await cubit.loadPairedDesktops();

      await cubit.removeDesktop('d1');
      expect(await settings.loadPairedDesktops(), isEmpty);

      await cubit.restoreDesktop(desktop);
      await cubit.restoreDesktop(desktop);

      expect(cubit.state.pairedDesktops, hasLength(1));
      expect((await settings.loadPairedDesktops()).single.id, 'd1');
    });

    test(
      'openSession enters mirroring; input/resize forward to the client',
      () async {
        final fake = _FakePairingClient();
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);

        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        await cubit.openSession('ws:p1');

        expect(cubit.state.phase, PairingClientPhase.mirroring);
        expect(cubit.state.activeCatalogId, 'ws:p1');
        expect(cubit.activeSubscription, isNotNull);

        cubit.sendInput([104, 105]);
        cubit.sendResize(120, 40);
        expect(fake.sentInput.single.$1, 42);
        expect(fake.sentInput.single.$2, Uint8List.fromList([104, 105]));
        expect(fake.sentResize.single, (42, 120, 40));
      },
    );

    test(
      'switching panels releases the previous mirror and ignores its late response',
      () async {
        final fake = _FakePairingClient();
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        await cubit.openSession('ws:one');
        final pending = cubit.workbench('ws:one', 'files');
        await cubit.openSession('ws:two');
        expect(fake.unsubscribed, [42]);
        expect(cubit.state.activeCatalogId, 'ws:two');
        fake.pendingPanel.complete({'text': 'old'});
        await expectLater(pending, throwsStateError);
        await expectLater(
          cubit.workbench('ws:one', 'rename'),
          throwsStateError,
        );
        await cubit.openSession('ws:two');
        expect(fake.subscribed, ['ws:one', 'ws:two']);
      },
    );

    test(
      'switching agents keeps drafts in their own session and rejects stale sources',
      () async {
        final fake = _FakePairingClient();
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        await cubit.openSession('ws:one');
        cubit.chatDrafts.save('ws:one', (text: 'keep', files: const []));
        final launching = cubit.switchChatAgent('ws:one', 'pi', launch: true);
        fake.pendingPanel.complete({'catalogId': 'ws:two'});
        expect(await launching, isTrue);
        expect(cubit.chatDrafts.take('ws:two'), isNull);
        expect(
          await cubit.switchChatAgent('ws:one', 'ws:other', launch: false),
          isFalse,
        );
        expect(
          await cubit.switchChatAgent('ws:two', 'ws:one', launch: false),
          isTrue,
        );
        expect(cubit.chatDrafts.take('ws:one')?.text, 'keep');
        expect(fake.subscribed, ['ws:one', 'ws:two', 'ws:one']);
        expect(fake.sentInput, isEmpty);
      },
    );

    test('chatView reports the mode and rows the host answers with', () async {
      final fake = _FakePairingClient()
        ..chatViewResult = const PairingChatView(
          isChat: true,
          transcript: ChatTranscriptSnapshot(rows: [], family: 'claude'),
        );
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      await cubit.openSession('ws:p1');

      final view = await cubit.chatView();
      expect(view?.isChat, isTrue);
      expect(view?.transcript?.family, 'claude');
      expect(fake.chatViewCalls, 1);
    });

    test('a dropped socket does not latch chat mode off forever', () async {
      final fake = _FakePairingClient()
        ..chatViewError = Exception('Connection closed');
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      await cubit.openSession('ws:p1');

      expect(await cubit.chatView(), isNull);

      // The connection came back: the next poll must ask again, or a pane that
      // flipped to chat after the blip would never be shown as chat.
      fake
        ..chatViewError = null
        ..chatViewResult = const PairingChatView(
          isChat: true,
          transcript: ChatTranscriptSnapshot(rows: []),
        );
      expect((await cubit.chatView())?.isChat, isTrue);
      expect(fake.chatViewCalls, 2);
    });

    test(
      'an unknown-method answer latches, so an old host is asked once',
      () async {
        final fake = _FakePairingClient()
          ..chatViewError = Exception('unknown method: chat.read');
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);

        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        await cubit.openSession('ws:p1');

        expect(await cubit.chatView(), isNull);
        fake.chatViewError = null;
        expect(await cubit.chatView(), isNull);
        expect(fake.chatViewCalls, 1);
      },
    );

    test('leaveMirror unsubscribes and returns to connected', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      await cubit.openSession('ws:p1');
      cubit.leaveMirror();

      expect(cubit.state.phase, PairingClientPhase.connected);
      expect(cubit.state.activeCatalogId, isNull);
      expect(cubit.activeSubscription, isNull);
      expect(fake.unsubscribed, [42]);
    });

    test('cancel disposes the client and returns to idle', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      await cubit.cancel();

      expect(cubit.state.phase, PairingClientPhase.idle);
      expect(cubit.state.pendingOffer, isNull);
      expect(fake.closed, isTrue);
    });

    test('activateAndOpen: live node mirrors directly (no activate)', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      await cubit.activateAndOpen(
        const PairingSessionNode(
          workspaceId: 'wsA',
          title: 'shell',
          subtitle: '',
          live: true,
          paneId: 'p1',
          catalogId: 'ws:p1',
        ),
      );

      expect(cubit.state.phase, PairingClientPhase.mirroring);
      expect(cubit.state.activeCatalogId, 'ws:p1');
      expect(cubit.state.activatingKey, isNull);
    });

    test('activateAndOpen: dormant node activates then mirrors', () async {
      final fake = _FakePairingClient(
        activateResult: const PairingActivateResult(
          catalogId: 'ws:p2',
          cols: 80,
          rows: 24,
        ),
      );
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      final keys = expectLater(
        cubit.stream.map((s) => s.activatingKey),
        emitsThrough('ws:p2'),
      );
      await cubit.activateAndOpen(
        const PairingSessionNode(
          workspaceId: 'wsA',
          title: 'dead',
          subtitle: '',
          live: false,
          paneId: 'p2',
        ),
      );
      await keys;

      expect(cubit.state.phase, PairingClientPhase.mirroring);
      expect(cubit.state.activeCatalogId, 'ws:p2');
      expect(cubit.state.activatingKey, isNull);
    });

    test(
      'activateAndOpen: failure clears the spinner and raises a notice',
      () async {
        final fake = _FakePairingClient(activateError: Exception('boom'));
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();

        await cubit.activateAndOpen(
          const PairingSessionNode(
            workspaceId: 'wsA',
            title: 'dead',
            subtitle: '',
            live: false,
            paneId: 'p2',
          ),
        );

        expect(cubit.state.phase, PairingClientPhase.connected);
        expect(cubit.state.activatingKey, isNull);
        expect(cubit.state.notice, PairingNotice.activateFailed);
        cubit.clearNotice();
        expect(cubit.state.notice, isNull);
      },
    );

    test('activateAndOpen: host fallback raises a fallback notice', () async {
      final fake = _FakePairingClient(
        activateResult: const PairingActivateResult(
          catalogId: 'ws:p9',
          cols: 80,
          rows: 24,
          fallback: true,
        ),
      );
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      await cubit.activateAndOpen(
        const PairingSessionNode(
          workspaceId: 'wsA',
          title: 'dead',
          subtitle: '',
          live: false,
          paneId: 'p2',
        ),
      );

      expect(cubit.state.phase, PairingClientPhase.mirroring);
      expect(cubit.state.notice, PairingNotice.fallbackOpenedTerminal);
    });

    test(
      'sessionsChanged from the host refreshes the workspace tree',
      () async {
        final fake = _FakePairingClient();
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        expect(fake.listWorkspacesCalls, 1);

        fake.workspaces = [_wsNode()];
        fake.pushSessionsChanged();
        await Future<void>.delayed(Duration.zero);

        expect(fake.listWorkspacesCalls, 2);
        expect(cubit.state.workspaces, hasLength(1));
      },
    );

    test('browseDir forwards the path and returns the listing', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      final result = await cubit.browseDir(path: '/home/me');
      expect(fake.lastBrowsePath, '/home/me');
      expect(result.ok, isTrue);
      expect(result.value!.path, '/home/me');
      expect(result.value!.dirs, ['a', 'b']);
      // No machine chosen: the host is left on its default plane.
      expect(fake.lastBrowseTargetId, isNull);
    });

    test('browseDir forwards the chosen machine', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      await cubit.browseDir(path: '/home/me', targetId: 'wsl:Ubuntu');
      expect(fake.lastBrowseTargetId, 'wsl:Ubuntu');
    });

    test('createGroup forwards the name and refreshes the tree', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      expect(fake.listWorkspacesCalls, 1);

      final result = await cubit.createGroup('Frontend');
      expect(result.value, 'g-new');
      expect(fake.createdGroups, ['Frontend']);
      // Success re-lists so the desktop's new group shows on the phone.
      expect(fake.listWorkspacesCalls, 2);
    });

    test('createWorkspace forwards fields and refreshes the tree', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      expect(fake.listWorkspacesCalls, 1);

      final result = await cubit.createWorkspace(
        folderPath: '/repo/app',
        title: 'App',
        groupId: 'g1',
        targetId: 'wsl:Ubuntu',
      );
      expect(result.value, 'ws-new');
      // targetId rides along: it is what binds the workspace to that machine and
      // decides where its terminal opens.
      expect(fake.createdWorkspaces.single, (
        '/repo/app',
        'App',
        'g1',
        'wsl:Ubuntu',
      ));
      expect(fake.listWorkspacesCalls, 2);
    });

    test('the host machines land in state', () async {
      final fake = _FakePairingClient()
        ..targets = const [
          PairingTarget(id: 'local', label: 'This device', kind: 'local'),
          PairingTarget(id: 'wsl:Ubuntu', label: 'WSL · Ubuntu', kind: 'wsl'),
        ];
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      expect(cubit.state.targets.map((t) => t.id), ['local', 'wsl:Ubuntu']);
      expect(cubit.state.targets.last.label, 'WSL · Ubuntu');
    });

    test('a desktop that advertises no machines leaves targets empty', () async {
      // The stale-desktop shape: the phone must be able to tell "no choice
      // offered" from "local only", because it hides the picker either way but
      // sends a targetId only when the host asked for one.
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      expect(cubit.state.targets, isEmpty);
    });

    test(
      'a refused create carries the host reason, not a bare failure',
      () async {
        // The regression this guards: a stale desktop answers `unknown method:
        // group.create`, and that text is the only thing that tells the user to
        // rebuild rather than retry. It used to reach the connection log only,
        // which is unreachable once connected.
        final fake = _FakePairingClient()..createGroupError = 'unknown method';
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();

        final result = await cubit.createGroup('Frontend');
        expect(result.ok, isFalse);
        expect(result.value, isNull);
        expect(result.error, contains('unknown method'));
      },
    );

    test('creating while disconnected fails without throwing', () async {
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
      );
      addTearDown(cubit.close);

      final result = await cubit.createGroup('Frontend');
      expect(result.ok, isFalse);
      expect(result.error, isNotEmpty);
    });

    test('deleteWorkspace forwards the id and refreshes the tree', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      expect(fake.listWorkspacesCalls, 1);

      final result = await cubit.deleteWorkspace('wsA');
      expect(result.ok, isTrue);
      expect(fake.deletedWorkspaces, ['wsA']);
      expect(fake.listWorkspacesCalls, 2);
    });

    test('closeTerminal forwards the pane id and refreshes the tree', () async {
      final fake = _FakePairingClient();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      expect(fake.listWorkspacesCalls, 1);

      final result = await cubit.closeTerminal('p1');
      expect(result.ok, isTrue);
      expect(fake.closedTerminals, ['p1']);
      expect(fake.listWorkspacesCalls, 2);
    });

    test(
      'a refused delete carries the host reason, not a bare failure',
      () async {
        final fake = _FakePairingClient()
          ..deleteWorkspaceError = 'unknown method: workspace.delete'
          ..closeTerminalError = 'unknown method: terminal.close';
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();

        final result = await cubit.deleteWorkspace('wsA');
        expect(result.ok, isFalse);
        expect(result.error, contains('unknown method'));

        final closeResult = await cubit.closeTerminal('p1');
        expect(closeResult.ok, isFalse);
        expect(closeResult.error, contains('unknown method'));
      },
    );

    test('deleting while disconnected fails without throwing', () async {
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
      );
      addTearDown(cubit.close);

      final workspaceResult = await cubit.deleteWorkspace('wsA');
      expect(workspaceResult.ok, isFalse);
      expect(workspaceResult.error, isNotEmpty);

      final paneResult = await cubit.closeTerminal('p1');
      expect(paneResult.ok, isFalse);
      expect(paneResult.error, isNotEmpty);
    });

    test('removeDesktop drops it from state and storage', () async {
      final settings = InMemoryPairingSettingsRepository(
        pairedDesktops: const [
          PairedDesktop(
            id: 'd1',
            name: 'Home',
            wsUrls: ['ws://x'],
            hostPublicKeyB64: 'pk',
            deviceToken: 't',
          ),
        ],
      );
      final cubit = PairingClientCubit(settings: settings);
      addTearDown(cubit.close);
      await cubit.loadPairedDesktops();
      await cubit.removeDesktop('d1');
      expect(cubit.state.pairedDesktops, isEmpty);
      expect(await settings.loadPairedDesktops(), isEmpty);
    });

    test('uploadMedia without an active mirror throws no_target', () async {
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: _FakePairingClient.new,
      );
      addTearDown(cubit.close);

      expect(
        () => cubit.uploadMedia(
          filename: 'photo.png',
          source: MemoryUploadSource(Uint8List.fromList([1, 2, 3])),
        ),
        throwsA(
          isA<PairingUploadException>().having(
            (e) => e.code,
            'code',
            'no_target',
          ),
        ),
      );
    });

    test(
      'uploadMedia forwards sub, filename, and bytes to the client',
      () async {
        final fake = _FakePairingClient()..uploadPath = '/host/wd/photo.png';
        final cubit = PairingClientCubit(
          settings: InMemoryPairingSettingsRepository(),
          clientFactory: () => fake,
        );
        addTearDown(cubit.close);

        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        await cubit.openSession('ws:p1');

        final bytes = Uint8List.fromList([9, 8, 7]);
        final path = await cubit.uploadMedia(
          filename: 'photo.png',
          source: MemoryUploadSource(bytes),
        );

        expect(path, '/host/wd/photo.png');
        expect(fake.uploads.single.$1, 42);
        expect(fake.uploads.single.$2, 'photo.png');
        expect(fake.uploads.single.$3, bytes);
      },
    );
  });

  group('PairingClientCubit agent notices', () {
    const livePane = PairingSessionNode(
      workspaceId: 'wsA',
      title: 'shell',
      subtitle: '',
      live: true,
      paneId: 'p1',
      catalogId: 'ws:p1',
    );

    _FakePairingClient newFake() => _FakePairingClient(
      workspaces: [
        _wsNode(panes: const [livePane]),
      ],
    );

    Future<(PairingClientCubit, _FakePairingClient, List<PairingAgentNotice>)>
    connected({_FakePairingClient? client}) async {
      final fake = client ?? newFake();
      final received = <PairingAgentNotice>[];
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
        onAgentNotice: received.add,
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      return (cubit, fake, received);
    }

    test('a host push reaches the injected sink', () async {
      final (_, fake, received) = await connected();

      fake.pushAgentNotice(
        const PairingAgentNotice(
          kind: PairingAgentNoticeKind.waiting,
          seatId: 'ws:p1',
          catalogId: 'ws:p1',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(received, hasLength(1));
      expect(received.single.kind, PairingAgentNoticeKind.waiting);
      expect(received.single.catalogId, 'ws:p1');
    });

    test('cancel releases the notice subscription', () async {
      final (cubit, fake, _) = await connected();
      expect(fake.agentNoticeHasListener, isTrue);

      await cubit.cancel();

      expect(fake.agentNoticeHasListener, isFalse);
    });

    test('close releases the notice subscription', () async {
      // The two dispose paths are duplicated; a cancel added to only one of them
      // leaves this listening after teardown.
      final (cubit, fake, _) = await connected();
      expect(fake.agentNoticeHasListener, isTrue);

      await cubit.close();

      expect(fake.agentNoticeHasListener, isFalse);
    });

    test('openMirrorFromNotification mirrors a live pane', () async {
      final (cubit, fake, _) = await connected();

      await cubit.openMirrorFromNotification('ws:p1');

      expect(cubit.state.phase, PairingClientPhase.mirroring);
      expect(cubit.state.activeCatalogId, 'ws:p1');
      expect(fake.subscribed, ['ws:p1']);
    });

    test('openMirrorFromNotification is a no-op while idle', () async {
      final fake = newFake();
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () => fake,
      );
      addTearDown(cubit.close);

      await cubit.openMirrorFromNotification('ws:p1');

      expect(cubit.state.phase, PairingClientPhase.idle);
      expect(fake.subscribed, isEmpty);
    });

    test(
      'openMirrorFromNotification retries the tree once, then gives up',
      () async {
        final fake = _FakePairingClient(workspaces: const []);
        final (cubit, _, _) = await connected(client: fake);
        expect(fake.listWorkspacesCalls, 1);

        await cubit.openMirrorFromNotification('ws:gone');

        // One refresh in case the pane list lagged a `session.changed`, then stop.
        expect(fake.listWorkspacesCalls, 2);
        expect(fake.subscribed, isEmpty);
        expect(cubit.state.phase, PairingClientPhase.connected);
      },
    );

    test('openMirrorFromNotification releases the previous mirror', () async {
      const second = PairingSessionNode(
        workspaceId: 'wsA',
        title: 'other',
        subtitle: '',
        live: true,
        paneId: 'p2',
        catalogId: 'ws:p2',
      );
      final fake = _FakePairingClient(
        workspaces: [
          _wsNode(panes: const [livePane, second]),
        ],
      );
      final (cubit, _, _) = await connected(client: fake);
      await cubit.openSession('ws:p1');

      await cubit.openMirrorFromNotification('ws:p2');

      // The old subscription is dropped rather than leaked (openSession alone
      // would overwrite it).
      expect(fake.unsubscribed, [42]);
      expect(cubit.state.activeCatalogId, 'ws:p2');
    });

    test(
      'openMirrorFromNotification ignores the pane already mirrored',
      () async {
        final (cubit, fake, _) = await connected();
        await cubit.openSession('ws:p1');

        await cubit.openMirrorFromNotification('ws:p1');

        expect(fake.subscribed, ['ws:p1']);
        expect(fake.unsubscribed, isEmpty);
      },
    );

    test('openMirrorFromNotification swallows a refused subscribe', () async {
      final fake = newFake()..subscribeError = Exception('no such session');
      final (cubit, _, _) = await connected(client: fake);

      await cubit.openMirrorFromNotification('ws:p1');

      expect(cubit.state.phase, PairingClientPhase.connected);
      expect(
        cubit.state.logs.any(
          (l) => l.contains('Open from notification failed'),
        ),
        isTrue,
      );
    });
  });

  group('PairingClientCubit reconnect', () {
    const livePane = PairingSessionNode(
      workspaceId: 'wsA',
      title: 'shell',
      subtitle: '',
      live: true,
      paneId: 'p1',
      catalogId: 'ws:p1',
    );

    late List<_FakePairingClient> clients;

    /// Fresh fake per spawn: a reconnect throws the old client away, and the
    /// previous instance has already closed its controllers.
    PairingClientCubit build({
      List<PairingWorkspaceNode> Function(int spawn)? tree,
      void Function(_FakePairingClient client)? onRetry,
    }) {
      clients = [];
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () {
          final fake = _FakePairingClient(
            workspaces:
                tree?.call(clients.length) ??
                [
                  _wsNode(panes: const [livePane]),
                ],
          );
          if (clients.isNotEmpty) onRetry?.call(fake);
          clients.add(fake);
          return fake;
        },
      );
      addTearDown(cubit.close);
      return cubit;
    }

    Future<PairingClientCubit> connected() async {
      final cubit = build();
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      return cubit;
    }

    test(
      'a dropped socket starts reconnecting without leaving the screen',
      () async {
        final cubit = await connected();
        await cubit.openSession('ws:p1');

        clients.last.pushDisconnected();
        await Future<void>.delayed(Duration.zero);

        // The mirror stays up on its last frame; only the flag changes.
        expect(cubit.state.phase, PairingClientPhase.mirroring);
        expect(cubit.state.reconnecting, isTrue);
        expect(cubit.state.notice, PairingNotice.connectionLost);
        // The dead subscription is dropped so input stops pretending to arrive.
        expect(cubit.activeSubscription, isNull);
      },
    );

    test(
      'resume reconnects and rebinds the mirror on a new generation',
      () async {
        final cubit = await connected();
        await cubit.openSession('ws:p1');
        final generationBefore = cubit.state.connectGeneration;

        clients.last.pushDisconnected();
        await Future<void>.delayed(Duration.zero);
        cubit.onAppResumed();
        await Future<void>.delayed(Duration.zero);

        // A death the phone already knows about goes straight to the retry — no
        // probe on a socket that is already known dead.
        expect(clients.first.pingCalls, 0);
        expect(cubit.state.reconnecting, isFalse);
        expect(cubit.state.notice, PairingNotice.reconnected);
        expect(cubit.state.phase, PairingClientPhase.mirroring);
        expect(cubit.state.activeCatalogId, 'ws:p1');
        expect(cubit.activeSubscription, isNotNull);
        // The widget key includes this, so the mirror page remounts onto the new
        // subscription instead of listening to the dead one.
        expect(cubit.state.connectGeneration, greaterThan(generationBefore));
        expect(clients, hasLength(2));
        expect(clients.last.subscribed, ['ws:p1']);
      },
    );

    test(
      'resume drops to the session list when the pane did not survive',
      () async {
        // Second spawn advertises an empty tree: the pane died while away.
        final cubit = build(
          tree: (spawn) => spawn == 0
              ? [
                  _wsNode(panes: const [livePane]),
                ]
              : const [],
          onRetry: (client) =>
              client.subscribeError = Exception('no such session'),
        );
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        await cubit.openSession('ws:p1');

        clients.last.pushDisconnected();
        await Future<void>.delayed(Duration.zero);
        cubit.onAppResumed();
        await Future<void>.delayed(Duration.zero);

        expect(cubit.state.phase, PairingClientPhase.connected);
        expect(cubit.state.activeCatalogId, isNull);
        expect(cubit.state.reconnecting, isFalse);
        expect(clients.last.subscribed, ['ws:p1']);
      },
    );

    test('mirror rebind does not wait on a slow workspace tree', () async {
      final gate = Completer<void>();
      final cubit = build(onRetry: (client) => client.listingGate = gate);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();
      await cubit.openSession('ws:p1');
      clients.first.pushDisconnected();
      await Future<void>.delayed(Duration.zero);
      cubit.retryNow();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.reconnecting, isFalse);
      expect(cubit.activeSubscription, isNotNull);
      expect(clients.last.listWorkspacesCalls, 1);
      gate.complete();
    });

    test(
      'resume and retry coalesce, leaving during a rebind stays out',
      () async {
        final gate = Completer<void>();
        final cubit = build(
          onRetry: (client) => client.subscriptionGate = gate,
        );
        cubit.beginPairing(_makeOffer());
        await cubit.confirmPairing();
        await cubit.openSession('ws:p1');
        clients.first.pushDisconnected();
        await Future<void>.delayed(Duration.zero);
        cubit.retryNow();
        cubit.onAppResumed();
        cubit.retryNow();
        await Future<void>.delayed(Duration.zero);
        expect(clients, hasLength(2));
        expect(cubit.state.reconnecting, isTrue);
        cubit.leaveMirror();
        gate.complete();
        await Future<void>.delayed(Duration.zero);
        expect(cubit.activeSubscription, isNull);
        expect(clients.last.unsubscribed, hasLength(1));
        expect(cubit.state.phase, PairingClientPhase.connected);
      },
    );

    test(
      'a reconnect while merely connected refreshes without a mirror',
      () async {
        final cubit = await connected();

        clients.last.pushDisconnected();
        await Future<void>.delayed(Duration.zero);
        cubit.onAppResumed();
        await Future<void>.delayed(Duration.zero);

        expect(cubit.state.phase, PairingClientPhase.connected);
        expect(cubit.state.reconnecting, isFalse);
        expect(cubit.state.workspaces, hasLength(1));
        expect(clients.last.subscribed, isEmpty);
      },
    );

    test('cancel ends the retry loop for good', () async {
      final cubit = await connected();
      clients.last.pushDisconnected();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.reconnecting, isTrue);

      await cubit.cancel();
      expect(cubit.state.reconnecting, isFalse);
      expect(cubit.state.phase, PairingClientPhase.idle);

      // A later foreground must not resurrect the connection the user dropped.
      cubit.onAppResumed();
      await Future<void>.delayed(Duration.zero);

      expect(clients, hasLength(1));
      expect(cubit.state.phase, PairingClientPhase.idle);
    });

    test('resume probes a healthy connection and keeps it', () async {
      final cubit = await connected();
      await cubit.openSession('ws:p1');
      final generationBefore = cubit.state.connectGeneration;
      final subscriptionBefore = cubit.activeSubscription;

      cubit.onAppResumed();
      await Future<void>.delayed(Duration.zero);

      // The host answered: the connection, the subscription, and the mirror
      // stay exactly as they were — no rebuild, no generation bump.
      expect(clients, hasLength(1));
      expect(clients.last.pingCalls, 1);
      expect(cubit.state.reconnecting, isFalse);
      expect(cubit.state.phase, PairingClientPhase.mirroring);
      expect(cubit.state.connectGeneration, generationBefore);
      expect(cubit.activeSubscription, same(subscriptionBefore));
    });

    test(
      'resume reconnects immediately when the probe hears silence',
      () async {
        final cubit = await connected();
        await cubit.openSession('ws:p1');
        final generationBefore = cubit.state.connectGeneration;
        // The socket died while the process was frozen: no onDone ever arrived,
        // so only the probe's silence betrays it.
        clients.last.pingSucceeds = false;

        cubit.onAppResumed();
        await Future<void>.delayed(Duration.zero);

        expect(clients, hasLength(2));
        expect(cubit.state.reconnecting, isFalse);
        expect(cubit.state.notice, PairingNotice.reconnected);
        expect(cubit.state.phase, PairingClientPhase.mirroring);
        expect(cubit.state.activeCatalogId, 'ws:p1');
        expect(cubit.state.connectGeneration, greaterThan(generationBefore));
        expect(clients.last.subscribed, ['ws:p1']);
      },
    );

    test(
      'a death event flushed mid-probe does not stack a second recovery',
      () async {
        final cubit = await connected();
        await cubit.openSession('ws:p1');
        final gate = Completer<bool>();
        clients.last.pingGate = gate;

        cubit.onAppResumed();
        cubit.onAppResumed();
        expect(clients.first.pingCalls, 1);
        expect(cubit.state.reconnecting, isFalse);
        // A genuine close supersedes the quiet health check.
        clients.last.pushDisconnected();
        await Future<void>.delayed(Duration.zero);
        expect(cubit.state.reconnecting, isTrue);
        expect(cubit.state.phase, PairingClientPhase.mirroring);
        expect(cubit.activeSubscription, isNull);
        cubit.retryNow();
        gate.complete(false);
        await Future<void>.delayed(Duration.zero);

        // The late probe cannot start another recovery.
        expect(
          cubit.state.logs.where((l) => l.contains('Connection lost')).length,
          1,
        );
        expect(clients, hasLength(2));
        expect(cubit.state.reconnecting, isFalse);
        expect(cubit.state.phase, PairingClientPhase.mirroring);
      },
    );

    test(
      'resume while pairing a new host leaves the in-flight flow alone',
      () async {
        final cubit = await connected();

        // Still wants the old connection (wantsConnection stays true) but is
        // mid-confirm on a new one — a probe would hit the half-open channel and
        // misread it as death.
        cubit.beginPairing(_makeOffer());
        cubit.onAppResumed();
        await Future<void>.delayed(Duration.zero);

        expect(cubit.state.phase, PairingClientPhase.confirmAwaiting);
        expect(clients, hasLength(1));
        expect(clients.last.pingCalls, 0);
        expect(cubit.state.reconnecting, isFalse);
      },
    );

    test('a second drop while already reconnecting does not stack', () async {
      final cubit = await connected();

      clients.last.pushDisconnected();
      clients.last.pushDisconnected();
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.reconnecting, isTrue);
      expect(
        cubit.state.logs.where((l) => l.contains('Connection lost')).length,
        1,
      );
    });

    test('a failed reconnect stays in the reconnecting state', () async {
      // Every spawn after the first refuses, as a desktop that is actually off.
      clients = [];
      final cubit = PairingClientCubit(
        settings: InMemoryPairingSettingsRepository(),
        clientFactory: () {
          final fake = _FakePairingClient(
            workspaces: [
              _wsNode(panes: const [livePane]),
            ],
            connectError: clients.isEmpty ? null : Exception('no route'),
          );
          clients.add(fake);
          return fake;
        },
      );
      addTearDown(cubit.close);
      cubit.beginPairing(_makeOffer());
      await cubit.confirmPairing();

      clients.last.pushDisconnected();
      await Future<void>.delayed(Duration.zero);
      cubit.onAppResumed();
      await Future<void>.delayed(Duration.zero);

      // Still trying — a failed attempt must not land on the error screen, which
      // would make the user re-pair by hand.
      expect(cubit.state.reconnecting, isTrue);
      expect(cubit.state.phase, PairingClientPhase.connected);
      expect(
        cubit.state.logs.any((l) => l.contains('Reconnect failed')),
        isTrue,
      );
    });

    test('close releases the disconnect subscription', () async {
      final cubit = await connected();
      final fake = clients.last;
      expect(fake.disconnectedHasListener, isTrue);

      await cubit.close();

      expect(fake.disconnectedHasListener, isFalse);
    });
  });

  group('PairingClientState.mirroredPaneTitle', () {
    const panes = [
      PairingSessionNode(
        workspaceId: 'wsA',
        title: '编译 release win',
        subtitle: '',
        live: true,
        paneId: 'p1',
        catalogId: 'ws:p1',
      ),
      PairingSessionNode(
        workspaceId: 'wsA',
        title: '',
        subtitle: '',
        live: true,
        paneId: 'p2',
        catalogId: 'ws:p2',
      ),
    ];

    PairingClientState stateFor(String? catalogId) => PairingClientState(
      workspaces: [_wsNode(panes: panes)],
      activeCatalogId: catalogId,
    );

    test('uses the live pane title matching the active catalog id', () {
      expect(stateFor('ws:p1').mirroredPaneTitle, '编译 release win');
    });

    test('falls back to the workspace title for an untitled pane', () {
      expect(stateFor('ws:p2').mirroredPaneTitle, 'Workspace A');
    });

    test('null when nothing is mirrored or the tree lacks the pane', () {
      expect(stateFor(null).mirroredPaneTitle, isNull);
      expect(stateFor('ws:gone').mirroredPaneTitle, isNull);
    });
  });
}
