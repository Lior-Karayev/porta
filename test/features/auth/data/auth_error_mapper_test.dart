import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/supabase/auth_error_mapper.dart';
import 'package:porta/features/auth/data/supabase/session_row_mapper.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

AuthApiException _api(String? code, {String status = '400'}) =>
    AuthApiException('server text', statusCode: status, code: code);

void main() {
  group('mapAuthError (K11 Auth error mapping table)', () {
    test('invalid_credentials is InvalidCredentialsFailure', () {
      expect(
        mapAuthError(_api('invalid_credentials')),
        isA<InvalidCredentialsFailure>(),
      );
    });

    test('user_already_exists and email_exists are EmailAlreadyUsed', () {
      expect(
        mapAuthError(_api('user_already_exists', status: '422')),
        isA<EmailAlreadyUsedFailure>(),
      );
      expect(
        mapAuthError(_api('email_exists', status: '422')),
        isA<EmailAlreadyUsedFailure>(),
      );
    });

    test('weak_password is an input failure on the password', () {
      final byCode = mapAuthError(_api('weak_password', status: '422'));
      expect((byCode as InvalidInputFailure).fields, {AuthInputField.password});
      final byType = mapAuthError(
        AuthWeakPasswordException(
          message: 'weak',
          statusCode: '422',
          reasons: const ['length'],
        ),
      );
      expect((byType as InvalidInputFailure).fields, {AuthInputField.password});
    });

    test('email_address_invalid is an input failure on the email', () {
      final failure = mapAuthError(
        _api('email_address_invalid', status: '422'),
      );
      expect((failure as InvalidInputFailure).fields, {AuthInputField.email});
    });

    test('rate limits, other codes and unknown errors are AuthUnavailable, '
        'never an input failure', () {
      final unidentified = <Object>[
        _api('over_request_rate_limit', status: '429'),
        _api('over_email_send_rate_limit', status: '429'),
        _api('signup_disabled', status: '422'),
        _api('validation_failed', status: '422'),
        _api('unexpected_failure', status: '500'),
        _api(null, status: '500'),
        const AuthApiException('Database error saving new user'),
        AuthRetryableFetchException(),
        TimeoutException('slow'),
        const SocketException('no route'),
        StateError('anything'),
      ];
      for (final error in unidentified) {
        expect(
          mapAuthError(error),
          isA<AuthUnavailableFailure>(),
          reason: '$error',
        );
      }
    });

    test('an AuthFailure passes through unchanged', () {
      const failure = EmailAlreadyUsedFailure();
      expect(identical(mapAuthError(failure), failure), isTrue);
    });

    test('the developer detail names the type, status and code, not the '
        'message', () {
      final failure = mapAuthError(
        const AuthApiException(
          'secret-looking message text',
          statusCode: '500',
          code: 'unexpected_failure',
        ),
      );
      final detail = (failure as AuthUnavailableFailure).detail!;
      expect(detail, contains('500'));
      expect(detail, contains('unexpected_failure'));
      expect(detail, isNot(contains('secret-looking')));
    });
  });

  group('classifySessionError (rejected vs unreachable)', () {
    test('definite refusals reject the session', () {
      final rejected = <Object>[
        AuthSessionMissingException(),
        AuthInvalidJwtException('bad'),
        _api('session_not_found', status: '403'),
        _api('user_not_found', status: '403'),
        _api('bad_jwt', status: '401'),
        _api('refresh_token_not_found', status: '400'),
        const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
        const PostgrestException(message: 'denied', code: 'PGRST302'),
        const PostgrestException(message: 'gateway', code: '401'),
        const PostgrestException(message: 'gateway', code: '403'),
        const PostgrestException(message: 'claims', code: 'PGRST303'),
        // A profile row of another user: the session cannot be trusted.
        const SessionUserMismatchException(),
      ];
      for (final error in rejected) {
        expect(
          classifySessionError(error),
          SessionVerdict.rejected,
          reason: '$error',
        );
      }
    });

    test('everything else only means the server could not be asked', () {
      final unreachable = <Object>[
        TimeoutException('slow'),
        const SocketException('no route'),
        AuthRetryableFetchException(),
        _api('unexpected_failure', status: '500'),
        _api(null, status: '503'),
        const AuthApiException('no status'),
        const PostgrestException(message: 'oops', code: '500'),
        const PostgrestException(message: 'oops'),
        const FormatException('odd'),
        StateError('anything'),
        // Not refusals of the session (QA136-01): a rate limit, a timeout
        // and any other 4xx must never sign the user out.
        _api('over_request_rate_limit', status: '429'),
        _api('over_email_send_rate_limit', status: '429'),
        _api(null, status: '429'),
        _api(null, status: '408'),
        _api('validation_failed', status: '422'),
        _api('unexpected_failure', status: '400'),
        _api('not_found', status: '404'),
        // PGRST300 is a server that has no JWT secret configured, not a
        // refusal of this user's token; PGRST304 and up are not refusals.
        const PostgrestException(message: 'no secret', code: 'PGRST300'),
        const PostgrestException(message: 'other', code: 'PGRST304'),
        const PostgrestException(message: 'other', code: 'PGRST3000'),
        const PostgrestException(message: 'rate', code: '429'),
      ];
      for (final error in unreachable) {
        expect(
          classifySessionError(error),
          SessionVerdict.unreachable,
          reason: '$error',
        );
      }
    });
  });
}
