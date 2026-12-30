import 'guest_invitation.dart';

/// Reads an invitation as a guest does: with the token of the link and
/// without an account (FR-22, P-F03.3 §11).
///
/// This is the guest's side. The resident who shares the link uses
/// `InvitationRepository`.
abstract interface class GuestInvitationRepository {
  /// What the invitation behind [token] is now. Looking changes nothing.
  ///
  /// A wrong [token] is an answer, not an error: it gives
  /// `GuestInvitation.invalidLink()`. Throws `InvitationUnavailableFailure`
  /// when there is no complete answer of the server (offline, too slow, an
  /// error), so the screen never shows a guess.
  ///
  /// The token is a secret: an implementation never writes it to a log, a
  /// file, an address or an error text (NFR-05).
  Future<GuestInvitation> status(String token);
}
