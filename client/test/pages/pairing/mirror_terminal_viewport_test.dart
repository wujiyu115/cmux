import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/pages/pairing/mirror_terminal_stack.dart';
import 'package:teampilot/pages/pairing/mirror_terminal_viewport.dart';

class _Mirror {
  _Mirror(this.tester);

  final WidgetTester tester;
  final engine = TerminalEngine(config: TerminalConfig.defaults());
  late final controller = TerminalController()..attach(engine);
  final pty = <(int, int)>[];
  final clip = find.byType(MirrorTerminalViewport);
  final view = find.byType(TerminalView);
  TerminalGridView get grid => engine.grid;
  TerminalViewport get viewport =>
      tester.state<TerminalViewState>(view).viewport!;
  double get top => tester.getTopLeft(view).dy - tester.getTopLeft(clip).dy;

  Future<void> mount({double keyboard = 0, double safe = 0}) async {
    final window = tester.view;
    window.devicePixelRatio = 1;
    window.physicalSize = const Size(390, 780);
    window.viewPadding = FakeViewPadding(bottom: safe);
    window.viewInsets = FakeViewPadding(bottom: keyboard);
    window.padding = FakeViewPadding(bottom: (safe - keyboard).clamp(0, safe));
    addTearDown(() {
      window.reset();
      controller.dispose();
      engine.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            final height = MirrorTerminalViewport.keyboardHeightOf(context);
            return Scaffold(
              body: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    const SizedBox(height: 56),
                    Expanded(
                      child: MirrorTerminalStack(
                        terminal: MirrorTerminalViewport(
                          keyboardHeight: height,
                          engine: engine,
                          controller: controller,
                          onPtyResize: (columns, rows) =>
                              pty.add((columns, rows)),
                        ),
                        overlay: const SizedBox.shrink(),
                      ),
                    ),
                    const SafeArea(top: false, child: SizedBox(height: 44)),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    expect(pty.last, (grid.columns, grid.rows));
    pty.clear();
  }

  Future<void> inset(double keyboard) async {
    final window = tester.view;
    final safe = window.viewPadding.bottom;
    window.padding = FakeViewPadding(bottom: (safe - keyboard).clamp(0, safe));
    window.viewInsets = FakeViewPadding(bottom: keyboard);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump();
  }

  Future<void> feed(String text) async {
    await tester.runAsync(() async {
      engine.feed(utf8.encode(text));
      await engine.drainForTest();
    });
    await tester.pump();
  }

  Future<void> scroll(double offset) async {
    await tester.runAsync(() => engine.scrollToOffset(offset));
    await tester.pump();
  }
}

void main() {
  for (final safe in [0.0, 34.0]) {
    testWidgets(
      'IME animation keeps the live grid and history intact (safe $safe)',
      (tester) async {
        final mirror = _Mirror(tester);
        await mirror.mount(safe: safe);
        final grid = mirror.grid;
        final original = (grid.columns, grid.rows);
        final rows = List.generate(80, (i) => 'Row-${201 + i}');
        await mirror.feed(rows.join('\r\n'));
        expect(grid.historySize, rows.length - grid.rows);
        final initialSize = tester.getSize(mirror.view);
        final state = tester.state(mirror.view);
        for (var i = 0; i < 3; i++) {
          for (final height in <double>[10, 75, 205, 310, 276, 20, 0]) {
            await mirror.inset(height);
            expect(tester.state(mirror.view), same(state));
            expect(tester.getSize(mirror.view), initialSize);
            expect((grid.columns, grid.rows), original);
            expect(grid.historySize, rows.length - grid.rows);
            expect(mirror.pty, isEmpty);
            final cursorBottom =
                mirror.top +
                mirror.viewport.paddingY +
                (grid.cursorRow + 1) * mirror.viewport.cellHeight;
            expect(
              cursorBottom,
              lessThanOrEqualTo(tester.getSize(mirror.clip).height + .01),
            );
          }
        }
        await tester.pump(const Duration(milliseconds: 250));
        expect(mirror.pty, isEmpty);
        await tester.runAsync(mirror.controller.selectAll);
        expect(
          mirror.controller.readSelectionText()?.trimRight().split('\n'),
          rows,
        );
      },
    );
  }

  testWidgets(
    'reading history keeps the top row through keyboard and new output',
    (tester) async {
      final mirror = _Mirror(tester);
      await mirror.mount();
      await mirror.feed(List.generate(80, (i) => 'Row-$i').join('\r\n'));
      await mirror.scroll(15);
      final first = mirror.grid.codepointAt(0, 5);
      await mirror.inset(290);
      expect(mirror.grid.displayOffset, 15);
      expect(mirror.top, 0);
      await mirror.feed('\r\nRow-80');
      expect(mirror.grid.codepointAt(0, 5), first);
      expect(mirror.top, 0);
      await mirror.scroll(0);
      expect(mirror.top, lessThan(0));
      await mirror.inset(0);
      expect(mirror.top, 0);
      expect(mirror.pty, isEmpty);
    },
  );

  testWidgets(
    'scrolling off the live edge exposes the clipped rows without jumping',
    (tester) async {
      final mirror = _Mirror(tester);
      await mirror.mount();
      await mirror.feed(List.generate(90, (i) => 'Row-$i').join('\r\n'));
      await mirror.inset(300);
      final bottom = mirror.top;
      expect(bottom, lessThan(-250));
      await mirror.scroll(1);
      expect(mirror.top, greaterThanOrEqualTo(bottom));
      expect(mirror.top - bottom, lessThan(mirror.viewport.cellHeight));
      await mirror.scroll(mirror.grid.historySize.toDouble());
      expect(mirror.top, 0);
      await tester.runAsync(mirror.controller.scrollToBottom);
      await tester.pump();
      expect(mirror.top, bottom);
      expect(mirror.pty, isEmpty);
    },
  );

  testWidgets(
    'a CLI footer below the cursor and alternate screen stay visible',
    (tester) async {
      final mirror = _Mirror(tester);
      await mirror.mount();
      final last = mirror.grid.rows;
      await mirror.feed('\x1b[$last;1Hstatus\x1b[${last - 3};1Hinput');
      await mirror.inset(290);
      expect(mirror.top, -290);
      await mirror.feed('\x1b[2J\x1b[Hprompt');
      expect(mirror.top, 0);
      await mirror.feed('\x1b[?1049h\x1b[?25l');
      expect(mirror.top, -290);
      await mirror.feed('\x1b[?25h\x1b[H');
      expect(mirror.top, greaterThanOrEqualTo(-mirror.viewport.paddingY));
      await mirror.feed('\x1b[?1049l');
      await mirror.inset(0);
      expect(mirror.pty, isEmpty);
    },
  );

  testWidgets(
    'fractional IME frames keep the same grid on a high density screen',
    (tester) async {
      final mirror = _Mirror(tester);
      await mirror.mount();
      tester.view.devicePixelRatio = 2.625;
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.viewPadding = const FakeViewPadding(bottom: 68);
      await mirror.inset(0);
      mirror.pty.clear();
      final original = tester.getSize(mirror.view);
      for (final h in <double>[27, 68, 179, 555, 807, 888, 736, 99, 0]) {
        await mirror.inset(h);
        expect(tester.getSize(mirror.view), original);
      }
      expect(mirror.pty, isEmpty);
    },
  );

  testWidgets(
    'opening with the IME visible follows the cursor and allows real resizing',
    (tester) async {
      final mirror = _Mirror(tester);
      await mirror.mount(keyboard: 300, safe: 24);
      expect(mirror.top, 0);
      await mirror.feed('prompt');
      expect(mirror.top, 0);
      await mirror.feed('\x1b[${mirror.grid.rows};1H');
      expect(mirror.top, lessThan(0));
      await mirror.inset(0);
      expect(mirror.pty, isEmpty);
      final old = (mirror.grid.columns, mirror.grid.rows);
      tester.view.physicalSize = const Size(780, 390);
      await tester.pump();
      await tester.pump();
      expect(mirror.pty.last, (mirror.grid.columns, mirror.grid.rows));
      expect(mirror.pty.last, isNot(old));
    },
  );
}
