import '../../../core/errors/app_failure.dart';

/// An expected failure from `InvitationRepository` (architecture §4).
///
/// The class is `sealed`, so a `switch` over a failure must handle every
/// case. Screens turn the failure into a localised message; tests assert on
/// the type or the [code], never on text.
sealed class InvitationFailure extends AppFailure {
  /// Creates an invitation failure with a stable [code].
  const InvitationFailure(super.code, {super.detail});
}

/// The caller does not own the permission, or is not a signed-in resident
/// (FR-15, AC-05.7). No link or token is returned. Another resident's
/// permission gives this failure too, so its existence is not revealed.
final class InvitationNotOwnerFailure extends InvitationFailure {
  /// Creates the failure.
  const InvitationNotOwnerFailure() : super('invitation-not-owner');
}

/// The link cannot be read right now (offline or a server error). Nothing
/// changed; the resident can try again (AC-05.9).
final class InvitationUnavailableFailure extends InvitationFailure {
  /// Creates the failure; [detail] is for developers only.
  const InvitationUnavailableFailure({super.detail})
    : super('invitation-unavailable');
}
