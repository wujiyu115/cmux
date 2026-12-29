import '../../../cubits/pairing_client_cubit.dart';
import 'mobile_git_models.dart';

/// Whether [cubit] still mirrors [catalogId] on the same connection generation.
/// Every read and write is pinned to the generation the panel opened on, so a
/// dropped socket or a pane switch can never be written through.
bool mobileGitIsCurrent(
  PairingClientCubit cubit,
  String catalogId,
  int generation,
) =>
    !cubit.isClosed &&
    !cubit.state.reconnecting &&
    cubit.state.activeCatalogId == catalogId &&
    cubit.state.connectGeneration == generation;

void mobileGitRequireCurrent(
  PairingClientCubit cubit,
  String catalogId,
  int generation,
) {
  if (!mobileGitIsCurrent(cubit, catalogId, generation)) {
    throw const MobileGitInactiveException();
  }
}

/// Ticket-bound SCM calls over the paired workbench channel.
///
/// The phone never sends a repository path, command or ref: every argument is
/// limited to the ticket the host issued plus paths the host already listed.
class MobileGitClient {
  MobileGitClient({
    required this.cubit,
    required this.catalogId,
    required this.generation,
  });

  final PairingClientCubit cubit;
  final String catalogId;
  final int generation;

  Future<Map<String, Object?>> _call(
    String action, [
    Map<String, Object?> args = const {},
  ]) async {
    mobileGitRequireCurrent(cubit, catalogId, generation);
    final raw = await cubit.workbench(catalogId, action, args);
    mobileGitRequireCurrent(cubit, catalogId, generation);
    return raw;
  }

  void _throwIfStale(Map<String, Object?> raw) {
    if (raw['error'] == 'stale') throw const MobileGitStaleException();
  }

  Future<MobileGitSnapshot> status() async {
    final raw = await _call('git');
    _throwIfStale(raw);
    return MobileGitSnapshot.fromJson(raw);
  }

  Future<MobileGitDiff> diff({
    required String ticket,
    required String path,
    required bool staged,
  }) async {
    final raw = await _call('scmDiff', {
      'ticket': ticket,
      'path': path,
      'staged': staged,
    });
    _throwIfStale(raw);
    return MobileGitDiff.fromJson(raw);
  }

  Future<MobileGitHistoryPage> history({
    required String ticket,
    required int skip,
  }) async {
    final raw = await _call('scmHistory', {'ticket': ticket, 'skip': skip});
    _throwIfStale(raw);
    return MobileGitHistoryPage.fromJson(raw);
  }

  Future<MobileGitCommitFilesPage> commitFiles({
    required String ticket,
    required String sha,
  }) async {
    final raw = await _call('scmCommitFiles', {'ticket': ticket, 'sha': sha});
    _throwIfStale(raw);
    return MobileGitCommitFilesPage.fromJson(raw);
  }

  Future<MobileGitDiff> commitDiff({
    required String ticket,
    required String sha,
    required String path,
  }) async {
    final raw = await _call('scmCommitDiff', {
      'ticket': ticket,
      'sha': sha,
      'path': path,
    });
    _throwIfStale(raw);
    return MobileGitDiff.fromJson(raw);
  }

  /// Raw `git diff` for one file scope plus the id that authorises applying a
  /// line selection to it. The host remembers a single patch id, so calling
  /// this again invalidates the previous selection.
  Future<MobileGitPatch> patch({
    required String ticket,
    required String path,
    required bool staged,
  }) async {
    final raw = await _call('scmPatch', {
      'ticket': ticket,
      'path': path,
      'staged': staged,
    });
    final failure = MobileGitWriteResult.failureOf(raw);
    if (failure != null) {
      if (failure == MobileGitWriteFailure.stale) {
        throw const MobileGitStaleException();
      }
      throw MobileGitPatchException(failure);
    }
    final diff = raw['diff'];
    final patchId = raw['patchId'];
    if (diff is! String || patchId is! String || patchId.isEmpty) {
      throw const MobileGitPatchException(MobileGitWriteFailure.failed);
    }
    return MobileGitPatch(diff: diff, patchId: patchId);
  }

  /// Applies the selected line ids of [patchId]. Line ids come from
  /// [GitPatchLine.id]; the host caps the list at 5000 entries.
  Future<MobileGitWriteResult> applyPatch({
    required String ticket,
    required String patchId,
    required List<int> lines,
  }) async {
    final raw = await _call('scmApplyPatch', {
      'ticket': ticket,
      'patchId': patchId,
      'lines': lines,
    });
    return MobileGitWriteResult.fromJson(raw);
  }

  Future<MobileGitWriteResult> write({
    required String ticket,
    required String op,
    List<String>? paths,
    String? message,
  }) async {
    final raw = await _call('scmWrite', {
      'ticket': ticket,
      'op': op,
      if (paths != null) 'paths': paths,
      if (message != null) 'message': message,
    });
    return MobileGitWriteResult.fromJson(raw);
  }
}
