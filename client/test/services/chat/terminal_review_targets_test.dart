import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_review.dart';
import 'package:teampilot/services/chat/terminal_review_targets.dart';
import 'package:teampilot/services/terminal/terminal_fullscreen_input_channel.dart';
import 'package:teampilot/services/workspace_dnd/terminal_text_sink.dart';

/// Records what the registration hands to a terminal, and fails loudly if the
/// draft ever takes the raw-append path (which is not bracketed/no-submit safe).
class _FakeTerminalSink implements TerminalTextSink {
  final List<String> pasted = [];
  final List<String> appended = [];
  bool failPaste = false;

  @override
  void appendText(String text) => appended.add(text);

  @override
  Future<void> pasteWithoutSubmit(String text) async {
    if (failPaste) throw StateError('pty gone');
    pasted.add(text);
  }
}

/// Mirrors what [TerminalInputController.pasteWithoutSubmit] writes to the PTY:
/// one bracketed-paste chunk with no trailing CR.
class _BracketedPasteSink implements TerminalTextSink {
  final List<String> writes = [];
  late final TerminalFullscreenInputChannel _channel =
      TerminalFullscreenInputChannel(writeToPty: writes.add);

  @override
  void appendText(String text) => fail('appendText must not be used');

  @override
  Future<void> pasteWithoutSubmit(String text) => _channel.pasteText(text);
}

