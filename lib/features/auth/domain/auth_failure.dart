import '../../../core/errors/app_failure.dart';

/// A sign-up field that can be invalid.
enum AuthInputField {
  /// Empty or longer than `AuthRules.fullNameMaxLength`.
  fullName,

  /// Not shaped like an email address.
  email,

  /// Shorter than `AuthRules.minPasswordLength` (a weak password).
  password,
}

/// An expected authentication failure.
///
/// `sealed` means these are the only kinds, so a `switch` over an
/// [AuthFailure] must handle every one of them.
sealed class AuthFailure extends AppFailure {
  /// Creates an authentication failure with a stable [code].
  const AuthFailure(super.code, {super.detail});
}

/// Sign-in: the email or password is wrong, or the account does not exist.
/// It never says which of the two was wrong.
final class InvalidCredentialsFailure extends AuthFailure {
  /// Creates the failure.
  const InvalidCredentialsFailure() : super('auth-invalid-credentials');
}

/// Sign-up: an account with this email already exists.
final class EmailAlreadyUsedFailure extends AuthFailure {
  /// Creates the failure.
  const EmailAlreadyUsedFailure() : super('auth-email-already-used');
}

/// Sign-up: one or more fields are invalid. A too-short password is reported
/// here with [AuthInputField.password] (a weak password).
final class InvalidInputFailure extends AuthFailure {
  /// Creates the failure for the invalid [fields] (never empty).
  const InvalidInputFailure(this.fields) : super('auth-invalid-input');

  /// Which fields are invalid.
  final Set<AuthInputField> fields;
}

/// Sign-up: the server accepted the request but gave no session, because
/// the project asks users to confirm their email first (#210). It is an
/// expected outcome, not an error: the screen tells the user to confirm the
/// address and sign in.
///
/// The server gives it for a new address and for one that was never
/// confirmed. An existing **confirmed** address is not this outcome: it keeps
/// [EmailAlreadyUsedFailure] (AC-14.3).
final class SignUpPendingConfirmation extends AuthFailure {
  /// Creates the outcome.
  const SignUpPendingConfirmation() : super('auth-signup-confirmation-pending');
}

/// The authentication service or the device storage cannot be used now.
final class AuthUnavailableFailure extends AuthFailure {
  /// Creates the failure; [detail] is for developers only.
  const AuthUnavailableFailure({super.detail}) : super('auth-unavailable');
}

/// Password recovery: the reset link cannot be used. It has expired, was
/// already used, was opened on another device or app install than the one
/// that asked for it (PKCE, AC-14.37), or the recovery session has ended
/// before the new password was saved. No password was changed; the user asks
/// for a new link.
final class AuthRecoveryLinkFailure extends AuthFailure {
  /// Creates the failure; [detail] is for developers only.
  const AuthRecoveryLinkFailure({super.detail})
    : super('auth-recovery-link-expired');
}

/// Password recovery: the server limits how often a reset can be asked or
/// used (AC-14.38). The user is told to try again later, never the server's
/// own message.
final class AuthRateLimitedFailure extends AuthFailure {
  /// Creates the failure; [detail] is for developers only.
  const AuthRateLimitedFailure({super.detail}) : super('auth-rate-limited');
}
