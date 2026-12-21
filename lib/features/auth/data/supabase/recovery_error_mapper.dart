import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/auth_failure.dart';

/// The three network steps of password recovery, each with its own reading
/// of an error (CONTRACTS.md K11, the recovery table).
enum RecoveryStep {
  /// Asking for the email (`resetPasswordForEmail`).
  request,

  /// Exchanging the link's code for a recovery session.
  link,

  /// Saving the new password (`updateUser`).
  newPassword,
}

/// Turns what Supabase Auth answered into the failure the recovery screens
/// show, or **null** when the answer must look like success.
///
/// | Step | Supabase answer | Result |
/// |---|---|---|
/// | request | `over_email_send_rate_limit` (GoTrue's per-user frequency and email quota, answered **only for an existing account**) | `null` (neutral: an answer that depends on the account would reveal it, PR149-01) |
/// | all | any other rate limit (`over_request_rate_limit`, status 429) | [AuthRateLimitedFailure] |
/// | all | network, timeout, 502-504, a non-Auth error | [AuthUnavailableFailure] |
/// | request | `email_address_invalid` | [InvalidInputFailure] (email) |
/// | request | mailer refusal: `email_address_not_authorized`, `unexpected_failure`, status 500 without a code; unknown user | `null` (neutral, AC-14.35) |
/// | request | any other code | [AuthUnavailableFailure] |
/// | link | any other Auth answer (expired, used, no code verifier on this install, refused code) | [AuthRecoveryLinkFailure] |
/// | newPassword | `weak_password` | [InvalidInputFailure] (password) |
/// | newPassword | no or ended session (`session_not_found`, `bad_jwt`, 401, 403, no session) | [AuthRecoveryLinkFailure] |
/// | newPassword | any other code | [AuthUnavailableFailure] |
///
/// The failure's `detail` holds the exception type, status and code, never
/// the message text, the email or the password. Only a **mailer refusal or an
/// unknown address** is neutral: a network error or an unrecognised code is
/// still reported, so a real outage is not hidden behind "check your email".
AuthFailure? mapRecoveryError(Object error, RecoveryStep step) {
  if (error is AuthFailure) return error;
  if (error is TimeoutException || error is AuthRetryableFetchException) {
    return AuthUnavailableFailure(detail: _describe(error));
  }
  if (error is! AuthException) {
    return AuthUnavailableFailure(detail: _describe(error));
  }
  // GoTrue answers `over_email_send_rate_limit` for an address that has an
  // account and was mailed a moment ago, and never for an unknown address.
  // Showing it would tell who has an account, so the request step treats it
  // like an unknown address (PR149-01). The IP limiter
  // (`over_request_rate_limit`) does not depend on the account.
  if (step == RecoveryStep.request &&
      error.code == 'over_email_send_rate_limit') {
    return null;
  }
  if (_isRateLimit(error)) {
    return AuthRateLimitedFailure(detail: _describe(error));
  }
  switch (step) {
    case RecoveryStep.request:
      return _request(error);
    case RecoveryStep.link:
      return AuthRecoveryLinkFailure(detail: _describe(error));
    case RecoveryStep.newPassword:
      return _newPassword(error);
  }
}

AuthFailure? _request(AuthException error) {
  switch (error.code) {
    case 'email_address_invalid':
      return const InvalidInputFailure({AuthInputField.email});
    case 'email_address_not_authorized':
    case 'unexpected_failure':
    case 'user_not_found':
      return null;
  }
  if (error.code == null && error.statusCode == '500') return null;
  return AuthUnavailableFailure(detail: _describe(error));
}

AuthFailure _newPassword(AuthException error) {
  if (error is AuthWeakPasswordException || error.code == 'weak_password') {
    return const InvalidInputFailure({AuthInputField.password});
  }
  if (error is AuthSessionMissingException ||
      error is AuthInvalidJwtException ||
      error.code == 'session_not_found' ||
      error.code == 'bad_jwt' ||
      error.statusCode == '401' ||
      error.statusCode == '403') {
    return AuthRecoveryLinkFailure(detail: _describe(error));
  }
  return AuthUnavailableFailure(detail: _describe(error));
}

bool _isRateLimit(AuthException error) =>
    error.statusCode == '429' ||
    (error.code?.startsWith('over_') ?? false) &&
        (error.code?.endsWith('_rate_limit') ?? false);

String _describe(Object error) {
  if (error is AuthException) {
    return '${error.runtimeType}(status: ${error.statusCode}, '
        'code: ${error.code})';
  }
  return error.runtimeType.toString();
}
