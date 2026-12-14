
/// The FR-01 / NFR-08 account rules. The sign-up form checks them for fast
/// feedback; the repository (and later the backend) checks them again.
abstract final class AuthRules {
  /// Shortest allowed password (FR-01).
  static const int minPasswordLength = 8;

  /// Longest allowed full name, in characters, after trimming.
  static const int fullNameMaxLength = 80;

  /// A session unused for longer than this is expired (NFR-08, AC-14.16).
  static const Duration sessionMaxIdle = Duration(days: 30);

  static final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Whether [email] looks like an email address (`name@domain.tld`).
  /// A shape check only: it cannot tell whether the address exists.
  static bool isPlausibleEmail(String email) =>
      _emailShape.hasMatch(email.trim());

  /// Whether a session last used at [lastAuthenticatedAt] has expired at
  /// [now]: exactly 30 days still restores, 30 days and one second does not.
  static bool isSessionExpired({
    required DateTime lastAuthenticatedAt,
    required DateTime now,
  }) => now.difference(lastAuthenticatedAt) > sessionMaxIdle;
}
