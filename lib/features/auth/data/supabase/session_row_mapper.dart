import '../../domain/app_user.dart';
import 'auth_port.dart';

/// Thrown when the server sends a value the app does not know. An unknown
/// value is an adapter error, never a silent default (CONTRACTS.md K9, C9).
class UnknownWireValueException implements Exception {
  /// Creates the exception for [value] of the enum [enumName].
  const UnknownWireValueException(this.enumName, this.value);

  /// The enum, for example `membership_role`.
  final String enumName;

  /// The value the server sent.
  final String value;

  @override
  String toString() => 'UnknownWireValueException(unknown $enumName value)';
}

/// Thrown when `get_my_session()` answered with the row of another user than
/// the one the session belongs to. A session that cannot be matched to its
/// profile is not trusted: at restore it is rejected (fail closed, QA136-05).
class SessionUserMismatchException extends FormatException {
  /// Creates the exception.
  const SessionUserMismatchException()
    : super('get_my_session: row is for another user');
}

/// The wire casing of the shared enums: SQL stores UPPER_CASE text, the Dart
/// name is the same word in lowerCamelCase (CONTRACTS.md §7.2, C9).
abstract final class SessionWire {
  /// SQL role value → [UserRole]. The values are `RESIDENT` and `ADMIN`.
  static UserRole role(String value) =>
      _find('membership_role', UserRole.values, (role) => role.name, value);

  /// SQL membership status of `get_my_session()` → [MembershipStatus]. The
  /// values are `NONE`, `PENDING`, `APPROVED`, `REJECTED` and `REMOVED`.
  static MembershipStatus status(String value) => _find(
    'session_membership_status',
    MembershipStatus.values,
    (status) => status.name,
    value,
  );

  /// The SQL value of [role].
  static String roleToWire(UserRole role) => role.name.toUpperCase();

  /// The SQL value of [status].
  static String statusToWire(MembershipStatus status) =>
      status.name.toUpperCase();

  static T _find<T>(
    String enumName,
    List<T> values,
    String Function(T) dartName,
    String wire,
  ) {
    for (final value in values) {
      if (dartName(value).toUpperCase() == wire) return value;
    }
    throw UnknownWireValueException(enumName, wire);
  }
}

/// Builds the [AppUser] from the Auth user and the `get_my_session()` row
/// (CONTRACTS.md §5.5; there is no `users` table, D-67).
///
/// - a null `role` (no active membership) is [UserRole.resident]: least
///   privilege;
/// - a null `community_id` is no community;
/// - a null `membership_status` or any unknown value throws
///   [UnknownWireValueException] (never a default);
/// - a row for another user id throws [FormatException] (fail closed).
AppUser userFromSessionRow(MySessionRow row, AuthPortUser authUser) {
  if (row.userId != authUser.id) {
    throw const SessionUserMismatchException();
  }
  final status = row.membershipStatus;
  if (status == null) {
    throw const UnknownWireValueException('session_membership_status', 'null');
  }
  final role = row.role;
  return AppUser(
    id: authUser.id,
    fullName: row.fullName,
    email: authUser.email,
    role: role == null ? UserRole.resident : SessionWire.role(role),
    membershipStatus: SessionWire.status(status),
    communityId: row.communityId,
  );
}
