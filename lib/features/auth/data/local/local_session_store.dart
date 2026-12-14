import 'dart:convert';

import 'local_string_storage.dart';

/// What is saved about a signed-in session: **only** the user ID and the
/// time of the last authenticated use (AC-14.15). Role, status and the
/// community are never saved here, so editing this record cannot grant a
/// higher role (AC-14.14).
class StoredSession {
  /// Creates the saved record.
  const StoredSession({
    required this.userId,
    required this.lastAuthenticatedAt,
  });

  /// The signed-in user's ID.
  final String userId;

  /// The last authenticated use.
  final DateTime lastAuthenticatedAt;
}

/// Saves the session on this device (secure storage in the app).
///
/// **Demo-only**, like everything in `data/local/`.
class LocalSessionStore {
  /// Creates the store over [storage].
  const LocalSessionStore(this.storage);

  /// The storage key holding the session JSON.
  static const String storageKey = 'porta.session.v1';

  /// Where the session is saved.
  final LocalStringStorage storage;

  /// Reads the saved session. Returns null when nothing is saved **or when
  /// the record is unreadable** (fail closed, AC-14.12). Throws only if the
  /// storage itself fails.
  Future<StoredSession?> read() async {
    final raw = await storage.read(storageKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final userId = json['userId'];
      final at = json['lastAuthenticatedAt'];
      if (userId is! String || userId.isEmpty || at is! String) return null;
      final parsed = DateTime.tryParse(at);
      if (parsed == null) return null;
      return StoredSession(userId: userId, lastAuthenticatedAt: parsed);
    } on FormatException {
      return null;
    }
  }

  /// Saves [userId] and [lastAuthenticatedAt] (nothing else).
  Future<void> write({
    required String userId,
    required DateTime lastAuthenticatedAt,
  }) {
    return storage.write(
      storageKey,
      jsonEncode({
        'userId': userId,
        'lastAuthenticatedAt': lastAuthenticatedAt.toUtc().toIso8601String(),
      }),
    );
  }

  /// Removes the saved session.
  Future<void> clear() => storage.remove(storageKey);
}
