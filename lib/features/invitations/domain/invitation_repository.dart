/// Reads the invitation link of the signed-in resident's permission
/// (P-F03 §11).
///
/// The app contract has **only** [linkFor]. Creating invitations, making
/// tokens and looking them up are server operations (NFR-04): the server
/// creates the invitation inside P-F02's create transaction
/// (`create_invitation`, PD-F02-17), and the guest page's server function
/// finds it by token digest (P-F04). There is deliberately no `createFor`
/// and no `findByToken` here.
abstract interface class InvitationRepository {
  /// The invitation link of [permissionId], for example
  /// `https://<host>/i/#<token>` (FD-04.01: the token is in the `#`
  /// fragment, never in the path or a query string).
  ///
  /// Only the permission's owner may read it, from any of their devices
  /// (FR-15). Throws `InvitationNotOwnerFailure` for anyone else, including
  /// administrators (AC-05.7), and `InvitationUnavailableFailure` when it
  /// cannot be read right now (AC-05.9).
  Future<String> linkFor(String permissionId);
}
