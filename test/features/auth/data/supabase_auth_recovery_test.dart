// Password recovery on the Supabase adapter (P-F01.2 slice 2, #83):
// AC-14.34 to AC-14.38, over the fake port (no network, no plugin).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';
import 'package:porta/features/auth/domain/recovery_link.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/fake_auth_port.dart';
import '../../../helpers/fake_clock.dart';

const _email = 'resident@demo.porta.test';
const _oldPassword = 'resident-pass-1';
const _newPassword = 'a-brand-new-pass-2';

class _Device {
  _Device() {
    port.addAccount(
      email: _email,
      password: _oldPassword,
      fullName: 'Demo Resident',
      role: 'RESIDENT',
      communityId: '11111111-1111-4111-8111-111111111111',
      status: 'APPROVED',
    );
  }

  final FakeAuthPort port = FakeAuthPort();
  final InMemoryStringStorage storage = InMemoryStringStorage();
  final FakeClock clock = FakeClock(DateTime.utc(2026, 12, 22, 9));
  final List<SupabaseAuthRepository> _made = [];

  SupabaseAuthRepository repository({PreSignOutHooks? hooks}) {
    final repository = SupabaseAuthRepository(
      port: port,
      clock: clock,
      records: SessionRecordStore(storage),
      hooks: hooks,
      requestTimeout: const Duration(milliseconds: 100),
      restoreTimeout: const Duration(milliseconds: 100),
      signOutTimeout: const Duration(milliseconds: 50),
    );
    _made.add(repository);
    return repository;
  }

  Future<void> close() async {
    for (final repository in _made) {
      await repository.dispose();
    }
  }
}

Future<Object?> _failureOf(Future<Object?> Function() action) async {
  try {
    await action();
  } on Object catch (error) {
    return error;
  }
  return null;
}

AuthApiException _api(String? code, {String status = '400'}) =>
    AuthApiException('server text', statusCode: status, code: code);

