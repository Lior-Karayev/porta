import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/auth_failure.dart';
import 'session_row_mapper.dart';

/// Turns what Supabase Auth (or the network) answered into an [AuthFailure]
/// (CONTRACTS.md K11, the Auth error mapping table).
///
/// | Supabase answer | Failure |
/// |---|---|
/// | `invalid_credentials` | [InvalidCredentialsFailure] |
/// | `user_already_exists`, `email_exists` | [EmailAlreadyUsedFailure] |
/// | `weak_password` | [InvalidInputFailure] (password) |
/// | `email_address_invalid` | [InvalidInputFailure] (email) |
/// | everything else: rate limits, network, timeouts, server errors, codes
///   this table does not list | [AuthUnavailableFailure] |
///
/// Only an identified code becomes an input failure. A generic server error
/// is never reported as "your input is wrong" (AC-14.24). The failure's
/// `detail` holds the exception type, status and code, never the message
/// text, the email or the password.
AuthFailure mapAuthError(Object error) {
  if (error is AuthFailure) return error;
  if (error is AuthWeakPasswordException) {
    return const InvalidInputFailure({AuthInputField.password});
  }
  if (error is AuthRetryableFetchException) {
    return AuthUnavailableFailure(detail: _describe(error));
  }
  if (error is AuthException) {
    switch (error.code) {
      case 'invalid_credentials':
        return const InvalidCredentialsFailure();
      case 'user_already_exists':
      case 'email_exists':
        return const EmailAlreadyUsedFailure();
      case 'weak_password':
        return const InvalidInputFailure({AuthInputField.password});
      case 'email_address_invalid':
        return const InvalidInputFailure({AuthInputField.email});
    }
    return AuthUnavailableFailure(detail: _describe(error));
  }
  return AuthUnavailableFailure(detail: _describe(error));
}

/// What a failed check of a stored session means.
enum SessionVerdict {
  /// The server answered and no longer accepts the session (revoked, user
  /// deleted, token malformed): sign out, fail closed (AC-14.28).
  rejected,

  /// The server could not be asked or gave no usable answer (no network, a
  /// timeout, a server error): keep the user signed in (NFR-14, AC-14.41).
  unreachable,
}

/// The Auth codes that say the stored session itself is no good (the user or
/// the session is gone, the token is bad), whatever the status.
const Set<String> _sessionRefusalCodes = {
  'session_not_found',
  'session_expired',
  'user_not_found',
  'bad_jwt',
  'refresh_token_not_found',
  'refresh_token_already_used',
};

/// PostgREST's own refusals of the token: PGRST301 (JWT invalid or expired),
/// PGRST302 (anonymous access disabled) and PGRST303 (JWT claims invalid).
/// PGRST300 (no JWT secret configured on the server) is a server problem, not
/// a refusal of this user's session, so it is not here (QA136-01).
final RegExp _postgrestRefusal = RegExp(r'^PGRST30[123]$');

/// Decides whether [error], thrown while checking a stored session, means the
/// server **rejected** it or only could not be reached.
///
/// Only a definite refusal of this session rejects it: a missing or invalid
/// session or JWT, an Auth answer with status 401 or 403 or with one of the
/// session codes above, a PostgREST refusal of the token (PGRST301..303, or a
/// bare 401 or 403 from the gateway), or a profile row for another user.
/// Every other error, including any one this function does not know, a rate
/// limit (429), a timeout (408) and any other status, is
/// [SessionVerdict.unreachable]: a network or server problem never signs the
/// user out.
SessionVerdict classifySessionError(Object error) {
  if (error is TimeoutException) return SessionVerdict.unreachable;
  if (error is AuthRetryableFetchException) return SessionVerdict.unreachable;
  if (error is SessionUserMismatchException) return SessionVerdict.rejected;
  if (error is AuthSessionMissingException ||
      error is AuthInvalidJwtException) {
    return SessionVerdict.rejected;
  }
  if (error is AuthException) {
    final status = int.tryParse(error.statusCode ?? '');
    final refused =
        status == 401 ||
        status == 403 ||
        _sessionRefusalCodes.contains(error.code);
    return refused ? SessionVerdict.rejected : SessionVerdict.unreachable;
  }
  if (error is PostgrestException) {
    final code = error.code ?? '';
    final refused =
        code == '401' || code == '403' || _postgrestRefusal.hasMatch(code);
    return refused ? SessionVerdict.rejected : SessionVerdict.unreachable;
  }
  return SessionVerdict.unreachable;
}

String _describe(Object error) {
  if (error is AuthException) {
    return '${error.runtimeType}(status: ${error.statusCode}, '
        'code: ${error.code})';
  }
  return error.runtimeType.toString();
}
