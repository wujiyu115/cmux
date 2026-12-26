import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/pages/chat/chat_workbench_context_menu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TerminalEngine newEngine() {
    final engine = TerminalEngine(config: TerminalConfig.defaults());
    addTearDown(engine.dispose);
    return engine;
  }

  TerminalController newController(TerminalEngine engine) {
    final controller = TerminalController()..attach(engine);
    addTearDown(controller.dispose);
    return controller;
  }

  test('types the command text with no carriage return', () async {
    final engine = newEngine();
    final controller = newController(engine);
    final chunks = <Uint8List>[];
    final sub = engine.output.listen(chunks.add);
    addTearDown(sub.cancel);

    final pasted = pasteSavedTerminalCommand(
      terminalController: controller,
      engine: engine,
      command: 'git status',
    );

    expect(pasted, isTrue);
    final bytes = chunks.expand((chunk) => chunk).toList();
    expect(utf8.decode(bytes), 'git status');
    expect(bytes.contains(0x0d), isFalse, reason: 'must not append CR');
    expect(bytes.contains(0x0a), isFalse, reason: 'must not append LF');
  });

  test('trims surrounding spaces before typing', () async {
    final engine = newEngine();
    final controller = newController(engine);
    final chunks = <Uint8List>[];
    final sub = engine.output.listen(chunks.add);
    addTearDown(sub.cancel);

    expect(
      pasteSavedTerminalCommand(
        terminalController: controller,
        engine: engine,
        command: '   echo hi   ',
      ),
      isTrue,
    );
    expect(utf8.decode(chunks.expand((chunk) => chunk).toList()), 'echo hi');
  });

  test(
    'rejects unsafe text even when it comes from a hand-edited row',
    () async {
      const unsafe = <String>[
        'ls\nrm -rf /',
        'ls\r',
        'ls\u001b[2J',
        'ls\t-la',
        'ls\u0085',
        'ls\u2028rm',
        'ls\u2029rm',
        '   ',
      ];
      for (final command in unsafe) {
        final engine = newEngine();
        final controller = newController(engine);
        final chunks = <Uint8List>[];
        final sub = engine.output.listen(chunks.add);

        expect(
          pasteSavedTerminalCommand(
            terminalController: controller,
            engine: engine,
            command: command,
          ),
          isFalse,
          reason: 'expected refusal for $command',
        );
        expect(chunks, isEmpty, reason: 'nothing may be typed for $command');
        await sub.cancel();
      }
    },
  );

  test('rejects over-long text', () async {
    final engine = newEngine();
    final controller = newController(engine);
    final chunks = <Uint8List>[];
    final sub = engine.output.listen(chunks.add);
    addTearDown(sub.cancel);

    expect(
      pasteSavedTerminalCommand(
        terminalController: controller,
        engine: engine,
        command: 'a' * 2001,
      ),
      isFalse,
    );
    expect(chunks, isEmpty);
  });

  test('does nothing when the controller moved to another terminal', () async {
    final engine = newEngine();
    final other = newEngine();
    final controller = newController(other);
    final chunks = <Uint8List>[];
    final sub = engine.output.listen(chunks.add);
    addTearDown(sub.cancel);

    expect(
      pasteSavedTerminalCommand(
        terminalController: controller,
        engine: engine,
        command: 'git status',
      ),
      isFalse,
    );
    expect(chunks, isEmpty);
  });

  test('does nothing after the source terminal was disposed', () async {
    final engine = newEngine();
    final controller = TerminalController()..attach(engine);
    final chunks = <Uint8List>[];
    final sub = engine.output.listen(chunks.add);
    addTearDown(sub.cancel);

    controller.dispose();

    expect(
      pasteSavedTerminalCommand(
        terminalController: controller,
        engine: engine,
        command: 'git status',
      ),
      isFalse,
    );
    expect(chunks, isEmpty);
  });

  test('never reads or writes the clipboard', () async {
    final engine = newEngine();
    final controller = newController(engine);
    final clipboardCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method.contains('Clipboard')) clipboardCalls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    expect(
      pasteSavedTerminalCommand(
        terminalController: controller,
        engine: engine,
        command: 'git status',
      ),
      isTrue,
    );
    expect(clipboardCalls, isEmpty);
  });
}