void main() {
  late _Device device;
  late SupabaseAuthRepository auth;

  setUp(() {
    device = _Device();
    auth = device.repository();
  });
  tearDown(() => device.close());

  /// Asks for a reset and opens the link on the same install.
  Future<RecoveryLinkOutcome> openLinkOnSameInstall() async {
    await auth.requestPasswordReset(email: _email);
    return auth.openRecoveryLink(device.port.linkFor(_email));
  }

  group('asking for a reset (AC-14.34, AC-14.35)', () {
    test('an existing account: the reset is requested with the normalised '
        'email and the call returns normally (AC-14.34)', () async {
      await auth.requestPasswordReset(email: '  Resident@Demo.Porta.TEST ');
      expect(device.port.resetRequests, [_email]);
    });

    test('an unknown address gets the same answer: no failure '
        '(AC-14.35)', () async {
      await auth.requestPasswordReset(email: 'nobody@example.com');
      expect(device.port.resetRequests, ['nobody@example.com']);
    });

    test('a mailer refusal on hosted (address not in the organisation) is '
        'neutral too (AC-14.35)', () async {
      for (final refusal in <Object>[
        _api('email_address_not_authorized'),
        _api('unexpected_failure', status: '500'),
        _api(null, status: '500'),
        _api('user_not_found', status: '404'),
      ]) {
        device.port.nextResetError = refusal;
        await auth.requestPasswordReset(email: _email);
      }
    });

    test('a malformed email is refused before any request '
        '(InvalidInputFailure on the email)', () async {
      for (final bad in ['', 'plain', 'a@b', 'a b@c.de']) {
        final failure = await _failureOf(
          () => auth.requestPasswordReset(email: bad),
        );
        expect(failure, isA<InvalidInputFailure>());
        expect((failure! as InvalidInputFailure).fields, {
          AuthInputField.email,
        });
      }
      expect(device.port.calls, isEmpty);
    });

    test(
      'the per-address email limit gives the same neutral answer as an '
      'unknown address: it exists only for real accounts (PR149-01)',
      () async {
        device.port.nextResetError = _api(
          'over_email_send_rate_limit',
          status: '429',
        );
        await auth.requestPasswordReset(email: _email);
        device.port.nextResetError = _api(
          'over_email_send_rate_limit',
          status: '429',
        );
        await auth.requestPasswordReset(email: 'nobody@example.com');
      },
    );

    test('an account-independent rate limit (the IP limiter, a bare 429) is '
        'auth-rate-limited, never the server text (AC-14.38)', () async {
      for (final answer in <Object>[
        _api('over_request_rate_limit', status: '429'),
        _api(null, status: '429'),
      ]) {
        device.port.nextResetError = answer;
        final failure = await _failureOf(
          () => auth.requestPasswordReset(email: _email),
        );
        expect(failure, isA<AuthRateLimitedFailure>());
        expect((failure! as AuthRateLimitedFailure).code, 'auth-rate-limited');
        expect(
          '${(failure as AuthRateLimitedFailure).detail}',
          isNot(contains('server text')),
        );
      }
    });

    test('no network or an unrecognised answer is not hidden behind the '
        'neutral confirmation', () async {
      device.port.offline = true;
      expect(
        await _failureOf(() => auth.requestPasswordReset(email: _email)),
        isA<AuthUnavailableFailure>(),
      );
      device.port.offline = false;
      device.port.nextResetError = _api('brand_new_code', status: '418');
      expect(
        await _failureOf(() => auth.requestPasswordReset(email: _email)),
        isA<AuthUnavailableFailure>(),
      );
    });

    test(
      'a request that never answers ends as AuthUnavailableFailure',
      () async {
        device.port.recoveryGate = Completer<void>();
        expect(
          await _failureOf(() => auth.requestPasswordReset(email: _email)),
          isA<AuthUnavailableFailure>(),
        );
      },
    );
  });

  group('opening the reset link (AC-14.36, AC-14.37)', () {
    test('on the install that asked: the new-password form is ready and the '
        'app is still signed out', () async {
      final seen = <Object?>[];
      final subscription = auth.sessionChanges().listen(seen.add);
      addTearDown(subscription.cancel);

      expect(
        await openLinkOnSameInstall(),
        RecoveryLinkOutcome.passwordFormReady,
      );

      expect(device.port.hasRecoverySession, isTrue);
      expect(await auth.currentSession(), isNull);
      expect(
        device.port.hasRecoverySession,
        isTrue,
        reason: 'kept for the form',
      );
      await Future<void>.delayed(Duration.zero);
      expect(seen.whereType<Object>(), isEmpty, reason: 'never signed in');
    });

    test('the recovery session leaves no saved record, so a restart cannot '
        'restore it (fail closed)', () async {
      await openLinkOnSameInstall();
      expect(device.storage.values[SessionRecordStore.storageKey], isNull);

      final restarted = device.repository();
      expect(await restarted.currentSession(), isNull);
      expect(device.port.hasSession, isFalse, reason: 'ended at restore');
    });

    test('an expired link (error in the URL) is auth-recovery-link-expired '
        'and no session exists (AC-14.37)', () async {
      await auth.requestPasswordReset(email: _email);
      final expired = Uri.parse(
        '$recoveryRedirectUrl?error=access_denied&error_code=otp_expired'
        '&error_description=Email+link+is+invalid+or+has+expired',
      );
      final failure = await _failureOf(() => auth.openRecoveryLink(expired));
      expect(failure, isA<AuthRecoveryLinkFailure>());
      expect(
        (failure! as AuthRecoveryLinkFailure).code,
        'auth-recovery-link-expired',
      );
      expect(device.port.hasSession, isFalse);
    });

    test('a link that was already used fails the second time '
        '(AC-14.37)', () async {
      await openLinkOnSameInstall();
      await auth.cancelPasswordReset();
      final failure = await _failureOf(
        () => auth.openRecoveryLink(device.port.linkFor(_email)),
      );
      expect(failure, isA<AuthRecoveryLinkFailure>());
      expect(device.port.hasSession, isFalse);
    });

    test('a second tap on the link while the new-password form is open is '
        'ignored: the open recovery session survives (PR149-02)', () async {
      await openLinkOnSameInstall();
      final used = Uri.parse(
        '$recoveryRedirectUrl?error=access_denied'
        '&error_code=otp_expired&error_description=used',
      );
      expect(await auth.openRecoveryLink(used), RecoveryLinkOutcome.ignored);
      expect(
        await auth.openRecoveryLink(device.port.linkFor(_email)),
        RecoveryLinkOutcome.ignored,
      );
      expect(device.port.exchangedLinks.length, 1);
      expect(device.port.hasRecoverySession, isTrue);
      await auth.completePasswordReset(newPassword: _newPassword);
      expect(device.port.accounts[_email]!.password, _newPassword);
    });

    test('a link exchange that failed leaves no session behind, also when it '
        'finishes after the timeout (PR149-05)', () async {
      await auth.requestPasswordReset(email: _email);
      device.port.recoveryGate = Completer<void>();
      expect(
        await _failureOf(
          () => auth.openRecoveryLink(device.port.linkFor(_email)),
        ),
        isA<AuthUnavailableFailure>(),
      );
      // The SDK finishes the exchange after the repository gave up.
      device.port.recoveryGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // The repository notices the session nobody asked for and ends it by
      // itself (RQA-B-06); a failed link attempt afterwards changes nothing.
      expect(device.port.hasSession, isFalse, reason: 'no stray session');
      final failure = await _failureOf(
        () => auth.openRecoveryLink(
          Uri.parse('$recoveryRedirectUrl?error=access_denied'),
        ),
      );
      expect(failure, isA<AuthRecoveryLinkFailure>());
      expect(device.port.hasSession, isFalse);
    });

    test('a link opened on another device or install (no code verifier '
        'here) fails with the link error (AC-14.37)', () async {
      final failure = await _failureOf(
        () => auth.openRecoveryLink(device.port.linkFor(_email)),
      );
      expect(failure, isA<AuthRecoveryLinkFailure>());
      expect(device.port.hasSession, isFalse);
    });

    test('an older link fails after a newer request replaced the '
        'verifier', () async {
      await auth.requestPasswordReset(email: _email);
      await auth.requestPasswordReset(email: 'other@example.com');
      final failure = await _failureOf(
        () => auth.openRecoveryLink(device.port.linkFor(_email)),
      );
      expect(failure, isA<AuthRecoveryLinkFailure>());
    });

    test('a link for an unknown address (nothing was mailed) fails '
        'cleanly', () async {
      await auth.requestPasswordReset(email: 'nobody@example.com');
      final failure = await _failureOf(
        () => auth.openRecoveryLink(device.port.linkFor('nobody@example.com')),
      );
      expect(failure, isA<AuthRecoveryLinkFailure>());
    });

    test('a link that is not a reset link is ignored and the port is not '
        'called', () async {
      for (final other in [
        Uri.parse('https://example.com/?code=x'),
        Uri.parse('il.ac.kinneret.porta://invite/?code=x'),
        Uri.parse('other.scheme://recovery-callback/?code=x'),
      ]) {
        expect(await auth.openRecoveryLink(other), RecoveryLinkOutcome.ignored);
      }
      expect(device.port.exchangedLinks, isEmpty);
    });

    test('while a user is signed in the link is ignored: it never replaces '
        'the running session', () async {
      await auth.signIn(email: _email, password: _oldPassword);
      await auth.requestPasswordReset(email: _email);
      expect(
        await auth.openRecoveryLink(device.port.linkFor(_email)),
        RecoveryLinkOutcome.ignored,
      );
      expect(device.port.exchangedLinks, isEmpty);
      expect((await auth.currentSession())?.user.email, _email);
    });

    test('a network error is auth-unavailable, a rate limit is '
        'auth-rate-limited', () async {
      await auth.requestPasswordReset(email: _email);
      device.port.offline = true;
      expect(
        await _failureOf(
          () => auth.openRecoveryLink(device.port.linkFor(_email)),
        ),
        isA<AuthUnavailableFailure>(),
      );
      device.port.offline = false;
      device.port.nextExchangeError = _api(
        'over_request_rate_limit',
        status: '429',
      );
      expect(
        await _failureOf(
          () => auth.openRecoveryLink(device.port.linkFor(_email)),
        ),
        isA<AuthRateLimitedFailure>(),
      );
    });

    test('a link exchange that never answers ends as auth-unavailable, not '
        'a hang', () async {
      await auth.requestPasswordReset(email: _email);
      device.port.recoveryGate = Completer<void>();
      expect(
        await _failureOf(
          () => auth.openRecoveryLink(device.port.linkFor(_email)),
        ),
        isA<AuthUnavailableFailure>(),
      );
    });

    test('cold start: the link is accepted before the restore runs, and the '
        'restore does not end the recovery session', () async {
      await auth.requestPasswordReset(email: _email);
      final restored = auth.currentSession();
      final opened = auth.openRecoveryLink(device.port.linkFor(_email));
      expect(await restored, isNull);
      expect(await opened, RecoveryLinkOutcome.passwordFormReady);

      // The other order: the link first, then the restore.
      expect(await auth.currentSession(), isNull);
      expect(device.port.hasRecoverySession, isTrue);
      await auth.completePasswordReset(newPassword: _newPassword);
    });
  });

  test('cold start with a stale SDK session: the restore ends it, and a link '
      'that arrived meanwhile keeps its recovery session', () async {
    // The SDK still holds a session (no saved record), a reset was asked
    // earlier, and the link starts the app while the restore runs.
    device.port.restoreStoredSession(_email);
    await auth.requestPasswordReset(email: _email);
    final restored = auth.currentSession();
    final opened = auth.openRecoveryLink(device.port.linkFor(_email));

    expect(await restored, isNull);
    expect(await opened, RecoveryLinkOutcome.passwordFormReady);
    // Let the restore's background revocation run behind the link.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(device.port.hasRecoverySession, isTrue);
    await auth.completePasswordReset(newPassword: _newPassword);
    expect(device.port.accounts[_email]!.password, _newPassword);
  });

  test('production order: a 30-day restore runs its hook and its '
      'revocation before a later link is exchanged (PR149-07)', () async {
    var hookRuns = 0;
    final hooks = PreSignOutHooks()
      ..register(() async {
        hookRuns++;
      });
    // Only one repository follows the port, as in the app: a second one would
    // take the first one's sign-in for a stray session (RQA-B-06).
    await auth.dispose();
    final old = device.repository(hooks: hooks);
    await old.signIn(email: _email, password: _oldPassword);
    // The app is closed for 31 days; the SDK still holds the old session.
    device.clock.advance(const Duration(days: 31));
    final restarted = device.repository(hooks: hooks);
    expect(await restarted.currentSession(), isNull);
    // The link opens after the restore, as `main` awaits the restore first.
    device.port.calls.clear();
    await _failureOf(
      () => restarted.openRecoveryLink(device.port.linkFor(_email)),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(hookRuns, 1, reason: 'the pre-sign-out hook ran for the old user');
    expect(device.port.calls.first, 'signOut', reason: 'revocation first');
    expect(device.port.calls, contains('exchangeRecoveryLink'));
  });

  group('saving the new password (AC-14.36, AC-14.38)', () {
    test('saves the password, ends the recovery session and the user signs in '
        'with the new password only', () async {
      await openLinkOnSameInstall();
      await auth.completePasswordReset(newPassword: _newPassword);

      expect(device.port.updatedPasswords, [_newPassword]);
      expect(device.port.hasSession, isFalse);
      expect(await auth.currentSession(), isNull);

      expect(
        await _failureOf(
          () => auth.signIn(email: _email, password: _oldPassword),
        ),
        isA<InvalidCredentialsFailure>(),
      );
      final session = await auth.signIn(email: _email, password: _newPassword);
      expect(session.user.email, _email);
    });

    test('a too-short password is refused before any request and keeps the '
        'recovery session (AC-14.38)', () async {
      await openLinkOnSameInstall();
      device.port.calls.clear();
      final failure = await _failureOf(
        () => auth.completePasswordReset(newPassword: '1234567'),
      );
      expect(failure, isA<InvalidInputFailure>());
      expect((failure! as InvalidInputFailure).fields, {
        AuthInputField.password,
      });
      expect(device.port.calls, isEmpty);
      expect(device.port.hasRecoverySession, isTrue);

      await auth.completePasswordReset(newPassword: '12345678');
    });

    test('without an accepted link there is nothing to save to: link error and '
        'no request', () async {
      final failure = await _failureOf(
        () => auth.completePasswordReset(newPassword: _newPassword),
      );
      expect(failure, isA<AuthRecoveryLinkFailure>());
      expect(device.port.updatedPasswords, isEmpty);
    });

    test('a signed-in session is not a recovery session: it cannot be used to '
        'change the password this way', () async {
      await auth.signIn(email: _email, password: _oldPassword);
      expect(
        await _failureOf(
          () => auth.completePasswordReset(newPassword: _newPassword),
        ),
        isA<AuthRecoveryLinkFailure>(),
      );
      expect(device.port.updatedPasswords, isEmpty);
    });

    test('a rate limit says try again later and keeps the session so the user '
        'can retry (AC-14.38)', () async {
      await openLinkOnSameInstall();
      device.port.nextUpdateError = _api(
        'over_request_rate_limit',
        status: '429',
      );
      expect(
        await _failureOf(
          () => auth.completePasswordReset(newPassword: _newPassword),
        ),
        isA<AuthRateLimitedFailure>(),
      );
      await auth.completePasswordReset(newPassword: _newPassword);
      expect(device.port.accounts[_email]!.password, _newPassword);
    });

    test('the server judging the password weak is an input failure on the '
        'password', () async {
      await openLinkOnSameInstall();
      device.port.nextUpdateError = _api('weak_password', status: '422');
      final failure = await _failureOf(
        () => auth.completePasswordReset(newPassword: _newPassword),
      );
      expect(failure, isA<InvalidInputFailure>());
      expect(device.port.hasRecoverySession, isTrue);
    });

    test('the recovery session ended on the server: link error, the session '
        'is dropped and nothing changed', () async {
      await openLinkOnSameInstall();
      device.port.revoked = true;
      expect(
        await _failureOf(
          () => auth.completePasswordReset(newPassword: _newPassword),
        ),
        isA<AuthRecoveryLinkFailure>(),
      );
      expect(device.port.hasSession, isFalse);
      expect(device.port.accounts[_email]!.password, _oldPassword);
    });

    test('no network keeps the recovery session for a retry', () async {
      await openLinkOnSameInstall();
      device.port.offline = true;
      expect(
        await _failureOf(
          () => auth.completePasswordReset(newPassword: _newPassword),
        ),
        isA<AuthUnavailableFailure>(),
      );
      device.port.offline = false;
      await auth.completePasswordReset(newPassword: _newPassword);
    });
  });

  group('leaving recovery', () {
    test(
      'cancel drops the recovery session without changing the password',
      () async {
        await openLinkOnSameInstall();
        await auth.cancelPasswordReset();
        expect(device.port.hasSession, isFalse);
        expect(device.port.accounts[_email]!.password, _oldPassword);
        // Nothing left to save to.
        expect(
          await _failureOf(
            () => auth.completePasswordReset(newPassword: _newPassword),
          ),
          isA<AuthRecoveryLinkFailure>(),
        );
      },
    );

    test(
      'cancel without a recovery session does nothing and never throws',
      () async {
        await auth.signIn(email: _email, password: _oldPassword);
        await auth.cancelPasswordReset();
        expect(device.port.hasSession, isTrue, reason: 'a real session stays');
      },
    );

    test('a failed sign-in after the link still drops the recovery session '
        '(PR149-05)', () async {
      await openLinkOnSameInstall();
      expect(
        await _failureOf(
          () => auth.signIn(email: _email, password: 'wrong-password'),
        ),
        isA<InvalidCredentialsFailure>(),
      );
      expect(device.port.hasSession, isFalse);
      expect(
        await _failureOf(
          () => auth.completePasswordReset(newPassword: _newPassword),
        ),
        isA<AuthRecoveryLinkFailure>(),
      );
    });

    test('signing in after the link replaces the recovery session', () async {
      await openLinkOnSameInstall();
      final session = await auth.signIn(email: _email, password: _oldPassword);
      expect(session.user.email, _email);
      expect(
        await _failureOf(
          () => auth.completePasswordReset(newPassword: _newPassword),
        ),
        isA<AuthRecoveryLinkFailure>(),
        reason: 'a normal session cannot save a recovery password',
      );
      expect((await auth.currentSession())?.user.email, _email);
    });
  });
}
