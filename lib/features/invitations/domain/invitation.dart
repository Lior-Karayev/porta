/// The private invitation of one permission (Master PRD E-07, P-F03 §11).
///
/// Every permission has exactly one invitation, created together with it.
/// The token itself is never stored: only its SHA-256 [tokenDigest], which
/// the guest page's server function uses to look the invitation up (P-F04).
/// The full link is kept for the owner alone ([linkForOwner]), so the
/// resident can share it again from any of their devices (FR-15).
///
/// The invitation is kept after the permission is cancelled, so an old link
/// shows the "cancelled" state instead of "invalid".
class Invitation {
  /// Creates an invitation. Only a repository creates one.
  const Invitation({
    required this.id,
    required this.permissionId,
    required this.tokenDigest,
    required this.linkForOwner,
    required this.createdAt,
  });

  /// Stable invitation ID.
  final String id;

  /// The permission it belongs to. Unique: one invitation per permission.
  final String permissionId;

  /// SHA-256 of the token, as 64 lowercase hex characters (NFR-05).
  final String tokenDigest;

  /// The full link with the token, readable only by the permission's owner.
  final String linkForOwner;

  /// When it was created (UTC).
  final DateTime createdAt;
}
