import 'dart:async';
import 'dart:convert';

/// Per-process text drafts. Only the desktop may transfer ownership to Pi.
/// Publishing immutable lists also lets mirrors share unchanged queue data.
class PiOutboxController {
  PiOutboxController({
    required this.send,
    required this.changed,
    required this.available,
  });
  final FutureOr<bool> Function(String action, String text) send;
  final void Function() changed;
  final bool Function() available;
  static const maxItems = 16;
  static const maxChars = 32768;
  List<String> _items = const [];
  List<String> get items => _items;
  int _revision = 0, _epoch = 0;
  int get revision => _revision;
  bool _paused = false, _sending = false, _scheduled = false;
  bool get paused => _paused;
  bool get sending => _sending;

  void _publish([List<String>? next]) {
    if (next != null) _items = List.unmodifiable(next);
    if (_items.isEmpty) _paused = false;
    _revision++;
    changed();
  }

  void pause() {
    if (_items.isEmpty || _paused) return;
    _paused = true;
    _publish();
  }

  void disconnect() {
    _epoch++;
    _sending = false;
    _scheduled = false;
    _paused = _items.isNotEmpty;
    _revision++;
  }

  /// Never truncate a successful clear_queue response. Those texts no longer
  /// exist in Pi. Keep them paused and editable even if they exceed normal caps.
  void recover(List<String> texts) {
    _paused = true;
    _publish([..._items, ...texts]);
  }

  FutureOr<bool> edit(String json) {
    if (_sending || json.length > maxChars * 6 + 256) return false;
    Object? input;
    try {
      input = jsonDecode(json);
    } on FormatException {
      return false;
    }
    if (input is! Map || input['version'] != _revision) return false;
    final index = input['index'];
    final op = input['op'];
    final next = [..._items];
    if (op == 'pause' || op == 'resume') {
      if (next.isEmpty) return false;
      _paused = op == 'pause';
      _publish();
      if (!_paused) pump();
      return true;
    }
    if (op == 'sendAll') {
      if (next.isEmpty) return false;
      return _deliver(0, all: true, steer: !available());
    }
    if (op != 'add' && (index is! int || index < 0 || index >= next.length)) {
      return false;
    }
    switch (op) {
      case 'add' || 'edit':
        final raw = input['text'];
        if (raw is! String || raw.trim().isEmpty) return false;
        final text = raw.trim();
        if (op == 'add') {
          if (next.length >= maxItems) return false;
          next.add(text);
        } else {
          next[index as int] = text;
        }
        final size = next.fold<int>(0, (n, s) => n + s.length);
        if (size > maxChars &&
            (op == 'add' || text.length > _items[index as int].length)) {
          return false;
        }
      case 'remove':
        next.removeAt(index as int);
      case 'move':
        final to = input['to'];
        if (to is! int || to < 0 || to >= next.length) return false;
        next.insert(to, next.removeAt(index as int));
      case 'steer':
        return _deliver(index as int, steer: true);
      default:
        return false;
    }
    _publish(next);
    if (op == 'add') pump();
    return true;
  }

  void pump() {
    if (_scheduled || _sending || _paused || _items.isEmpty || !available()) {
      return;
    }
    _scheduled = true;
    final epoch = _epoch;
    scheduleMicrotask(() {
      if (epoch != _epoch) return;
      _scheduled = false;
      if (!_sending && !_paused && _items.isNotEmpty && available()) {
        unawaited(_deliver(0));
      }
    });
  }

  Future<bool> _deliver(
    int index, {
    bool all = false,
    bool steer = false,
  }) async {
    final text = all ? _items.join('\n\n') : _items[index];
    final epoch = _epoch;
    _sending = true;
    _publish();
    var ok = false;
    try {
      ok = await send(steer ? 'steer' : 'send', text);
    } on Object {
      ok = false;
    }
    if (_epoch != epoch) return false;
    _sending = false;
    if (!ok) {
      _paused = true;
      _publish();
    } else {
      _publish(all ? [] : ([..._items]..removeAt(index)));
      pump();
    }
    return ok;
  }
}
