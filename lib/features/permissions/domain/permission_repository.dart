import 'permission.dart';
import 'permission_view.dart';

/// Creates, reads and changes the signed-in resident's permissions (P-F02,
/// architecture §3.5 extended additively, PD-F02-10).
///
/// Callers never pass a resident or community ID: the implementation takes
/// them from the session (FD-02.01). Every method throws a
/// `PermissionFailure` subtype when it fails:
///
/// - `PermissionNotAllowedFailure`: the caller is not a signed-in approved
///   resident (every method);
/// - `PermissionNotFoundFailure`: the ID is unknown or belongs to someone
///   else;
/// - `PermissionUnavailableFailure`: storage or network failed. Its
///   `maybeStored` says whether the change may have been stored anyway.
abstract interface class PermissionRepository {
  /// Creates a one-time permission from [input] (FR-06).
  ///
  /// [clientRequestId] makes the call idempotent (FD-02.16): the same ID
  /// with the same input returns the first result and creates nothing new.
  /// The same ID with different input throws
  /// `PermissionRequestReusedFailure`. Invalid input throws
  /// `PermissionValidationFailure`.
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  });

  /// Creates a recurring permission from [input] (FR-07). The dates and
  /// times stay local to the community time zone (FD-02.07). Idempotency
  /// and failures are the same as for [createOneTimePermission].
  Future<PermissionView> createRecurringPermission({
    required NewRecurringPermission input,
    required String clientRequestId,
  });

  /// The caller's own permissions, newest first (FD-02.12).
  Future<List<PermissionView>> listMyPermissions();

  /// One of the caller's permissions.
  Future<PermissionView> getPermission(String permissionId);

  /// Suspends an active or scheduled permission (FR-10). Suspending a
  /// suspended permission succeeds and changes nothing. Any other status
  /// throws `PermissionInvalidTransitionFailure`.
  Future<PermissionView> suspendPermission(String permissionId);

  /// Resumes a suspended permission (FR-10); the status is derived again and
  /// the window and counter are unchanged. Resuming a permission whose
  /// stored status is already active succeeds and changes nothing. A
  /// cancelled permission throws `PermissionInvalidTransitionFailure`.
  Future<PermissionView> resumePermission(String permissionId);

  /// Cancels a permission for good, from any status (FR-11). Cancelling a
  /// cancelled permission succeeds and changes nothing.
  Future<PermissionView> cancelPermission(String permissionId);

  /// Turns the entry notification of one permission on or off (FR-29,
  /// PD-F02-18). It is a preference: the window, the limit and the status do
  /// not change (FD-02.13). Setting the value it already has succeeds and
  /// changes nothing. A cancelled permission throws
  /// `PermissionInvalidTransitionFailure`.
  Future<PermissionView> setNotifyOnEntry(String permissionId, bool notify);
}