void main() {
  group('sanitizeTerminalReviewDraft', () {
    test('keeps multiline text and tabs, normalizes line endings', () {
      expect(sanitizeTerminalReviewDraft('a\r\nb\rc\nd\te'), 'a\nb\nc\nd\te');
    });

    test('drops ESC and other control characters', () {
      const raw = '\x1b[201~\x1b[31mred\x03\x04\x15\x7f\x00ok';
      final sane = sanitizeTerminalReviewDraft(raw);
      expect(sane, '[201~[31mredok');
      expect(sane.contains('\x1b'), isFalse);
    });
  });

  group('TerminalReviewTargetRegistration', () {
    late ChatReviewDrafts channel;
    late _FakeTerminalSink sink;
    late TerminalReviewTargetRegistration registration;
    late bool available;

    setUp(() {
      channel = ChatReviewDrafts();
      sink = _FakeTerminalSink();
      available = true;
      registration = TerminalReviewTargetRegistration(
        workspaceId: 'ws-a',
        paneId: terminalReviewPaneId(owner: 'owner', entryId: 'e1'),
        label: 'Terminal',
        sink: () => sink,
        isAvailable: () => available,
        drafts: channel,
      );
    });

    test('registers one target for its workspace', () {
      registration.register();
      final targets = channel.targetsFor('ws-a');
      expect(targets, hasLength(1));
      expect(targets.single.paneId, registration.paneId);
      expect(targets.single.label, 'Terminal');
      expect(channel.targetsFor('ws-b'), isEmpty);
      expect(registration.isRegistered, isTrue);
    });

    test('repeated register does not duplicate the pane', () {
      registration
        ..register()
        ..register()
        ..register();
      expect(channel.targetsFor('ws-a'), hasLength(1));
    });

    test('delivers to the terminal sink without submitting', () async {
      registration.register();
      final result = channel.deliver(
        workspaceId: 'ws-a',
        text: 'please fix line 2',
        paneId: registration.paneId,
      );

      expect(result.isOk, isTrue);
      expect(result.target?.paneId, registration.paneId);
      expect(sink.pasted, ['please fix line 2']);
      expect(sink.appended, isEmpty);
    });

    test('rejects a delivery from another workspace', () async {
      registration.register();
      final result = channel.deliver(
        workspaceId: 'ws-b',
        text: 'cross workspace',
        paneId: registration.paneId,
      );

      expect(result.status, ChatReviewDeliveryStatus.crossWorkspace);
      expect(sink.pasted, isEmpty);
      expect(sink.appended, isEmpty);
    });

    test('multiline draft stays staged inside a bracketed paste', () async {
      final bracketed = _BracketedPasteSink();
      final reg = TerminalReviewTargetRegistration(
        workspaceId: 'ws-a',
        paneId: 'terminal-multiline',
        label: 'Terminal',
        sink: () => bracketed,
        drafts: channel,
      )..register();

      const draft = 'line one\r\nline two\nline three\x1b[201~\nrm -rf /';
      final result = channel.deliver(
        workspaceId: 'ws-a',
        text: draft,
        paneId: reg.paneId,
      );
      await Future<void>.delayed(Duration.zero);

      expect(result.isOk, isTrue);
      expect(bracketed.writes, hasLength(1));
      final written = bracketed.writes.single;
      expect(written, startsWith('\x1B[200~'));
      expect(written, endsWith('\x1B[201~'));
      // No standalone CR and no escape sequence that could close the paste:
      // every ESC byte belongs to the wrapper's two markers.
      expect(written.contains('\r'), isFalse);
      expect('\x1B'.allMatches(written).length, 2);
      expect(
        written,
        contains('line one\nline two\nline three[201~\nrm -rf /'),
      );
      // Nothing after the closing marker, so the shell executes nothing.
      expect(written.substring(written.length - 6), '\x1B[201~');
    });

    test('update repoints the target and drops the old workspace', () {
      registration.register();
      registration.update(workspaceId: 'ws-c', label: 'Build shell');

      final moved = channel.targetsFor('ws-c');
      expect(moved, hasLength(1));
      expect(moved.single.label, 'Build shell');
      expect(channel.targetsFor('ws-a'), isEmpty);

      final stale = channel.deliver(
        workspaceId: 'ws-a',
        text: 'old workspace',
        paneId: registration.paneId,
      );
      expect(stale.status, ChatReviewDeliveryStatus.crossWorkspace);
      expect(sink.pasted, isEmpty);

      final ok = channel.deliver(
        workspaceId: 'ws-c',
        text: 'new workspace',
        paneId: registration.paneId,
      );
      expect(ok.isOk, isTrue);
      expect(sink.pasted, ['new workspace']);
    });

    test('update is a no-op before register and after dispose', () {
      registration.update(workspaceId: 'ws-b', label: 'B');
      expect(channel.targetsFor('ws-b'), isEmpty);
      expect(registration.workspaceId, 'ws-b');

      registration.register();
      expect(channel.targetsFor('ws-b'), hasLength(1));

      registration.dispose();
      registration.update(workspaceId: 'ws-a', label: 'A');
      expect(channel.targetsFor('ws-a'), isEmpty);
      expect(channel.targetsFor('ws-b'), isEmpty);
    });

    test('dispose unregisters and invalidates stale target references', () {
      registration.register();
      final staleTarget = channel.targetsFor('ws-a').single;

      registration.dispose();

      expect(channel.targetsFor('ws-a'), isEmpty);
      expect(registration.isRegistered, isFalse);
      expect(
        () => staleTarget.applyDraft('late draft'),
        throwsA(isA<StateError>()),
      );
      final result = channel.deliver(
        workspaceId: 'ws-a',
        text: 'after dispose',
        paneId: registration.paneId,
      );
      expect(result.status, ChatReviewDeliveryStatus.unknownTarget);
      expect(
        channel
            .deliverToCurrentSession(workspaceId: 'ws-a', text: 'after dispose')
            .status,
        ChatReviewDeliveryStatus.noTarget,
      );
      expect(sink.pasted, isEmpty);
    });

    test('disposal of an older handle never removes a newer registration', () {
      final first = TerminalReviewTargetRegistration(
        workspaceId: 'ws-a',
        paneId: 'terminal-shared',
        label: 'Old',
        sink: () => sink,
        drafts: channel,
      )..register();
      final second = TerminalReviewTargetRegistration(
        workspaceId: 'ws-a',
        paneId: 'terminal-shared',
        label: 'New',
        sink: () => sink,
        drafts: channel,
      )..register();

      expect(channel.targetsFor('ws-a'), hasLength(1));
      first.dispose();
      final targets = channel.targetsFor('ws-a');
      expect(targets, hasLength(1));
      expect(targets.single.label, 'New');
      second.dispose();
      expect(channel.targetsFor('ws-a'), isEmpty);
    });

    test('unavailable terminal refuses the draft as noTarget', () {
      registration.register();
      available = false;

      final result = channel.deliver(
        workspaceId: 'ws-a',
        text: 'stale pane',
        paneId: registration.paneId,
      );

      expect(result.status, ChatReviewDeliveryStatus.noTarget);
      expect(sink.pasted, isEmpty);
    });

    test('empty draft is rejected before touching the terminal', () {
      registration.register();
      final result = channel.deliver(
        workspaceId: 'ws-a',
        text: '   ',
        paneId: registration.paneId,
      );

      expect(result.status, ChatReviewDeliveryStatus.emptyDraft);
      expect(sink.pasted, isEmpty);
    });

    test('a failing sink never throws out of applyDraft', () async {
      registration.register();
      sink.failPaste = true;

      expect(
        () => channel.deliver(
          workspaceId: 'ws-a',
          text: 'boom',
          paneId: registration.paneId,
        ),
        returnsNormally,
      );
      await Future<void>.delayed(Duration.zero);
      registration.dispose();
    });
  });
}
