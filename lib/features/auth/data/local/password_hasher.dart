import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../../core/ids/request_id.dart';

/// A password hash and the random salt that was used to make it.
class SaltedHash {
  /// Creates a pair from its two saved strings.
  const SaltedHash({required this.salt, required this.hash});

  /// Random per-user salt (hex).
  final String salt;

  /// SHA-256 of the salt and the password (hex).
  final String hash;
}

/// Hashes passwords for the **demo-only** local user store (AC-14.15).
///
/// A random salt per user is mixed into SHA-256 so two users with the same
/// password get different hashes. This keeps the plain password out of
/// storage, but it is not a production password scheme: a real backend uses
/// a slow hash such as Argon2 or bcrypt. The local store is not security.
abstract final class PasswordHasher {
  /// Hashes [password] with a new random salt.
  static SaltedHash create(String password) {
    final salt = newClientRequestId();
    return SaltedHash(salt: salt, hash: _digest(salt, password));
  }

  /// Whether [password] matches [expected]. The comparison does not stop at
  /// the first different character.
  static bool matches(String password, SaltedHash expected) {
    final actual = _digest(expected.salt, password);
    if (actual.length != expected.hash.length) return false;
    var difference = 0;
    for (var i = 0; i < actual.length; i++) {
      difference |= actual.codeUnitAt(i) ^ expected.hash.codeUnitAt(i);
    }
    return difference == 0;
  }

  static String _digest(String salt, String password) =>
      sha256.convert(utf8.encode('$salt:$password')).toString();
}
