/// The signed-in user's community as features need it (PD-F02-20): its ID,
/// its name and its IANA time zone.
class CommunityInfo {
  /// Creates the community information.
  const CommunityInfo({
    required this.id,
    required this.name,
    required this.timeZone,
  });

  /// Stable community ID.
  final String id;

  /// Display name.
  final String name;

  /// IANA time-zone name, for example `Asia/Jerusalem` (E-01 `timeZone`).
  /// Permission times are entered and shown in this zone.
  final String timeZone;
}

/// Tells which community the app works in.
///
/// The session knows the user's community ID but not its time zone, so
/// features that convert local times (P-F02) read it here.
abstract interface class CommunityContext {
  /// The current community. Throws an `AppFailure` with code
  /// `community-unavailable` if it cannot be read, or `permission-not-allowed`
  /// if the server says that the user is no approved member.
  Future<CommunityInfo> current();
}
