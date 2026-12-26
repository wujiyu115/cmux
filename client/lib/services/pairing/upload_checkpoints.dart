part of 'pairing_upload_receiver.dart';

/// The socket owns the wire ID. The server owns a short-lived checkout of a
/// staging target, bound to the authenticated device and the live pane.
typedef _UploadKey = (String, String);
typedef _UploadScope = (Object, String, String, String, int);

class _Checkpoint {
  _Checkpoint(this.scope);
  final _UploadScope scope;
  _Transfer? transfer;
  String? landed;
  Timer? expiry;
  Future<void> Function()? detach;
}

class UploadCheckpoints {
  UploadCheckpoints({this.lifetime = const Duration(minutes: 30)});
  final Duration lifetime;
  final _items = <_UploadKey, _Checkpoint>{};
  final _lock = Lock();
  bool _closed = false;

  void _expire(_UploadKey key, _Checkpoint item) {
    item.expiry?.cancel();
    item.expiry = Timer(lifetime, () {
      if (_items[key] == item && item.detach == null) unawaited(_discard(key));
    });
  }

  Future<void> _discard(_UploadKey key) async {
    final item = _items.remove(key);
    if (item == null) return;
    item.expiry?.cancel();
    final t = item.transfer;
    if (t == null) return;
    t.dead = true;
    await t.lock.synchronized(() async {
      if (item.landed == null) await t.target.abort();
    });
  }

  Future<void> dispose() async {
    _closed = true;
    await Future.wait(_items.keys.toList().map(_discard));
  }
}

extension _UploadLifecycle on PairingUploadReceiver {
  Future<UploadBeginResult> _checkout(
    _UploadKey key,
    _UploadScope scope,
  ) async {
    final store = checkpoints!;
    return store._lock.synchronized(() async {
      if (store._closed || _closed) {
        return const UploadBeginResult.error('no_target');
      }
      var item = store._items[key];
      if (item != null) {
        if (item.scope != scope) {
          return const UploadBeginResult.error('changed');
        }
        // Cancel expiry before any await so a timer cannot evict the item in
        // the middle of a resume. Reconnection may still beat the old socket's
        // close notification, so retire its wire ID first.
        item.expiry?.cancel();
        item.expiry = null;
        await item.detach?.call();
        item.expiry?.cancel();
        item.expiry = null;
        if (store._items[key] != item) {
          return const UploadBeginResult.error('write_failed');
        }
        final t = item.transfer;
        if (t != null) await t.lock.synchronized(() {});
        if (store._items[key] != item || store._closed || _closed) {
          return const UploadBeginResult.error('no_target');
        }
        if (item.landed != null) {
          return UploadBeginResult.ok(
            0,
            chunkSize,
            offset: scope.$5,
            landed: item.landed,
          );
        }
        if (t == null || t.writeError != null || t.dead) {
          return const UploadBeginResult.error('write_failed');
        }
      } else {
        if (store._items.length >= 128 ||
            store._items.entries
                    .where((e) => e.key.$1 == key.$1 && e.value.landed == null)
                    .length >=
                maxConcurrentTransfers) {
          return const UploadBeginResult.error('too_many');
        }
        item = _Checkpoint(scope);
        store._items[key] = item;
        try {
          final target = await openTarget(
            workspaceId: scope.$2,
            cwd: scope.$3,
            filename: scope.$4,
          );
          if (store._closed || _closed || store._items[key] != item) {
            store._items.remove(key);
            await target.abort();
            return const UploadBeginResult.error('no_target');
          }
          item.transfer = _Transfer(
            target: target,
            declaredSize: scope.$5,
            key: key,
          );
        } on Object {
          store._items.remove(key);
          return const UploadBeginResult.error('write_failed');
        }
      }
      item.expiry?.cancel();
      final id = ++_nextId;
      final t = item.transfer!;
      t.nextIndex = 0;
      _transfers[id] = t;
      item.detach = () => pause(id, scheduleExpiry: false);
      return UploadBeginResult.ok(id, chunkSize, offset: t.received);
    });
  }
}
