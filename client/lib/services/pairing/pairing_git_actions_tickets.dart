import 'dart:collection';
import 'dart:math';

import '../git/git_patch_service.dart';

/// How long one source-control ticket stays usable.
///
/// Every `git` poll the phone makes issues a fresh ticket, so a short window is
/// enough for the round trip from "list rendered" to "write confirmed" while
/// bounding how long a leaked ticket could be replayed.
const Duration pairingScmTicketTtl = Duration(minutes: 10);

/// Live tickets kept per subscription. The phone polls `git` periodically, so
/// only the newest few can still be on screen.
const int _maxTicketsPerSubscription = 4;

/// One authorized view of a repository, handed to the phone as `ticket`.
///
/// It is the phone's only handle for reading a diff or asking for a write: the
/// phone never names a repository, a command or a directory, it just presents a
/// ticket the host itself minted for this subscription and work tree.
class PairingScmTicket {
  PairingScmTicket({
    required this.id,
    required this.root,
    required this.paneId,
    required this.fingerprint,
    required this.stagedPaths,
    required this.unstagedPaths,
    required this.untrackedPaths,
    required this.expiresAt,
    this.historyHead = '',
  });

  final String id;

  /// Absolute work-tree root the ticket was minted for.
  final String root;

  /// Pane the subscription was bound to when the ticket was minted.
  final String paneId;

  /// Digest of everything the phone was shown: HEAD, staged index content,
  /// branch/upstream/divergence, conflict flag and the advertised item list.
  final String fingerprint;

  /// Paths the phone was actually shown, per area. Any write or diff naming a
  /// path outside these sets is refused.
  final Set<String> stagedPaths;
  final Set<String> unstagedPaths;
  final Set<String> untrackedPaths;

  final DateTime expiresAt;
  final String historyHead;

  // Restrict history to commits listed for this exact subscription. Keep only
  // the most recent file list so an old detail route cannot authorize a path.
  final advertisedCommits = <String>{};
  String? openCommit;
  Set<String> commitPaths = const {};

  // One open patch per ticket. A second preview displaces an in-flight read.
  String? _patchId;
  GitPatchSnapshot? _patch;

  String startPreview() {
    _patch = null;
    return _patchId = PairingScmTicketStore._token();
  }

  bool finishPreview(String id, GitPatchSnapshot patch) {
    if (_patchId != id) return false;
    _patch = patch;
    return true;
  }

  GitPatchSnapshot? preview(String id) => _patchId == id ? _patch : null;
}

/// Tickets of one pairing subscription.
///
/// The store is attached to the subscription's `active` callback with an
/// [Expando] so it lives exactly as long as the subscription does: when the
/// RPC handler drops its guard closure, the store goes with it.
class PairingScmTicketStore {
  PairingScmTicketStore({DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final LinkedHashMap<String, PairingScmTicket> _tickets =
      LinkedHashMap<String, PairingScmTicket>();
  static final Random _random = Random.secure();

  /// Mints a ticket for [root], dropping expired and surplus ones first.
  String issue({
    required String root,
    required String paneId,
    required String fingerprint,
    required Set<String> stagedPaths,
    required Set<String> unstagedPaths,
    required Set<String> untrackedPaths,
    String historyHead = '',
  }) {
    final now = _now();
    _purge(now);
    final id = _token();
    _tickets[id] = PairingScmTicket(
      id: id,
      root: root,
      paneId: paneId,
      fingerprint: fingerprint,
      stagedPaths: Set<String>.unmodifiable(stagedPaths),
      unstagedPaths: Set<String>.unmodifiable(unstagedPaths),
      untrackedPaths: Set<String>.unmodifiable(untrackedPaths),
      expiresAt: now.add(pairingScmTicketTtl),
      historyHead: historyHead,
    );
    while (_tickets.length > _maxTicketsPerSubscription) {
      _tickets.remove(_tickets.keys.first);
    }
    return id;
  }

  /// Live ticket for [id], or null when unknown or expired.
  PairingScmTicket? find(String id) {
    final now = _now();
    _purge(now);
    final ticket = _tickets[id];
    if (ticket == null || !now.isBefore(ticket.expiresAt)) return null;
    return ticket;
  }

  /// Drops every live ticket.
  ///
  /// Called after a successful write (and by the legacy `stage`/`unstage`
  /// actions): tickets are single-use, so the phone has to re-read `git` before
  /// it can act again. This is what makes a replay of an already applied write
  /// impossible even when that write leaves the status unchanged.
  void invalidateAll() => _tickets.clear();

  void _purge(DateTime now) {
    _tickets.removeWhere((_, ticket) => !now.isBefore(ticket.expiresAt));
  }

  static String _token() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

final Expando<PairingScmTicketStore> _stores = Expando<PairingScmTicketStore>(
  'pairingScmTickets',
);

/// Ticket store bound to the subscription whose guard callback is [active].
///
/// `PairingRpcHandler` hands the same callback to every `workbench.call` of one
/// subscription, so it identifies the subscription without any extra plumbing.
PairingScmTicketStore pairingScmTicketStore(bool Function() active) =>
    _stores[active] ??= PairingScmTicketStore();
