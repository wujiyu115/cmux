import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/services/pairing/pairing_frames.dart';
import 'package:teampilot/services/pairing/pty_output_seq_filter.dart';

Uint8List _bytes(List<int> values) => Uint8List.fromList(values);

Uint8List _repeat(int value, int count) =>
    Uint8List.fromList(List<int>.filled(count, value));

void main() {
  group('PtyOutputSeqFilter', () {
    test('drops the batch the snapshot already replayed', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 10);
      // Covers [0,10) — entirely inside the snapshot.
      expect(filter.acceptOutput(10, _repeat(1, 10)), isNull);
      expect(filter.droppedBytes, 10);
      // Covering [10,15) — fresh bytes pass untouched.
      expect(filter.acceptOutput(15, _repeat(2, 5)), _repeat(2, 5));
      expect(filter.gapBytes, 0);
    });

    test('trims the exact overlapping prefix of a straddling batch', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 10);
      // Covers [6,14): only the last 4 bytes are past the snapshot.
      final kept = filter.acceptOutput(14, _bytes([1, 2, 3, 4, 5, 6, 7, 8]));
      expect(kept, _bytes([5, 6, 7, 8]));
      expect(filter.trimmedBytes, 4);
      expect(filter.droppedBytes, 0);
      expect(filter.gapBytes, 0);
    });

    test('first batch starting exactly at the snapshot is forwarded whole', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 8);
      expect(
        filter.acceptOutput(11, _bytes([65, 66, 67])),
        _bytes([65, 66, 67]),
      );
      expect(filter.trimmedBytes, 0);
      expect(filter.droppedBytes, 0);
    });

    test('keeps the snapshot body and its attached prefix intact', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 0);
      // Prefix bytes are not counted by seq: the frame is 3 bytes longer.
      final frame = _bytes([0x1b, 0x5b, 0x3f, 0x25, 0x68, 65, 66]);
      expect(filter.acceptSnapshot(2, frame), frame);
      expect(filter.snapshotSeq, 2);
      // Live bytes past the snapshot are not trimmed by the prefix length.
      expect(
        filter.acceptOutput(5, _bytes([67, 68, 69])),
        _bytes([67, 68, 69]),
      );
      expect(filter.trimmedBytes, 0);
    });

    test('host without a byte counter: nothing is ever dropped', () {
      final filter = PtyOutputSeqFilter(seqSupported: false);
      final first = _bytes([1, 2, 3]);
      expect(filter.acceptSnapshot(1, _bytes([9])), _bytes([9]));
      expect(filter.acceptOutput(3, first), first);
      // Older hosts repeat a per-frame value; it must not advance a mark.
      expect(filter.acceptOutput(3, first), first);
      expect(filter.droppedBytes, 0);
      expect(filter.trimmedBytes, 0);
    });

    test('non-cumulative per-frame seq on a ring-less host is not deduped', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 0);
      final batch = _bytes([1, 2, 3, 4, 5]);
      expect(filter.acceptOutput(5, batch), batch);
      expect(filter.acceptOutput(5, batch), batch);
      expect(filter.droppedBytes, 0);
    });

    test('a seq jump is forwarded and reported as a gap', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 4);
      // [4,6) fine, then the host skips to [20,23).
      expect(filter.acceptOutput(6, _bytes([1, 2])), _bytes([1, 2]));
      final jumped = _bytes([7, 8, 9]);
      expect(filter.acceptOutput(23, jumped), jumped);
      expect(filter.gapBytes, 14);
      // The next contiguous batch is not another gap.
      expect(
        filter.acceptOutput(26, _bytes([10, 11, 12])),
        _bytes([10, 11, 12]),
      );
      expect(filter.gapBytes, 14);
    });

    test('out-of-order replays covered bytes are dropped, live tail kept', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 12);
      // A late batch from before the snapshot arrives after it.
      expect(filter.acceptOutput(9, _repeat(3, 9)), isNull);
      // A live batch spanning the snapshot boundary still lands correctly.
      expect(
        filter.acceptOutput(15, _bytes([1, 2, 3, 4, 5])),
        _bytes([3, 4, 5]),
      );
      expect(filter.droppedBytes, 9);
      expect(filter.trimmedBytes, 2);
    });

    test('a later snapshot raises the mark without trimming itself', () {
      final filter = PtyOutputSeqFilter(seqSupported: true, snapshotSeq: 5);
      expect(filter.acceptOutput(8, _bytes([1, 2, 3])), _bytes([1, 2, 3]));
      final second = _bytes([0x1b, 0x63, 42, 43, 44]);
      expect(filter.acceptSnapshot(40, second), second);
      expect(filter.snapshotSeq, 40);
      expect(filter.acceptOutput(40, _repeat(9, 4)), isNull);
    });
  });

  group('PairingClient mirror byte dedup', () {
    Future<List<int>> collect(
      PairingClient client,
      PairingSubscription mirror, {
      required int frames,
    }) async {
      return mirror.output
          .take(frames)
          .expand((bytes) => bytes)
          .toList()
          .timeout(const Duration(seconds: 1));
    }

    test(
      'snapshot then overlapping live batch delivers each byte once',
      () async {
        final client = PairingClient();
        addTearDown(client.close);
        final pending = client.subscribe('ws:pane');
        client.debugHandleJson({
          'id': 1,
          'result': {'sub': 7, 'seq': 5},
        });
        final mirror = await pending;
        // Snapshot body [a,b,c] with a 2-byte resync prefix; mark is seq 5.
        client.debugReceiveFrame(
          SnapshotFrame(7, 5, _bytes([0x1b, 0x68, 65, 66, 67])),
        );
        // Live batch covers [3,8): its first 2 bytes were already in the ring.
        client.debugReceiveFrame(
          OutputFrame(7, 8, _bytes([66, 67, 68, 69, 70])),
        );
        client.debugReceiveFrame(OutputFrame(7, 11, _bytes([71, 72, 73])));
        expect(await collect(client, mirror, frames: 3), [
          0x1b,
          0x68,
          65,
          66,
          67,
          68,
          69,
          70,
          71,
          72,
          73,
        ]);
        client.unsubscribe(7);
      },
    );

    test('a legacy host without reply seq is forwarded verbatim', () async {
      final client = PairingClient();
      addTearDown(client.close);
      final pending = client.subscribe('ws:pane');
      client.debugHandleJson({
        'id': 1,
        'result': {'sub': 8},
      });
      final mirror = await pending;
      client.debugReceiveFrame(SnapshotFrame(8, 3, _bytes([1, 2, 3])));
      client.debugReceiveFrame(OutputFrame(8, 3, _bytes([4, 5, 6])));
      client.debugReceiveFrame(OutputFrame(8, 3, _bytes([7])));
      expect(await collect(client, mirror, frames: 3), [1, 2, 3, 4, 5, 6, 7]);
      client.unsubscribe(8);
    });

    test('unsubscribe and terminal.closed release the dedup state', () async {
      final client = PairingClient();
      addTearDown(client.close);
      final pending = client.subscribe('ws:pane');
      client.debugHandleJson({
        'id': 1,
        'result': {'sub': 9, 'seq': 4},
      });
      final mirror = await pending;
      final received = <int>[];
      final drained = mirror.output
          .listen((bytes) => received.addAll(bytes))
          .asFuture<void>();
      client.debugReceiveFrame(SnapshotFrame(9, 4, _bytes([1, 2, 3, 4])));
      client.debugHandleJson({
        'method': 'terminal.closed',
        'params': {'sub': 9},
      });
      // Frames for a closed sub are ignored rather than replayed into it.
      client.debugReceiveFrame(OutputFrame(9, 7, _bytes([5, 6, 7])));
      await drained.timeout(const Duration(seconds: 1));
      expect(received, [1, 2, 3, 4]);

      final second = client.subscribe('ws:pane');
      client.debugHandleJson({
        'id': 2,
        'result': {'sub': 10, 'seq': 10},
      });
      final other = await second;
      client.debugReceiveFrame(SnapshotFrame(10, 10, _bytes([55])));
      // A fresh subscription has its own mark.
      client.debugReceiveFrame(OutputFrame(10, 13, _bytes([56, 57, 58])));
      expect(await collect(client, other, frames: 2), [55, 56, 57, 58]);
      client.unsubscribe(10);
    });
  });
}
