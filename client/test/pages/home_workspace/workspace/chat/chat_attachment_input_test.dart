import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/chat_attachment_import.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/compose/compose_image_clipboard.dart';
import 'package:teampilot/services/workspace_dnd/path_namespace.dart';
import 'package:teampilot/services/workspace_dnd/workspace_file_ref.dart';
import 'package:teampilot/widgets/workspace_dnd/workspace_file_drop_region.dart';

import '../../../../support/in_memory_filesystem.dart';

final _png = ComposeImageClipboardPayload(
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEklEQVR4nGNkYPjPwMDAxAAGAAsfAQMU4wsAAAAAAElFTkSuQmCC',
  ),
  extension: 'png',
);

class _Clipboard implements ComposeImageClipboardReader {
  int reads = 0;
  Future<ComposeImageClipboardPayload?> Function() read = () async => _png;

  @override
  Future<ComposeImageClipboardPayload?> readImageBytes() {
    reads++;
    return read();
  }

  @override
  Future<List<String>> readImageFilePaths() => fail('Never open pasted paths');
}

const _native = ChatTranscriptSnapshot(
  controls: ChatControls(ready: true, files: true, images: true),
);

void main() {
  late InMemoryFilesystem fs;
  late _Clipboard clipboard;
  late ValueNotifier<ChatTranscriptSnapshot> transcript;
  late List<String> calls;
  setUp(() {
    fs = InMemoryFilesystem(pathContext: p.context);
    clipboard = _Clipboard();
    calls = [];
    transcript = ValueNotifier(_native);
    addTearDown(transcript.dispose);
  });

  Widget host({
    ValueNotifier<ChatTranscriptSnapshot>? source,
    bool active = true,
  }) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body: TickerMode(
        enabled: active,
        child: ChatTranscriptPane(
          transcript: source ?? transcript,
          attachmentImport: ChatAttachmentImport(
            clipboard: clipboard,
            hostFilesystem: fs,
          ),
          canSend: true,
          onAction: (action, value, _) {
            expect(action, 'attach');
            calls.add(value);
            return true;
          },
        ),
      ),
    ),
  );

  Future<void> paste(WidgetTester tester) async {
    final key = defaultTargetPlatform == TargetPlatform.macOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(key);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(key);
    await tester.pump();
  }

  testWidgets(
    'paste previews an image and leaves text untouched until send',
    (tester) async {
      await tester.pumpWidget(host());
      await tester.enterText(find.byType(TextField), 'describe');
      expect(clipboard.reads, 0);
      await paste(tester);
      expect(clipboard.reads, 1);
      expect(find.textContaining('screenshot-'), findsOneWidget);
      expect(find.text('describe'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump();
      final (text, images) = ChatAttachment.decode(calls.single)!;
      expect(text, 'describe');
      expect(images.single.bytes, _png.bytes);
      expect(find.textContaining('screenshot-'), findsNothing);
    },
    variant: TargetPlatformVariant.desktop(),
  );

  testWidgets(
    'text paste replaces selection and a path stays literal',
    (tester) async {
      clipboard.read = () async => null;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') {
          return {'text': '/tmp/photo.png'};
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(host());
      await tester.enterText(find.byType(TextField), 'a...b');
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      controller.selection = const TextSelection(
        baseOffset: 1,
        extentOffset: 4,
      );
      await paste(tester);
      expect(controller.text, 'a/tmp/photo.pngb');
      expect(find.textContaining('screenshot-'), findsNothing);
      expect(calls, isEmpty);
    },
    variant: TargetPlatformVariant.desktop(),
  );

  testWidgets(
    'image-only context menu can paste and rejects unsupported images',
    (tester) async {
      transcript.value = const ChatTranscriptSnapshot(
        controls: ChatControls(ready: true, files: true),
      );
      await tester.pumpWidget(host());
      await tester.enterText(find.byType(TextField), 'keep');
      final editor = tester.state<EditableTextState>(find.byType(EditableText));
      final menu =
          tester.widget<TextField>(find.byType(TextField)).contextMenuBuilder!(
                editor.context,
                editor,
              )
              as AdaptiveTextSelectionToolbar;
      expect(clipboard.reads, 0);
      menu.buttonItems!
          .singleWhere((item) => item.type == ContextMenuButtonType.paste)
          .onPressed!();
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not add'), findsOneWidget);
      expect(find.text('keep'), findsOneWidget);
      expect(calls, isEmpty);
    },
  );

  testWidgets(
    'a rejected multi-file drop leaves the existing attachment intact',
    (tester) async {
      await tester.pumpWidget(host());
      await tester.enterText(find.byType(TextField), 'keep');
      await paste(tester);
      final path = p.absolute('draft.txt');
      fs.byteFiles[path] = utf8.encode('another');
      final target = tester
          .widget<WorkspaceFileDropRegion>(find.byType(WorkspaceFileDropRegion))
          .target;
      final namespace = Platform.isWindows
          ? const PathNamespace.localWindows()
          : const PathNamespace.localPosix();
      final result = await target.consume(
        WorkspaceDragPayload(
          kind: DragPayloadKind.workspaceFile,
          refs: [
            WorkspaceFileRef(
              nativePath: path,
              namespace: namespace,
              isDirectory: false,
            ),
            WorkspaceFileRef(
              nativePath: p.dirname(path),
              namespace: namespace,
              isDirectory: true,
            ),
          ],
        ),
      );
      await tester.pump();
      expect(result.delivered, 0);
      expect(find.text('draft.txt'), findsNothing);
      expect(find.textContaining('screenshot-'), findsOneWidget);
      expect(find.textContaining('Could not add'), findsOneWidget);
      expect(find.text('keep'), findsOneWidget);
      expect(calls, isEmpty);
    },
  );

  testWidgets(
    'terminal-backed chats never read the image clipboard or accept drops',
    (tester) async {
      transcript.value = const ChatTranscriptSnapshot();
      await tester.pumpWidget(host());
      await tester.enterText(find.byType(TextField), 'keep');
      await paste(tester);
      expect(clipboard.reads, 0);
      expect(find.byType(WorkspaceFileDropRegion), findsNothing);
      expect(find.byType(DropTarget), findsNothing);
    },
  );

  testWidgets('a clipboard read cannot cross pane boundaries', (tester) async {
    final pending = Completer<ComposeImageClipboardPayload?>();
    clipboard.read = () => pending.future;
    await tester.pumpWidget(host());
    await tester.enterText(find.byType(TextField), 'old');
    await paste(tester);
    expect(clipboard.reads, 1);
    final next = ValueNotifier(_native);
    addTearDown(next.dispose);
    await tester.pumpWidget(host(source: next));
    pending.complete(_png);
    await tester.pumpAndSettle();
    expect(find.textContaining('screenshot-'), findsNothing);
    expect(find.text('old'), findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('desktop and tree drops stage content only in an active chat', (
    tester,
  ) async {
    final path = p.absolute('drop-source', 'test.md');
    fs.byteFiles[path] = utf8.encode('sample');
    final payload = WorkspaceDragPayload.singleFile(
      WorkspaceFileRef(
        nativePath: path,
        namespace: Platform.isWindows
            ? const PathNamespace.localWindows()
            : const PathNamespace.localPosix(),
        isDirectory: false,
      ),
    );
    await tester.pumpWidget(host(active: false));
    final tree = find.byType(WorkspaceFileDropRegion);
    expect(
      tester.widget<WorkspaceFileDropRegion>(tree).target.accepts(payload.kind),
      isFalse,
    );
    expect(tester.widget<DropTarget>(find.byType(DropTarget)).enable, isFalse);
    await tester.pumpWidget(host());
    final target = tester.widget<WorkspaceFileDropRegion>(tree).target;
    final outcome = await target.consume(payload);
    expect(outcome.delivered, 1);
    await tester.pump();
    expect(find.text('test.md'), findsOneWidget);
    final external = tester.widget<DropTarget>(find.byType(DropTarget));
    expect(external.enable, isTrue);
    external.onDragDone!(
      DropDoneDetails(
        files: [DropItemFile(path)],
        localPosition: Offset.zero,
        globalPosition: Offset.zero,
      ),
    );
    await tester.pump();
    expect(find.text('test.md'), findsNWidgets(2));
    expect(calls, isEmpty);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(
      ChatAttachment.decode(calls.single)!.$1,
      '\n\n[test.md]\nsample\n\n[test.md]\nsample',
    );
    expect(calls.single, isNot(contains('drop-source')));
  });
}
