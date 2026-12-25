import '../../../core/errors/app_failure.dart';

/// Why a membership operation did not happen (CONTRACTS §14.5).
///
/// Every [MembershipRepository] method fails with one of these and with
/// nothing else, so a screen can choose its message with an exhaustive switch.
sealed class MembershipFailure extends AppFailure {
  const MembershipFailure(super.code, {super.detail});
}

/// Too many wrong codes in the window (NFR-06). The limit and the window are
/// deliberately not part of the failure.
final class JoinBlockedFailure extends MembershipFailure {
  /// Creates the failure.
  const JoinBlockedFailure() : super('community-join-blocked');
}

/// The caller was removed from the community and may not join again.
final class MembershipRemovedFailure extends MembershipFailure {
  /// Creates the failure.
  const MembershipRemovedFailure() : super('community-membership-removed');
}

/// The request is no longer pending: somebody decided or cancelled it.
final class MembershipNotPendingFailure extends MembershipFailure {
  /// Creates the failure.
  const MembershipNotPendingFailure() : super('community-not-pending');
}

/// The server refused: the caller may not do this.
final class MembershipNotAllowedFailure extends MembershipFailure {
  /// Creates the failure.
  const MembershipNotAllowedFailure() : super('permission-not-allowed');
}

/// No answer the app can use: no network, a timeout or an unknown reply.
final class CommunityUnavailableFailure extends MembershipFailure {
  /// Creates the failure; [detail] is for developers only.
  const CommunityUnavailableFailure({super.detail})
    : super('community-unavailable');
}
