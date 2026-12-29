import 'package:path/path.dart' as p;
import 'package:synchronized/synchronized.dart';

/// A single queue shared by the desktop cubit and paired devices. Each call
/// can create its own GitService, so a lock on the service would be insufficient.
class GitWriteScope {
  static final _queues = <(String, String), Lock>{};

  static Future<T> run<T>(
    String target,
    String root,
    Future<T> Function() action,
  ) async {
    final windows = p.windows.isAbsolute(root) && !root.startsWith('/');
    final key = (
      target,
      windows
          ? p.windows.normalize(root).toLowerCase()
          : p.posix.normalize(root),
    );
    final queue = _queues.putIfAbsent(key, Lock.new);
    try {
      return await queue.synchronized(action);
    } finally {
      if (!queue.locked && identical(_queues[key], queue)) _queues.remove(key);
    }
  }
}

/// `--` ends options but a pathspec may still match other files. Prefix
/// ambiguous names, including literal names starting with a colon.
String gitLiteralPath(String path) =>
    path.startsWith(':') || path.contains(RegExp(r'[?*\[\\]'))
    ? ':(literal)$path'
    : path;
