import 'app_user.dart';
import 'auth_failure.dart';
import 'recovery_link.dart';

/// Registers users, signs them in and out, and restores their session.
///
/// Screens and business logic use only this interface, so a backend adapter
/// can replace `LocalAuthRepository` in the composition root without any
/// other change (AC-14.20).
abstract interface class AuthRepository {
  /// Creates an account and signs the new user in (FR-01).
  ///
  /// There is no role parameter: nobody can register as an administrator
  /// (D-49, AC-14.19). The local demo store creates a [UserRole.resident]
  /// with [MembershipStatus.approved] in the demo community (Demo Mode,
  /// D-49); a backend creates [MembershipStatus.none] until the user joins.
  ///
  /// Throws [InvalidInputFailure], [EmailAlreadyUsedFailure],
  /// [AuthUnavailableFailure] or, when the server wants the email confirmed
  /// before it gives a session, [SignUpPendingConfirmation] (#210).
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  });

  /// Signs in and saves the session on this device (FR-01).
  ///
  /// Throws [InvalidCredentialsFailure] or [AuthUnavailableFailure].
  Future<AuthSession> signIn({required String email, required String password});

  /// Signs out and removes the saved session on this device (NFR-08).
  /// Never throws: the local session is always cleared.
  Future<void> signOut();

  /// Restores the session saved on this device, or returns `null`.
  ///
  /// This is "persistent sign-in": call it at app start. It returns `null`
  /// (fail closed, never throws) when there is no saved session, it cannot
  /// be read, its user no longer exists, or it has expired
  /// (`AuthRules.isSessionExpired`). Role and status come from the user
  /// store, not from the saved record (AC-14.14). A successful restore
  /// counts as authenticated use and moves `lastAuthenticatedAt` to now.
  Future<AuthSession?> currentSession();

  /// The session over time, `null` meaning signed out. Drives the route
  /// guard through `SessionController`.
  ///
  /// A new listener first receives the current value (after
  /// [currentSession] has run), then one event per change.
  Stream<AuthSession?> sessionChanges();

  /// Asks for a password-reset email (FR-01 reset, AC-14.34).
  ///
  /// **Neutral:** it returns normally for an address that has no account and
  /// when the mail server refuses the address, so the answer never tells
  /// whether an account exists (AC-14.35). The email is checked for shape
  /// first and no request is made for a malformed one.
  ///
  /// Throws [InvalidInputFailure] (email), [AuthRateLimitedFailure] or
  /// [AuthUnavailableFailure].
  Future<void> requestPasswordReset({required String email});

  /// Handles a reset link that opened the app (AC-14.36, AC-14.37).
  ///
  /// With a valid link the app holds a short **recovery session** that can do
  /// one thing: [completePasswordReset]. It is not a sign-in: [currentSession]
  /// and [sessionChanges] stay signed out. Returns
  /// [RecoveryLinkOutcome.ignored] for a link that is not a reset link or
  /// while a user is signed in.
  ///
  /// Throws [AuthRecoveryLinkFailure] for an expired or used link and for a
  /// link opened on another device or install, [AuthRateLimitedFailure] or
  /// [AuthUnavailableFailure].
  Future<RecoveryLinkOutcome> openRecoveryLink(Uri link);

  /// Saves the new password of the recovery session and ends that session,
  /// so the user signs in again with the new password (AC-14.36).
  ///
  /// The length is checked first and no request is made for a short
  /// password (AC-14.38). Throws [InvalidInputFailure] (password),
  /// [AuthRecoveryLinkFailure] when there is no recovery session,
  /// [AuthRateLimitedFailure] or [AuthUnavailableFailure].
  Future<void> completePasswordReset({required String newPassword});

  /// Drops the recovery session without changing the password. Never throws.
  Future<void> cancelPasswordReset();

  /// Reads the signed-in user's role and membership from the server again and
  /// publishes the new session on [sessionChanges] (P-F01.3, F013-6).
  ///
  /// Returns the current session, or null when nobody is signed in or the
  /// server no longer accepts the session. Throws `AuthUnavailableFailure`
  /// when the server cannot be asked; the session then stays as it was, so
  /// being offline never signs anybody out.
  Future<AuthSession?> refreshSession();
}
