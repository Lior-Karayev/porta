/// The calls the membership adapter makes, so that it can be tested without a
/// network. Each method returns the decoded response of one RPC
/// (CONTRACTS §14.3, §5.5) and throws what the client throws.
abstract interface class MembershipPort {
  /// `join_community(p_code)`.
  Future<Object?> joinCommunity(String code);

  /// `cancel_join()`.
  Future<void> cancelJoin();

  /// `list_pending_members()`.
  Future<Object?> listPendingMembers();

  /// `decide_member(p_user_id, p_decision)`.
  Future<Object?> decideMember(String userId, String decision);

  /// `get_community_context()`.
  Future<Object?> communityContext();
}

/// The server refused a membership call with the registered error [code].
class MembershipRefused implements Exception {
  /// Creates the refusal.
  const MembershipRefused(this.code);

  /// The server's error code, for example `rate-limited`.
  final String code;
}
