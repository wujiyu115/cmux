import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_selection.dart';

void main() {
  final ownerA = Object();
  final ownerB = Object();

  tearDown(() {
    ChatSelection.unregister(ownerA);
    ChatSelection.unregister(ownerB);
  });

  test('registers targets per workspace and keeps them isolated', () {
    ChatSelection.register(ownerA, 'ws-a', 'Chat A', (_) => true);
    ChatSelection.register(ownerB, 'ws-b', 'Chat B', (_) => true);

    expect(ChatSelection.targetsFor('ws-a').map((t) => t.label), ['Chat A']);
    expect(ChatSelection.targetsFor('ws-b').map((t) => t.label), ['Chat B']);
    expect(ChatSelection.targetsFor('ws-c'), isEmpty);
    expect(ChatSelection.hasTargetsFor('ws-a'), isTrue);
    expect(ChatSelection.hasTargetsFor('ws-c'), isFalse);
  });

  test('ignores blank workspace ids and falls back to workspace label', () {
    ChatSelection.register(ownerA, '  ', 'Ignored', (_) => true);
    expect(ChatSelection.targetsFor(''), isEmpty);

    ChatSelection.register(ownerA, ' ws-a ', '  ', (_) => true);
    final target = ChatSelection.targetsFor('ws-a').single;
    expect(target.workspaceId, 'ws-a');
    expect(target.label, 'ws-a');
  });

  test('re-registering same owner replaces the previous target', () {
    ChatSelection.register(ownerA, 'ws-a', 'Old', (_) => true);
    ChatSelection.register(ownerA, 'ws-b', 'New', (_) => true);

    expect(ChatSelection.targetsFor('ws-a'), isEmpty);
    expect(ChatSelection.targetsFor('ws-b').single.label, 'New');
  });

  test('unregister removes the target', () {
    ChatSelection.register(ownerA, 'ws-a', 'Chat A', (_) => true);
    ChatSelection.unregister(ownerA);

    expect(ChatSelection.targetsFor('ws-a'), isEmpty);
  });

  test('normalizes whitespace and caps selection length', () {
    expect(ChatSelection.normalize('  hello  '), 'hello');
    expect(ChatSelection.normalize('   '), '');

    final long = 'x' * (ChatSelection.maxTextLength + 50);
    expect(ChatSelection.normalize(long).length, ChatSelection.maxTextLength);
  });

  test('inserts normalized text into the chosen target only', () {
    final receivedA = <String>[];
    final receivedB = <String>[];
    ChatSelection.register(ownerA, 'ws-a', 'Chat A', (text) {
      receivedA.add(text);
      return true;
    });
    ChatSelection.register(ownerB, 'ws-b', 'Chat B', (text) {
      receivedB.add(text);
      return true;
    });

    final target = ChatSelection.targetsFor('ws-a').single;
    expect(ChatSelection.insertInto(target, '  selected line  '), isTrue);
    expect(receivedA, ['selected line']);
    expect(receivedB, isEmpty);
  });

  test('refuses empty text and stale targets', () {
    var inserted = 0;
    ChatSelection.register(ownerA, 'ws-a', 'Chat A', (_) {
      inserted++;
      return true;
    });
    final target = ChatSelection.targetsFor('ws-a').single;

    expect(ChatSelection.insertInto(target, '   '), isFalse);
    expect(inserted, 0);

    ChatSelection.register(ownerA, 'ws-a', 'Replaced', (_) {
      inserted++;
      return true;
    });
    expect(ChatSelection.insertInto(target, 'text'), isFalse);
    expect(inserted, 0);

    ChatSelection.unregister(ownerA);
    expect(ChatSelection.insertInto(target, 'text'), isFalse);
    expect(inserted, 0);
  });
}
