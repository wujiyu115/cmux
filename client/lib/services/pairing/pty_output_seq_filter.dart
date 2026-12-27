import 'dart:typed_data';

/// Client-side byte high-water dedup for one mirrored terminal subscription.
///
/// The host keeps a bounded ring of raw PTY bytes (`RecentPtyBuffer`) whose
/// `seq` is a running **byte** counter, and a subscriber receives a snapshot
/// (recent ring bytes, optionally preceded by host-attached state such as the
/// cursor/mode resync prefix) followed by live batches. Each live batch reports
/// the host counter *after* the batch, so it covers the half-open byte range
/// `[seq - bytes.length, seq)`.
///
/// Because the host attaches its tee before snapshotting, bytes appended
/// between the tee and the snapshot appear in both the snapshot and the first
/// live batch. This filter keeps a snapshot high-water mark and:
/// - drops a live batch that ends at or before the mark (already replayed),
/// - trims the exact overlapping prefix of a straddling batch,
/// - forwards every other byte untouched, including the first batch and any
///   batch after a gap, so legitimate output is never lost.
///
/// The high-water mark only ever comes from the snapshot (or the `seq` the
/// subscribe reply advertised for that same snapshot), never from live
/// batches: an older host reports a non-cumulative per-batch value, and
/// advancing on it would swallow normal output.
class PtyOutputSeqFilter {
  PtyOutputSeqFilter({required this.seqSupported, int snapshotSeq = 0})
    : _snapshotSeq = snapshotSeq > 0 ? snapshotSeq : 0,
      _deliveredEnd = snapshotSeq > 0 ? snapshotSeq : 0;

  /// False for hosts whose `terminal.subscribe` reply carried no `seq`: every
  /// frame is forwarded verbatim, so a legacy host behaves exactly as before.
  final bool seqSupported;

  int _snapshotSeq;
  int _deliveredEnd;
  int _droppedBytes = 0;
  int _trimmedBytes = 0;
  int _gapBytes = 0;

  /// High-water byte count the snapshot already replayed.
  int get snapshotSeq => _snapshotSeq;

  /// Bytes discarded because the snapshot already covered them.
  int get droppedBytes => _droppedBytes;

  /// Overlapping bytes cut from the front of a straddling live batch.
  int get trimmedBytes => _trimmedBytes;

  /// Bytes the host never sent (a seq jump), forwarded but unrecoverable.
  int get gapBytes => _gapBytes;

  /// Snapshot frames are replayed whole: their leading bytes can include the
  /// host's state resync prefix, which the byte counter does not count, so
  /// trimming by length here would corrupt or drop it.
  Uint8List? acceptSnapshot(int seq, Uint8List bytes) {
    if (!seqSupported) return bytes;
    if (seq > _snapshotSeq) _snapshotSeq = seq;
    if (_snapshotSeq > _deliveredEnd) _deliveredEnd = _snapshotSeq;
    return bytes;
  }

  /// Returns the bytes still worth writing to the terminal engine, or null when
  /// the whole batch was already replayed by the snapshot.
  Uint8List? acceptOutput(int seq, Uint8List bytes) {
    if (!seqSupported || bytes.isEmpty) return bytes;
    // A frame with no usable counter (older host, ring-less session) is never
    // deduplicated: bytes.length is then the frame size, not a running total.
    if (seq <= 0) return bytes;
    final start = seq - bytes.length;
    if (seq <= _snapshotSeq) {
      _droppedBytes += bytes.length;
      return null;
    }
    if (start >= _snapshotSeq) {
      if (start > _deliveredEnd) _gapBytes += start - _deliveredEnd;
      if (seq > _deliveredEnd) _deliveredEnd = seq;
      return bytes;
    }
    final skip = _snapshotSeq - start;
    _trimmedBytes += skip;
    if (seq > _deliveredEnd) _deliveredEnd = seq;
    return Uint8List.sublistView(bytes, skip);
  }
}
