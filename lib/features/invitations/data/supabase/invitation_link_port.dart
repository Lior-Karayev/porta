/// The small slice of the Supabase client that the invitation link needs, as
/// a port (an interface the adapter owns).
///
/// `SupabaseInvitationRepository` talks only to this port, so its unit tests
/// use a fake and need no network and no plugin. `SupabaseInvitationLinkPort`
/// is the one implementation that touches `supabase_flutter`.
library;

/// The server refused `link_for` with a registered code (CONTRACTS.md §7).
enum InvitationLinkRefusal {
  /// `invitation-not-owner`: the permission is not the caller's own, or does
  /// not exist. The server gives one answer for both (FR-15).
  notOwner,

  /// `permission-not-allowed`: the caller has no approved membership.
  notAllowed,
}

/// Thrown by [InvitationLinkPort.tokenFor] when the server refused the call.
class InvitationLinkRefused implements Exception {
  /// Creates the refusal.
  const InvitationLinkRefused(this.reason);

  /// Why the server refused.
  final InvitationLinkRefusal reason;

  @override
  String toString() => 'InvitationLinkRefused(${reason.name})';
}

/// Calls `link_for(p_permission_id)` for the signed-in user.
abstract interface class InvitationLinkPort {
  /// The token of the caller's own invitation, or null when the server no
  /// longer has it (its secret was removed with an account).
  ///
  /// Throws [InvitationLinkRefused] for a registered refusal, a
  /// [FormatException] for an answer of the wrong shape, and any other
  /// exception for a network or server failure. The token is a secret: never
  /// put the returned value in a log or in an error text.
  Future<String?> tokenFor(String permissionId);
}
