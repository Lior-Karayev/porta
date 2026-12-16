import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The number of random bytes in a token: 32 bytes = 256 bits, well above
/// the 128-bit minimum of NFR-05.
const int invitationTokenBytes = 32;

/// Makes a new invitation token (PD-F03-1).
///
/// The token is [invitationTokenBytes] random bytes from a
/// cryptographically secure generator (`Random.secure()`), written as
/// base64url **without** `=` padding: 43 characters from `A–Z a–z 0–9 - _`,
/// safe inside a URL fragment.
///
/// On the server, `create_invitation` makes the token (NFR-04). The app uses
/// this function only in the local demo stand-in (D-53). Tests pass a seeded
/// [random] to get a known token; the app always uses the default.
String generateInvitationToken([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = Uint8List(invitationTokenBytes);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = source.nextInt(256);
  }
  return encodeInvitationToken(bytes);
}

/// Writes raw token [bytes] as base64url without padding.
String encodeInvitationToken(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// The digest that is stored instead of the token (NFR-05): SHA-256 of the
/// token's characters (UTF-8), as 64 lowercase hex characters.
///
/// Because only the digest is stored, someone who reads the stored data
/// still cannot rebuild a working link. The same digest must be computed by
/// P-F04's lookup (Q-25: shared test vectors).
String invitationTokenDigest(String token) =>
    sha256.convert(utf8.encode(token)).toString();

/// Builds the guest link from [baseUrl] (for example `https://<host>/i/`)
/// and [token]: `<baseUrl>#<token>` (FD-04.01).
///
/// The token goes in the `#` fragment, which browsers never send to a
/// server, so it does not appear in server logs or referrer headers.
String invitationLink(String baseUrl, String token) => '$baseUrl#$token';
