import 'dart:convert';

import '../../domain/app_user.dart';
import 'local_string_storage.dart';
import 'password_hasher.dart';

/// A user as saved by the local store: the [AppUser] plus the salted
/// password hash. The password itself is never stored (AC-14.15).
class StoredUser {
  /// Creates a saved user.
  const StoredUser({required this.user, required this.password});

  /// The user's profile.
  final AppUser user;

  /// The salted hash of the user's password.
  final SaltedHash password;

  /// Converts to JSON.
  Map<String, Object?> toJson() => {
    'id': user.id,
    'fullName': user.fullName,
    'email': user.email,
    'role': user.role.name,
    'membershipStatus': user.membershipStatus.name,
    'communityId': user.communityId,
    'passwordSalt': password.salt,
    'passwordHash': password.hash,
  };

  /// Reads a user from JSON, or throws [FormatException] if it is invalid.
  factory StoredUser.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('user record is not an object');
    }
    String text(String key) {
      final value = json[key];
      if (value is! String || value.isEmpty) {
        throw FormatException('missing or invalid "$key"');
      }
      return value;
    }

    final role = UserRole.values.asNameMap()[text('role')];
    final status = MembershipStatus.values
        .asNameMap()[text('membershipStatus')];
    if (role == null || status == null) {
      throw const FormatException('unknown role or status');
    }
    final community = json['communityId'];
    if (community != null && community is! String) {
      throw const FormatException('invalid "communityId"');
    }
    return StoredUser(
      user: AppUser(
        id: text('id'),
        fullName: text('fullName'),
        email: text('email'),
        role: role,
        membershipStatus: status,
        communityId: community as String?,
      ),
      password: SaltedHash(
        salt: text('passwordSalt'),
        hash: text('passwordHash'),
      ),
    );
  }
}

/// Saves the users of the **demo-only** local backend as one JSON list
/// (`shared_preferences` in the app).
///
/// Emails are saved already trimmed and lower-cased; callers compare in that
/// form.
class LocalUserStore {
  /// Creates the store over [storage].
  const LocalUserStore(this.storage);

  /// The storage key holding the users JSON.
  static const String storageKey = 'porta.users.v1';

  /// Where the users are saved.
  final LocalStringStorage storage;

  /// Reads every saved user. Returns an empty list when nothing is saved.
  /// Throws [FormatException] when the saved data is corrupt.
  Future<List<StoredUser>> readAll() async {
    final raw = await storage.read(storageKey);
    if (raw == null) return const [];
    final json = jsonDecode(raw);
    if (json is! List<dynamic>) {
      throw const FormatException('users data is not a list');
    }
    return json.map(StoredUser.fromJson).toList(growable: false);
  }

  /// Replaces all saved users with [users].
  Future<void> writeAll(List<StoredUser> users) => storage.write(
    storageKey,
    jsonEncode(users.map((u) => u.toJson()).toList()),
  );
}
