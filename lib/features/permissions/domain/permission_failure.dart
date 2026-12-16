import '../../../core/errors/app_failure.dart';
import 'permission_validation.dart';

/// An expected failure from `PermissionRepository` (architecture §4).
///
/// The class is `sealed`, so a `switch` over a failure must handle every
/// case. Screens turn [code] into a localised message; tests assert on the
/// type or the code, never on text.
sealed class PermissionFailure extends AppFailure {
  /// Creates a permission failure with a stable [code].
  const PermissionFailure(super.code, {super.detail});
}

/// The input was rejected. [errors] lists each invalid field.
final class PermissionValidationFailure extends PermissionFailure {
  /// Creates the failure with the field [errors] (never empty).
  const PermissionValidationFailure(this.errors) : super('permission-invalid');

  /// What is wrong, field by field.
  final List<PermissionFieldError> errors;
}

/// The caller is not a signed-in approved resident (FD-02.01, PD-F02-8).
final class PermissionNotAllowedFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionNotAllowedFailure() : super('permission-not-allowed');
}

/// No permission with this ID belongs to the caller. Another resident's
/// permission gives exactly this failure too, so its existence is not
/// revealed (FD-02.01).
final class PermissionNotFoundFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionNotFoundFailure() : super('permission-not-found');
}

/// The action is not allowed from the permission's current status, for
/// example resuming a cancelled permission (FD-02.10). Nothing changed.
final class PermissionInvalidTransitionFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionInvalidTransitionFailure()
    : super('permission-invalid-transition');
}

/// The request ID was already used for a create with **different** input
/// (FD-02.16). Nothing changed.
final class PermissionRequestReusedFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionRequestReusedFailure() : super('permission-request-reused');
}

/// The permissions cannot be read or written right now. Nothing was saved
/// (NFR-14).
final class PermissionUnavailableFailure extends PermissionFailure {
  /// Creates the failure; [detail] is for developers only.
  const PermissionUnavailableFailure({super.detail})
    : super('permission-unavailable');
}
