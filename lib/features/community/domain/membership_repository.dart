/// The answer to a join request (CONTRACTS §14.3). A wrong code is a normal
/// answer, not a failure.
enum JoinOutcome {
  /// The caller's request is in the community (pending or already approved).
  joined,

  /// No community has this code.
  codeNotFound,

  /// The caller already belongs to, or waits for, another community.
  alreadyMember,
}

/// What an administrator decides about a pending request (FR-05).
enum MembershipDecision {
  /// The applicant becomes a resident.
  approve,

  /// The applicant is turned down and may apply again.
  reject,
}

/// One request waiting for the administrator's decision.
class PendingMember {
  /// Creates a pending request.
  const PendingMember({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.requestedAt,
  });

  /// The applicant.
  final String userId;

  /// The applicant's name.
  final String fullName;

  /// The applicant's email, shown only to the administrator.
  final String email;

  /// When the request was made (an instant, not a wall-clock time).
  final DateTime requestedAt;
}

/// The form of a join code the server compares: trimmed and upper-case
/// (F013-1).
String normalizeJoinCode(String code) => code.trim().toUpperCase();

/// Joining a community and deciding join requests (P-F01.3).
///
/// The server decides who may do what; the app only shows the answers. Every
/// method throws a `MembershipFailure` when the operation did not happen. No
/// method retries or queues anything. After a change the caller reads the
/// session again (F013-6).
abstract interface class MembershipRepository {
  /// Asks to join the community with [code].
  Future<JoinOutcome> join(String code);

  /// Withdraws the caller's own pending request.
  Future<void> cancelJoin();

  /// The requests waiting for a decision, oldest first. Administrators only.
  Future<List<PendingMember>> listPending();

  /// Approves or rejects the request of [userId]. Administrators only.
  Future<void> decide(String userId, MembershipDecision decision);

  /// The name of the caller's community, or null when the server gives none.
  Future<String?> communityName();
}
