import '../../domain/invitation_failure.dart';
import '../../domain/invitation_repository.dart';
import '../../domain/invitation_token.dart';
import 'invitation_link_port.dart';

/// Reads the invitation link of the signed-in resident's permission from the
/// server (`link_for()`, P-F03.2 §11).
///
/// The server made the token when the permission was created, so the link is
/// the same on every device of the owner (AC-05.14). The server returns only
/// the token; this class adds the address of the guest page in front of it.
///
/// The link is never stored on the device, and neither the token nor a server
/// message ever reaches a log or an error text (NFR-05). This class never
/// makes a token of its own: when something is missing, S-05 shows its error
/// state instead of a link that no server knows (AC-05.21, AC-05.23).
class SupabaseInvitationRepository implements InvitationRepository {
  /// Creates the repository.
  ///
  /// [inviteBaseUrl] is `AppConfig.inviteBaseUrl`: the checked address of the
  /// guest page, or null when the build has none.
  const SupabaseInvitationRepository({
    required this._port,
    required this._inviteBaseUrl,
  });

  /// The shape of a server token (D-64): 32 bytes as base64url without
  /// padding.
  static final RegExp _tokenFormat = RegExp(r'^[A-Za-z0-9_-]{43}$');

  final InvitationLinkPort _port;
  final String? _inviteBaseUrl;

  @override
  Future<String> linkFor(String permissionId) async {
    final baseUrl = _inviteBaseUrl;
    if (baseUrl == null) {
      // Without an address there is no link to build, so nothing is asked.
      throw const InvitationUnavailableFailure(
        detail: 'PORTA_INVITE_BASE_URL is missing or invalid',
      );
    }
    final String? token;
    try {
      token = await _port.tokenFor(permissionId);
    } on InvitationLinkRefused {
      // Both refusals look the same to the user: the link is not available.
      throw const InvitationNotOwnerFailure();
    } on Object catch (error) {
      // Offline, timeout or an unknown server error. Only the type is kept:
      // the text of an unknown error is not ours to repeat.
      throw InvitationUnavailableFailure(detail: '${error.runtimeType}');
    }
    if (token == null || !_tokenFormat.hasMatch(token)) {
      throw const InvitationUnavailableFailure(
        detail: 'link_for returned no usable token',
      );
    }
    return invitationLink(baseUrl, token);
  }
}
