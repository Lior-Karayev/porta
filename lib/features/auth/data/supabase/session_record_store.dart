import 'dart:convert';

import '../../domain/app_user.dart';
import '../local/local_string_storage.dart';
import 'session_row_mapper.dart';

/// What the adapter keeps about a signed-in user on this device, next to the
/// SDK's own session: the last authenticated use (the 30-day rule, NFR-08)
/// and the **display copy** of the user read from the server (AC-14.41).
///
/// It holds no password, no token and no key. The display copy is not
/// authority: it only lets the app show the last known name, role and status
/// when the server cannot be reached; the server re-checks every call
/// (NFR-04, AC-14.14).
class SessionRecord {
  /// Creates a record.
  const SessionRecord({required this.user, required this.lastAuthenticatedAt});

  /// The user as last read from the server.
  final AppUser user;

  /// The last time the server confirmed this session.
  final DateTime lastAuthenticatedAt;
}

/// Saves the [SessionRecord] in the platform's secure storage.
class SessionRecordStore {
  /// Creates the store over [storage].
  const SessionRecordStore(this.storage);

  /// The storage key holding the record JSON.
  static const String storageKey = 'porta.auth.record.v1';

  /// Where the record is saved.
  final LocalStringStorage storage;

  /// Reads the record. Returns null when nothing is saved **or when the
  /// record is unreadable or has an unknown value** (fail closed). Throws only
  /// if the storage itself fails.
  Future<SessionRecord?> read() async {
    final raw = await storage.read(storageKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      String text(String key) {
        final value = json[key];
        if (value is! String) throw FormatException('$key is not text');
        return value;
      }

      final id = text('id');
      if (id.isEmpty) return null;
      final at = DateTime.tryParse(text('lastAuthenticatedAt'));
      if (at == null) return null;
      final community = json['communityId'];
      if (community != null && community is! String) return null;
      return SessionRecord(
        user: AppUser(
          id: id,
          fullName: text('fullName'),
          email: text('email'),
          role: SessionWire.role(text('role')),
          membershipStatus: SessionWire.status(text('membershipStatus')),
          communityId: community as String?,
        ),
        lastAuthenticatedAt: at,
      );
    } on FormatException {
      return null;
    } on UnknownWireValueException {
      return null;
    }
  }

  /// Saves [record].
  Future<void> write(SessionRecord record) {
    final user = record.user;
    return storage.write(
      storageKey,
      jsonEncode({
        'id': user.id,
        'fullName': user.fullName,
        'email': user.email,
        'role': SessionWire.roleToWire(user.role),
        'membershipStatus': SessionWire.statusToWire(user.membershipStatus),
        'communityId': user.communityId,
        'lastAuthenticatedAt': record.lastAuthenticatedAt
            .toUtc()
            .toIso8601String(),
      }),
    );
  }

  /// Removes the record.
  Future<void> clear() => storage.remove(storageKey);
}
