import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/supabase/recovery_error_mapper.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

AuthApiException _api(String? code, {String status = '400'}) =>
    AuthApiException('SECRET server text', statusCode: status, code: code);

void main() {
  group('request step', () {
    test('the per-address email limit is neutral: GoTrue answers it only for '
        'an existing account (PR149-01)', () {
      expect(
        mapRecoveryError(
          _api('over_email_send_rate_limit', status: '429'),
          RecoveryStep.request,
        ),
        isNull,
      );
      // At the other steps the same code is an ordinary rate limit.
      expect(
        mapRecoveryError(
          _api('over_email_send_rate_limit', status: '429'),
          RecoveryStep.link,
        ),
        isA<AuthRateLimitedFailure>(),
      );
    });

    test('account-independent rate limits are auth-rate-limited', () {
      for (final error in [
        _api('over_request_rate_limit', status: '429'),
        _api(null, status: '429'),
        _api('over_sms_send_rate_limit'),
      ]) {
        expect(
          mapRecoveryError(error, RecoveryStep.request),
          isA<AuthRateLimitedFailure>(),
          reason: '${error.code} ${error.statusCode}',
        );
      }
    });

    test('mailer refusals and unknown users are neutral (null)', () {
      for (final error in [
        _api('email_address_not_authorized'),
        _api('unexpected_failure', status: '500'),
        _api(null, status: '500'),
        _api('user_not_found', status: '404'),
      ]) {
        expect(
          mapRecoveryError(error, RecoveryStep.request),
          isNull,
          reason: '${error.code} ${error.statusCode}',
        );
      }
    });

    test('an invalid email address is an input failure on the email', () {
      final failure = mapRecoveryError(
        _api('email_address_invalid', status: '422'),
        RecoveryStep.request,
      );
      expect(failure, isA<InvalidInputFailure>());
      expect((failure! as InvalidInputFailure).fields, {AuthInputField.email});
    });

    test('network, timeout, gateway and unknown answers are unavailable, '
        'never neutral', () {
      for (final error in <Object>[
        AuthRetryableFetchException(),
        TimeoutException('slow'),
        StateError('x'),
        _api('brand_new_code', status: '418'),
        _api(null, status: '502'),
      ]) {
        expect(
          mapRecoveryError(error, RecoveryStep.request),
          isA<AuthUnavailableFailure>(),
          reason: '$error',
        );
      }
    });
  });

  group('link step', () {
    test('every Auth answer is the link error: expired, used, no verifier, '
        'refused code', () {
      for (final error in <Object>[
        AuthException('Code verifier could not be found in local storage.'),
        AuthException(
          'Email link is invalid or has expired',
          statusCode: 'otp_expired',
          code: 'access_denied',
        ),
        _api('flow_state_not_found', status: '404'),
        _api('flow_state_expired'),
        AuthPKCEGrantCodeExchangeError('no code'),
      ]) {
        expect(
          mapRecoveryError(error, RecoveryStep.link),
          isA<AuthRecoveryLinkFailure>(),
          reason: '$error',
        );
      }
    });

    test('a network error is unavailable, a rate limit is rate-limited', () {
      expect(
        mapRecoveryError(AuthRetryableFetchException(), RecoveryStep.link),
        isA<AuthUnavailableFailure>(),
      );
      expect(
        mapRecoveryError(
          _api('over_request_rate_limit', status: '429'),
          RecoveryStep.link,
        ),
        isA<AuthRateLimitedFailure>(),
      );
    });
  });

  group('new-password step', () {
    test('a weak password is an input failure on the password', () {
      for (final error in <Object>[
        _api('weak_password', status: '422'),
        AuthWeakPasswordException(
          message: 'weak',
          statusCode: '422',
          reasons: const ['length'],
        ),
      ]) {
        final failure = mapRecoveryError(error, RecoveryStep.newPassword);
        expect(failure, isA<InvalidInputFailure>());
        expect((failure! as InvalidInputFailure).fields, {
          AuthInputField.password,
        });
      }
    });

    test('an ended or missing session is the link error', () {
      for (final error in <Object>[
        AuthSessionMissingException(),
        _api('session_not_found', status: '403'),
        _api('bad_jwt', status: '401'),
        _api(null, status: '401'),
      ]) {
        expect(
          mapRecoveryError(error, RecoveryStep.newPassword),
          isA<AuthRecoveryLinkFailure>(),
          reason: '$error',
        );
      }
    });

    test('anything else is unavailable', () {
      expect(
        mapRecoveryError(
          _api('brand_new_code', status: '418'),
          RecoveryStep.newPassword,
        ),
        isA<AuthUnavailableFailure>(),
      );
    });
  });

  test('the developer detail never carries the server text', () {
    for (final step in RecoveryStep.values) {
      final failure = mapRecoveryError(
        _api('brand_new_code', status: '418'),
        step,
      );
      expect('${failure?.detail}', isNot(contains('SECRET')));
    }
    final limited = mapRecoveryError(
      _api('over_request_rate_limit', status: '429'),
      RecoveryStep.link,
    );
    expect('${limited!.detail}', isNot(contains('SECRET')));
  });
}
