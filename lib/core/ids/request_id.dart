import 'dart:math';

final Random _random = Random.secure();

/// Returns a new random ID, such as `3f9c0a1b6d2e4f708192a3b4c5d6e7f8`
/// (32 hex characters, 128 bits). Used for local user and draft IDs and for
/// idempotent create requests. It is not a secret.
String newClientRequestId() {
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
