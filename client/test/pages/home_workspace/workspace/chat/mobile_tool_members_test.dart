import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/mobile_tool_members.dart';

void _setViewport(
  WidgetTester tester, {
  double width = 400,
  double height = 600,
}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _content(int rows, {double rowHeight = 40, double detail = 0}) => Column(
  children: [
    for (var i = 0; i < rows; i++)
      SizedBox(
        key: ValueKey('row.$i'),
        height: rowHeight,
        child: Text('row $i'),
      ),
    if (detail > 0)
      SizedBox(
        key: const ValueKey('detail'),
        height: detail,
        child: const Text('detail'),
      ),
  ],
);

Widget _host({
  required Widget child,
  PageStorageBucket? bucket,
  double width = 340,
}) => MaterialApp(
  home: PageStorage(
    bucket: bucket ?? PageStorageBucket(),
    child: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
);

Widget _members({
  required String identity,
  required int followKey,
  required bool startsAtEnd,
  required Widget child,
  PageStorageBucket? bucket,
}) => _host(
  bucket: bucket,
  child: MobileToolMembers(
    identity: identity,
    followKey: followKey,
    startsAtEnd: startsAtEnd,
    child: child,
  ),
);

ScrollController _controller(WidgetTester tester) => tester
    .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
    .controller!;

double _offset(WidgetTester tester) => _controller(tester).offset;

void main() {
  testWidgets('caps height at 288px for tall viewports', (tester) async {
    _setViewport(tester, height: 800);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 40,
        startsAtEnd: false,
        child: _content(40),
      ),
    );
    expect(tester.getSize(find.byType(SingleChildScrollView)).height, 288);
  });

  testWidgets('caps height at half the viewport for short viewports', (
    tester,
  ) async {
    _setViewport(tester, height: 480);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 40,
        startsAtEnd: false,
        child: _content(40),
      ),
    );
    expect(tester.getSize(find.byType(SingleChildScrollView)).height, 240);
  });

  testWidgets('shrink-wraps content shorter than the cap', (tester) async {
    _setViewport(tester, height: 800);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 2,
        startsAtEnd: true,
        child: _content(2),
      ),
    );
    expect(tester.getSize(find.byType(SingleChildScrollView)).height, 80);
  });

  testWidgets('opens at newest row when startsAtEnd is true', (tester) async {
    _setViewport(tester, height: 600);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 40,
        startsAtEnd: true,
        child: _content(40),
      ),
    );
    expect(_offset(tester), 40 * 40 - 288);
  });

  testWidgets('opens at top when startsAtEnd is false', (tester) async {
    _setViewport(tester, height: 600);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 40,
        startsAtEnd: false,
        child: _content(40),
      ),
    );
    expect(_offset(tester), 0);
  });

  testWidgets('follows appended work while reader is at bottom', (
    tester,
  ) async {
    _setViewport(tester, height: 600);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 2,
        startsAtEnd: true,
        child: _content(2),
      ),
    );
    expect(_offset(tester), 0);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 10,
        startsAtEnd: true,
        child: _content(10),
      ),
    );
    expect(_offset(tester), 10 * 40 - 288);
  });

  testWidgets('does not follow appended work after reader scrolled up', (
    tester,
  ) async {
    _setViewport(tester, height: 600);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 10,
        startsAtEnd: true,
        child: _content(10),
      ),
    );
    final controller = _controller(tester);
    expect(controller.offset, 10 * 40 - 288);
    controller.jumpTo(0);
    await tester.pump();
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 12,
        startsAtEnd: true,
        child: _content(12),
      ),
    );
    expect(controller.offset, 0);
  });

  testWidgets('re-arms following when reader returns within 24px of bottom', (
    tester,
  ) async {
    _setViewport(tester, height: 600);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 30,
        startsAtEnd: false,
        child: _content(30),
      ),
    );
    final controller = _controller(tester);
    final max = controller.position.maxScrollExtent;
    controller.jumpTo(max - 12);
    await tester.pump();
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 32,
        startsAtEnd: false,
        child: _content(32),
      ),
    );
    expect(controller.offset, 32 * 40 - 288);
  });

  testWidgets('opening details does not auto-scroll', (tester) async {
    _setViewport(tester, height: 600);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 10,
        startsAtEnd: true,
        child: _content(10),
      ),
    );
    expect(_offset(tester), 10 * 40 - 288);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 10,
        startsAtEnd: true,
        child: _content(10, detail: 200),
      ),
    );
    expect(_offset(tester), 10 * 40 - 288);
  });

  testWidgets('remembers scroll offset across remount via PageStorage', (
    tester,
  ) async {
    _setViewport(tester, height: 600);
    final bucket = PageStorageBucket();
    await tester.pumpWidget(
      _members(
        bucket: bucket,
        identity: 'run-1',
        followKey: 40,
        startsAtEnd: false,
        child: _content(40),
      ),
    );
    final controller = _controller(tester);
    controller.jumpTo(300);
    await tester.pump();

    await tester.pumpWidget(_host(bucket: bucket, child: const SizedBox()));
    expect(find.byType(MobileToolMembers), findsNothing);

    await tester.pumpWidget(
      _members(
        bucket: bucket,
        identity: 'run-1',
        followKey: 40,
        startsAtEnd: false,
        child: _content(40),
      ),
    );
    expect(_offset(tester), 300);
    expect(_controller(tester), isNot(same(controller)));
  });

  testWidgets('remembers follow-at-end across remount', (tester) async {
    _setViewport(tester, height: 600);
    final bucket = PageStorageBucket();
    await tester.pumpWidget(
      _members(
        bucket: bucket,
        identity: 'run-live',
        followKey: 20,
        startsAtEnd: false,
        child: _content(20),
      ),
    );
    final controller = _controller(tester);
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    await tester.pumpWidget(_host(bucket: bucket, child: const SizedBox()));
    await tester.pumpWidget(
      _members(
        bucket: bucket,
        identity: 'run-live',
        followKey: 40,
        startsAtEnd: false,
        child: _content(40),
      ),
    );
    expect(_offset(tester), 40 * 40 - 288);
  });

  testWidgets('does not overflow a short viewport and disposes cleanly', (
    tester,
  ) async {
    _setViewport(tester, height: 300);
    await tester.pumpWidget(
      _members(
        identity: 'run',
        followKey: 40,
        startsAtEnd: true,
        child: _content(40, rowHeight: 60),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SingleChildScrollView)).height, 150);
    await tester.pumpWidget(_host(child: const SizedBox()));
    expect(tester.takeException(), isNull);
  });
}
