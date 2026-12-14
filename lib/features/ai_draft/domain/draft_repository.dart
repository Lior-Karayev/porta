import '../../../core/errors/app_failure.dart';
import 'permission_draft.dart';

/// The drafts of one user, as read from storage.
class DraftList {
  /// Creates a list result.
  const DraftList({required this.drafts, required this.someUnreadable});

  /// The readable drafts, most recently updated first.
  final List<PermissionDraft> drafts;

  /// Whether some stored data could not be read (corrupt or unknown
  /// version). The screen shows "Some drafts couldn't be read" (AC-13.24).
  final bool someUnreadable;
}

/// The device storage could not be written.
final class DraftStorageFailure extends AppFailure {
  /// Creates the failure; [detail] is for developers only.
  const DraftStorageFailure({super.detail}) : super('draft-storage');
}

/// Saves permission drafts on this device (D-48). Sprint 01 implementation:
/// `LocalDraftRepository` (app-private storage, no network). Drafts stay on
/// the device after sign-out and are listed only for their owner.
abstract interface class DraftRepository {
  /// The drafts of [ownerUserId], most recently updated first. Never throws:
  /// unreadable data gives an empty or partial list with
  /// [DraftList.someUnreadable] set (fail closed).
  Future<DraftList> list({required String ownerUserId});

  /// The draft with [id] if it belongs to [ownerUserId]; otherwise, or if
  /// it cannot be read, `null`. Never throws.
  Future<PermissionDraft?> get({
    required String id,
    required String ownerUserId,
  });

  /// Inserts [draft], or updates the stored draft with the same id and
  /// owner (no duplicate, AC-13.18). Returns what was stored: `updatedAt` is
  /// set to now and `createdAt` is kept from the first save.
  ///
  /// Throws [DraftStorageFailure].
  Future<PermissionDraft> save(PermissionDraft draft);

  /// Deletes the draft with [id] of [ownerUserId]. A missing draft is not an
  /// error. Throws [DraftStorageFailure].
  Future<void> delete({required String id, required String ownerUserId});
}
