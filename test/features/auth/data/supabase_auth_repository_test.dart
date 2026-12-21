import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/auth_port.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/fake_auth_port.dart';
import '../../../helpers/fake_clock.dart';

const _residentEmail = 'resident@demo.porta.test';
const _residentPassword = 'resident-pass-1';
const _adminEmail = 'admin@demo.porta.test';
const _communityId = '11111111-1111-4111-8111-111111111111';

/// A fake server, a device storage and a clock, shared by the repositories
/// of one test. A second repository over the same three models an app
/// restart.
class _Device {
  _Device() {
    port.addAccount(
      email: _residentEmail,
      password: _residentPassword,
      fullName: 'Demo Resident',
      role: 'RESIDENT',
      communityId: _communityId,
      status: 'APPROVED',
    );
    port.addAccount(
      email: _adminEmail,
      password: _residentPassword,
      fullName: 'Demo Admin',
      role: 'ADMIN',
      communityId: _communityId,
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
      requestTimeout: const Duration(milliseconds: 200),
      restoreTimeout: const Duration(milliseconds: 200),
      hookTimeout: const Duration(milliseconds: 50),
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

  /// The raw saved record, or null.
  Map<String, dynamic>? get record {
    final raw = storage.values[SessionRecordStore.storageKey];
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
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

void main() {
  late _Device device;
  late SupabaseAuthRepository auth;

  setUp(() {
    device = _Device();
    auth = device.repository();
  });
  tearDown(() => device.close());

  group('sign-up (AC-14.22 to AC-14.24)', () {
    test('creates the account, signs in and starts with status none, role '
        'resident and no community (AC-14.22)', () async {
      final session = await auth.signUp(
        fullName: '  Noa Levi  ',
        email: '  Noa@Example.COM ',
        password: 'long-enough-1',
      );

      expect(session.user.fullName, 'Noa Levi');
      expect(session.user.email, 'noa@example.com');
      expect(session.role, UserRole.resident);
      expect(session.membershipStatus, MembershipStatus.none);
      expect(session.communityId, isNull);
      expect(session.lastAuthenticatedAt, device.clock.now());
      // The server was sent the Dart-trimmed name and the normalised email.
      expect(device.port.lastSignUpName, 'Noa Levi');
      expect(device.port.lastEmail, 'noa@example.com');
      expect(device.port.accounts.containsKey('noa@example.com'), isTrue);
      expect((await auth.currentSession())!.user, session.user);
    });

    test('saves the display copy and the time, never a password or a token '
        '(AC-14.15)', () async {
      await auth.signUp(
        fullName: 'Noa Levi',
        email: 'noa@example.com',
        password: 'long-enough-1',
      );
      final record = device.record!;
      expect(record['membershipStatus'], 'NONE');
      expect(record['role'], 'RESIDENT');
      expect(record['communityId'], isNull);
      expect(record['lastAuthenticatedAt'], isA<String>());
      final raw = device.storage.values.values.join();
      expect(raw, isNot(contains('long-enough-1')));
      expect(raw.toLowerCase(), isNot(contains('token')));
    });

    test('an existing email, compared after trim and lower case, is '
        'EmailAlreadyUsedFailure and creates no second account '
        '(AC-14.23)', () async {
      final before = device.port.accounts.length;
      final error = await _failureOf(
        () => auth.signUp(
          fullName: 'Someone',
          email: '  RESIDENT@demo.porta.test ',
          password: 'long-enough-1',
        ),
      );
      expect(error, isA<EmailAlreadyUsedFailure>());
      expect(device.port.accounts.length, before);
      expect(device.storage.values, isEmpty);
      expect(device.port.hasSession, isFalse);
    });

    test(
      'invalid input is refused before any network call (AC-14.24)',
      () async {
        final cases = <String, ({String name, String email, String password})>{
          'empty name': (
            name: '',
            email: 'a@example.com',
            password: 'long-enough-1',
          ),
          'blank name': (
            name: '   ',
            email: 'a@example.com',
            password: 'long-enough-1',
          ),
          'name over 80': (
            name: 'a' * 81,
            email: 'a@example.com',
            password: 'long-enough-1',
          ),
          'short password': (
            name: 'Noa',
            email: 'a@example.com',
            password: '1234567',
          ),
          'bad email': (name: 'Noa', email: 'nope', password: 'long-enough-1'),
        };
        for (final entry in cases.entries) {
          final error = await _failureOf(
            () => auth.signUp(
              fullName: entry.value.name,
              email: entry.value.email,
              password: entry.value.password,
            ),
          );
          expect(error, isA<InvalidInputFailure>(), reason: entry.key);
        }
        expect(device.port.calls, isEmpty);
      },
    );

    test(
      'names follow the shared vectors in test/fixtures (AC-14.24)',
      () async {
        final vectors =
            jsonDecode(
                  File('test/fixtures/full_name_vectors.json')
                      .readAsStringSync(),
                )['cases']
                as List;
        var n = 0;
        for (final raw in vectors.cast<Map<String, dynamic>>()) {
          final text =
              '${raw['prefix'] ?? ''}'
              '${(raw['value'] as String) * (raw['times'] as int? ?? 1)}'
              '${raw['suffix'] ?? ''}';
          final result = await _failureOf(
            () => auth.signUp(
              fullName: text,
              email: 'vector${n++}@example.com',
              password: 'long-enough-1',
            ),
          );
          if (raw['valid'] as bool) {
            expect(result, isNull, reason: raw['label'] as String);
            await auth.signOut();
          } else {
            expect(
              result,
              isA<InvalidInputFailure>(),
              reason: raw['label'] as String,
            );
          }
        }
      },
    );

    test('a server error that cannot be identified is AuthUnavailable, '
        'never an input failure (AC-14.24)', () async {
      device.port.nextSignUpError = const AuthApiException(
        'Database error saving new user',
        statusCode: '500',
        code: 'unexpected_failure',
      );
      expect(
        await _failureOf(
          () => auth.signUp(
            fullName: 'Noa',
            email: 'noa@example.com',
            password: 'long-enough-1',
          ),
        ),
        isA<AuthUnavailableFailure>(),
      );
      device.port.nextSignUpError = const AuthApiException(
        'Unprocessable',
        statusCode: '422',
        code: 'validation_failed',
      );
      expect(
        await _failureOf(
          () => auth.signUp(
            fullName: 'Noa',
            email: 'noa@example.com',
            password: 'long-enough-1',
          ),
        ),
        isA<AuthUnavailableFailure>(),
      );
    });

    test('an identified weak-password answer is an input failure on the '
        'password', () async {
      device.port.nextSignUpError = AuthWeakPasswordException(
        message: 'weak',
        statusCode: '422',
        reasons: const ['length'],
      );
      final error = await _failureOf(
        () => auth.signUp(
          fullName: 'Noa',
          email: 'noa@example.com',
          password: 'long-enough-1',
        ),
      );
      expect((error! as InvalidInputFailure).fields, {AuthInputField.password});
    });

    test(
      'no network: AuthUnavailable and nothing is stored (AC-14.31)',
      () async {
        device.port.offline = true;
        expect(
          await _failureOf(
            () => auth.signUp(
              fullName: 'Noa',
              email: 'noa@example.com',
              password: 'long-enough-1',
            ),
          ),
          isA<AuthUnavailableFailure>(),
        );
        expect(device.storage.values, isEmpty);
        expect(device.port.hasSession, isFalse);
      },
    );

    test('an answer without a session (email confirmation on) is '
        'AuthUnavailable, not a signed-in user', () async {
      device.port.sessionOnSignUp = false;
      expect(
        await _failureOf(
          () => auth.signUp(
            fullName: 'Noa',
            email: 'noa@example.com',
            password: 'long-enough-1',
          ),
        ),
        isA<AuthUnavailableFailure>(),
      );
      expect(device.storage.values, isEmpty);
    });

    test('if the profile cannot be read after the account was created the '
        'device is left signed out', () async {
      device.port.nextFetchError = AuthRetryableFetchException();
      expect(
        await _failureOf(
          () => auth.signUp(
            fullName: 'Noa',
            email: 'noa@example.com',
            password: 'long-enough-1',
          ),
        ),
        isA<AuthUnavailableFailure>(),
      );
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
    });
  });

  group('sign-in (AC-14.25, AC-14.26, AC-14.31)', () {
    test('reads role and status from the server (AC-14.25)', () async {
      final session = await auth.signIn(
        email: _residentEmail,
        password: _residentPassword,
      );
      expect(session.role, UserRole.resident);
      expect(session.membershipStatus, MembershipStatus.approved);
      expect(session.communityId, _communityId);
      expect(session.user.fullName, 'Demo Resident');
      expect(session.user.email, _residentEmail);
      expect(session.user.isApprovedResident, isTrue);
    });

    test('an administrator is an administrator', () async {
      final session = await auth.signIn(
        email: _adminEmail,
        password: _residentPassword,
      );
      expect(session.role, UserRole.admin);
    });

    test('a removed administrator keeps the role but not the status, which '
        'the router guard needs', () async {
      device.port.accounts[_adminEmail]!.status = 'REMOVED';
      final session = await auth.signIn(
        email: _adminEmail,
        password: _residentPassword,
      );
      expect(session.role, UserRole.admin);
      expect(session.membershipStatus, MembershipStatus.removed);
    });

    test('a wrong password and an unknown email give the same failure '
        '(AC-14.26)', () async {
      final wrong = await _failureOf(
        () => auth.signIn(email: _residentEmail, password: 'wrong-password'),
      );
      final unknown = await _failureOf(
        () => auth.signIn(email: 'nobody@example.com', password: 'whatever-1'),
      );
      expect(wrong, isA<InvalidCredentialsFailure>());
      expect(unknown, isA<InvalidCredentialsFailure>());
      expect(
        (wrong! as InvalidCredentialsFailure).code,
        (unknown! as AuthFailure).code,
      );
      expect(device.storage.values, isEmpty);
    });

    test('the email is trimmed and compared in lower case', () async {
      final session = await auth.signIn(
        email: '  Resident@DEMO.porta.test ',
        password: _residentPassword,
      );
      expect(session.user.email, _residentEmail);
    });

    test('no network: AuthUnavailable and nothing stored (AC-14.31)', () async {
      device.port.offline = true;
      expect(
        await _failureOf(
          () => auth.signIn(email: _residentEmail, password: _residentPassword),
        ),
        isA<AuthUnavailableFailure>(),
      );
      expect(device.storage.values, isEmpty);
      expect(device.port.hasSession, isFalse);
    });

    test('a request that never answers ends as AuthUnavailable', () async {
      device.port.nextSignInError = null;
      final hang = _HangingPort(device.port);
      final repository = SupabaseAuthRepository(
        port: hang,
        clock: device.clock,
        records: SessionRecordStore(device.storage),
        requestTimeout: const Duration(milliseconds: 30),
      );
      addTearDown(repository.dispose);
      expect(
        await _failureOf(
          () => repository.signIn(
            email: _residentEmail,
            password: _residentPassword,
          ),
        ),
        isA<AuthUnavailableFailure>(),
      );
    });

    test('a server error that is not identified is AuthUnavailable', () async {
      device.port.nextSignInError = const AuthApiException(
        'boom',
        statusCode: '500',
      );
      expect(
        await _failureOf(
          () => auth.signIn(email: _residentEmail, password: _residentPassword),
        ),
        isA<AuthUnavailableFailure>(),
      );
    });

    test('zero rows from get_my_session after sign-in: AuthUnavailable and '
        'signed out again', () async {
      device.port.rowsOverride = const [];
      expect(
        await _failureOf(
          () => auth.signIn(email: _residentEmail, password: _residentPassword),
        ),
        isA<AuthUnavailableFailure>(),
      );
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
    });

    test(
      'an unknown role or status value is an error, never a default',
      () async {
        for (final rows in [
          [_row(role: 'OWNER', status: 'APPROVED')],
          [_row(role: 'RESIDENT', status: 'MAYBE')],
          [_row(role: 'resident', status: 'APPROVED')],
          [_row(role: 'RESIDENT', status: null)],
        ]) {
          device.port.rowsOverride = rows;
          expect(
            await _failureOf(
              () => auth.signIn(
                email: _residentEmail,
                password: _residentPassword,
              ),
            ),
            isA<AuthUnavailableFailure>(),
            reason: '${rows.single.role} ${rows.single.membershipStatus}',
          );
          expect(device.port.hasSession, isFalse);
        }
      },
    );

    test('a row for another user is refused', () async {
      device.port.rowsOverride = [
        const MySessionRow(
          userId: 'someone-else',
          fullName: 'Other',
          communityId: null,
          role: null,
          membershipStatus: 'NONE',
        ),
      ];
      expect(
        await _failureOf(
          () => auth.signIn(email: _residentEmail, password: _residentPassword),
        ),
        isA<AuthUnavailableFailure>(),
      );
      expect(device.port.hasSession, isFalse);
    });

    test('a null role means resident and a null community means none '
        '(least privilege)', () async {
      device.port.rowsOverride = [
        MySessionRow(
          userId: device.port.accounts[_residentEmail]!.id,
          fullName: 'Demo Resident',
          communityId: null,
          role: null,
          membershipStatus: 'NONE',
        ),
      ];
      final session = await auth.signIn(
        email: _residentEmail,
        password: _residentPassword,
      );
      expect(session.role, UserRole.resident);
      expect(session.membershipStatus, MembershipStatus.none);
      expect(session.communityId, isNull);
    });

    test('operations run one at a time', () async {
      final first = auth.signIn(
        email: _residentEmail,
        password: _residentPassword,
      );
      final second = auth.signIn(
        email: _adminEmail,
        password: _residentPassword,
      );
      expect((await first).user.email, _residentEmail);
      expect((await second).user.email, _adminEmail);
    });
  });

  group('restore (AC-14.27 to AC-14.29, AC-14.41)', () {
    Future<void> signedInThenRestart() async {
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      device.port.calls.clear();
      await auth.dispose();
      auth = device.repository();
    }

    test('a new app instance over the same storage restores without '
        'signing in and reads role and status again (AC-14.27)', () async {
      await signedInThenRestart();
      device.port.accounts[_residentEmail]!.status = 'REMOVED';
      final session = await auth.currentSession();
      expect(session, isNotNull);
      expect(session!.user.email, _residentEmail);
      // Not the copy that was saved: the server's current answer.
      expect(session.membershipStatus, MembershipStatus.removed);
      expect(
        device.port.calls,
        containsAllInOrder(['verifySession', 'fetchMySession']),
      );
      expect(device.port.calls, isNot(contains('signIn')));
    });

    test('a role written into the saved record grants nothing: the server '
        'answer wins (AC-14.14)', () async {
      await signedInThenRestart();
      final tampered = device.record!..['role'] = 'ADMIN';
      device.storage.values[SessionRecordStore.storageKey] = jsonEncode(
        tampered,
      );
      final session = await auth.currentSession();
      expect(session!.role, UserRole.resident);
    });

    test('a restored session is an authenticated use: the time moves to '
        'now', () async {
      await signedInThenRestart();
      device.clock.advance(const Duration(days: 3));
      final session = await auth.currentSession();
      expect(session!.lastAuthenticatedAt, device.clock.now());
      expect(device.record!['lastAuthenticatedAt'], contains('2026-12-25'));
    });

    test('nothing saved: null and the old record is removed', () async {
      device.storage.values[SessionRecordStore.storageKey] = 'x';
      expect(await auth.currentSession(), isNull);
      expect(device.storage.values, isEmpty);
    });

    test('a session the server revoked fails closed (AC-14.28)', () async {
      await signedInThenRestart();
      device.port.revoked = true;
      expect(await auth.currentSession(), isNull);
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
    });

    test('a deleted user fails closed (AC-14.28)', () async {
      await signedInThenRestart();
      device.port.accounts.remove(_residentEmail);
      expect(await auth.currentSession(), isNull);
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
    });

    test('a profile that no longer exists (zero rows) fails closed', () async {
      await signedInThenRestart();
      device.port.rowsOverride = const [];
      expect(await auth.currentSession(), isNull);
      expect(device.port.hasSession, isFalse);
    });

    test('a server that refuses the token fails closed', () async {
      await signedInThenRestart();
      device.port.nextFetchError = const PostgrestException(
        message: 'JWT expired',
        code: 'PGRST301',
      );
      expect(await auth.currentSession(), isNull);
      expect(device.port.hasSession, isFalse);
    });

    test('a malformed saved record fails closed (AC-14.28)', () async {
      for (final garbage in [
        'not json',
        '[]',
        '{"id": 3}',
        jsonEncode({
          'id': device.port.accounts[_residentEmail]!.id,
          'fullName': 'x',
          'email': 'x',
          'role': 'KING',
          'membershipStatus': 'APPROVED',
          'communityId': null,
          'lastAuthenticatedAt': '2026-12-22T09:00:00Z',
        }),
        jsonEncode({
          'id': device.port.accounts[_residentEmail]!.id,
          'fullName': 'x',
          'email': 'x',
          'role': 'RESIDENT',
          'membershipStatus': 'APPROVED',
          'communityId': null,
          'lastAuthenticatedAt': 'yesterday',
        }),
      ]) {
        device.port.restoreStoredSession(_residentEmail);
        device.storage.values[SessionRecordStore.storageKey] = garbage;
        expect(await auth.currentSession(), isNull, reason: garbage);
        expect(device.port.hasSession, isFalse, reason: garbage);
        expect(device.storage.values, isEmpty, reason: garbage);
      }
    });

    test('a record that belongs to another user fails closed', () async {
      await signedInThenRestart();
      device.port.restoreStoredSession(_adminEmail);
      expect(await auth.currentSession(), isNull);
      expect(device.port.hasSession, isFalse);
    });

    test('a record is not trusted without an SDK session', () async {
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      await device.port.signOut();
      auth = device.repository();
      expect(await auth.currentSession(), isNull);
      expect(device.storage.values, isEmpty);
    });

    test('30 days idle still restores; 30 days and one second does not '
        '(AC-14.29)', () async {
      await signedInThenRestart();
      device.clock.advance(const Duration(days: 30));
      expect(await auth.currentSession(), isNotNull);

      // That restore was an authenticated use, so the 30 days start again.
      device.clock.advance(const Duration(days: 30, seconds: 1));
      expect(await auth.currentSession(), isNull);
      expect(device.port.calls, contains('signOut'));
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
    });

    test('an expired session needs no network to be refused', () async {
      await signedInThenRestart();
      device.clock.advance(const Duration(days: 31));
      device.port.offline = true;
      expect(await auth.currentSession(), isNull);
      expect(device.port.hasSession, isFalse);
    });

    group('no network at start (AC-14.41, NFR-14)', () {
      test('stays signed in with the last display copy, signs nobody out '
          'and does not count as a use', () async {
        await signedInThenRestart();
        final savedAt = device.clock.now();
        device.clock.advance(const Duration(days: 2));
        device.port.offline = true;

        final session = await auth.currentSession();
        expect(session, isNotNull);
        expect(session!.user.fullName, 'Demo Resident');
        expect(session.role, UserRole.resident);
        expect(session.membershipStatus, MembershipStatus.approved);
        expect(session.lastAuthenticatedAt, savedAt);
        expect(device.port.hasSession, isTrue);
        expect(device.port.calls, isNot(contains('signOut')));
        expect(device.record, isNotNull);
      });

      test('any error that is not a definite refusal keeps the user '
          'signed in', () async {
        for (final error in <Object>[
          TimeoutException('slow'),
          const SocketException('unreachable'),
          StateError('anything'),
          const PostgrestException(message: 'bad gateway', code: '502'),
          const AuthApiException('down', statusCode: '503'),
        ]) {
          await signedInThenRestart();
          device.port.nextFetchError = error;
          expect(await auth.currentSession(), isNotNull, reason: '$error');
          expect(device.port.hasSession, isTrue, reason: '$error');
        }
      });

      test('an unknown wire value from the server keeps the copy', () async {
        await signedInThenRestart();
        device.port.rowsOverride = [_row(role: 'RESIDENT', status: 'MAYBE')];
        final session = await auth.currentSession();
        expect(session!.membershipStatus, MembershipStatus.approved);
        expect(device.port.hasSession, isTrue);
      });

      test('a server that answers too slowly counts as no network', () async {
        await signedInThenRestart();
        final slow = _HangingPort(device.port, hangFetch: true);
        final repository = SupabaseAuthRepository(
          port: slow,
          clock: device.clock,
          records: SessionRecordStore(device.storage),
          restoreTimeout: const Duration(milliseconds: 30),
        );
        addTearDown(repository.dispose);
        expect(await repository.currentSession(), isNotNull);
        expect(device.port.hasSession, isTrue);
      });

      test('after 30 days without a server-confirmed use the copy still '
          'expires', () async {
        await signedInThenRestart();
        device.clock.advance(const Duration(days: 30, seconds: 1));
        device.port.offline = true;
        expect(await auth.currentSession(), isNull);
      });

      test('once the SDK refreshes its token, role and status are read '
          'again and the change is published', () async {
        await signedInThenRestart();
        device.port.offline = true;
        final changes = <AuthSession?>[];
        final subscription = auth.sessionChanges().listen(changes.add);
        addTearDown(subscription.cancel);
        await auth.currentSession();

        device.port.offline = false;
        device.port.accounts[_residentEmail]!.status = 'REMOVED';
        device.port.emit(
          AuthPortEvent(
            AuthPortEventKind.tokenRefreshed,
            user: device.port.currentUser,
          ),
        );
        await pumpEventQueue();

        expect(changes.last?.membershipStatus, MembershipStatus.removed);
        expect(device.record!['membershipStatus'], 'REMOVED');
      });

      test(
        'a refresh after which the server rejects the user signs out',
        () async {
          await signedInThenRestart();
          device.port.offline = true;
          final changes = <AuthSession?>[];
          final subscription = auth.sessionChanges().listen(changes.add);
          addTearDown(subscription.cancel);
          await auth.currentSession();

          device.port.offline = false;
          device.port.revoked = true;
          device.port.emit(
            AuthPortEvent(
              AuthPortEventKind.tokenRefreshed,
              user: device.port.currentUser,
            ),
          );
          await pumpEventQueue();

          expect(changes.last, isNull);
          expect(device.port.hasSession, isFalse);
          expect(device.storage.values, isEmpty);
        },
      );
    });

    test('when the SDK drops the session (the server ended it) the user is '
        'signed out and the copy removed', () async {
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      final changes = <AuthSession?>[];
      final subscription = auth.sessionChanges().listen(changes.add);
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      device.port.emit(const AuthPortEvent(AuthPortEventKind.signedOut));
      await pumpEventQueue();

      expect(changes.last, isNull);
      expect(device.storage.values, isEmpty);
    });
  });

  group('sessionChanges', () {
    test(
      'a new listener gets the current value first, then each change',
      () async {
        final values = <String?>[];
        final subscription = auth.sessionChanges().listen(
          (s) => values.add(s?.user.email),
        );
        addTearDown(subscription.cancel);
        await pumpEventQueue();
        await auth.signIn(email: _residentEmail, password: _residentPassword);
        await auth.signOut();
        await pumpEventQueue();
        expect(values, [null, _residentEmail, null]);
      },
    );
  });

  group('sign-out (AC-14.30, AC-14.42)', () {
    test('removes the Supabase session and the local record', () async {
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      await auth.signOut();
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
      expect(await auth.currentSession(), isNull);
    });

    test('completes with no network', () async {
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      device.port.offline = true;
      await auth.signOut();
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
    });

    test('completes when the revocation request hangs', () async {
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      device.port.signOutGate = Completer<void>();
      await auth.signOut();
      expect(device.storage.values, isEmpty);
    });

    test('signing out while signed out is harmless', () async {
      await auth.signOut();
      await auth.signOut();
      expect(device.storage.values, isEmpty);
    });

    test('the hook runs before the session is revoked (AC-14.42)', () async {
      final hooks = PreSignOutHooks()
        ..register(() async {
          device.port.calls.add('hook(session=${device.port.hasSession})');
        });
      await auth.dispose();
      auth = device.repository(hooks: hooks);
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      device.port.calls.clear();
      await auth.signOut();
      expect(device.port.calls, ['hook(session=true)', 'signOut']);
    });

    test('a hook that throws does not stop sign-out (AC-14.42)', () async {
      final hooks = PreSignOutHooks()
        ..register(() async => throw StateError('push service down'));
      await auth.dispose();
      auth = device.repository(hooks: hooks);
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      await auth.signOut();
      expect(device.port.hasSession, isFalse);
      expect(device.storage.values, isEmpty);
    });

    test(
      'a hook that never finishes does not stop sign-out (AC-14.42)',
      () async {
        final hooks = PreSignOutHooks()
          ..register(() => Completer<void>().future);
        await auth.dispose();
        auth = device.repository(hooks: hooks);
        await auth.signIn(email: _residentEmail, password: _residentPassword);
        await auth.signOut();
        expect(device.port.hasSession, isFalse);
      },
    );

    test('the hook also runs when the 30-day rule ends the session', () async {
      var ran = 0;
      final hooks = PreSignOutHooks()..register(() async => ran++);
      await auth.dispose();
      auth = device.repository(hooks: hooks);
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      device.clock.advance(const Duration(days: 31));
      await auth.currentSession();
      expect(ran, 1);
    });

    test('the hook does not run when the server already rejected the '
        'session', () async {
      var ran = 0;
      final hooks = PreSignOutHooks()..register(() async => ran++);
      await auth.dispose();
      auth = device.repository(hooks: hooks);
      await auth.signIn(email: _residentEmail, password: _residentPassword);
      device.port.revoked = true;
      await auth.currentSession();
      expect(ran, 0);
    });
  });
}

MySessionRow _row({required String? role, required String? status}) =>
    MySessionRow(
      userId: '00000000-0000-4000-8000-000000000001',
      fullName: 'Demo Resident',
      communityId: _communityId,
      role: role,
      membershipStatus: status,
    );

/// Wraps a [FakeAuthPort] and makes chosen calls never answer.
class _HangingPort implements AuthPort {
  _HangingPort(this._inner, {this.hangFetch = false});

  final FakeAuthPort _inner;
  final bool hangFetch;

  @override
  AuthPortUser? get currentUser => _inner.currentUser;

  @override
  Stream<AuthPortEvent> get events => _inner.events;

  @override
  Future<AuthPortSignUp> signUp({
    required String email,
    required String password,
    required String fullName,
  }) => _inner.signUp(email: email, password: password, fullName: fullName);

  @override
  Future<AuthPortUser> signIn({
    required String email,
    required String password,
  }) => hangFetch
      ? _inner.signIn(email: email, password: password)
      : Completer<AuthPortUser>().future;

  @override
  Future<void> verifySession() => _inner.verifySession();

  @override
  Future<List<MySessionRow>> fetchMySession() => hangFetch
      ? Completer<List<MySessionRow>>().future
      : _inner.fetchMySession();

  @override
  Future<void> requestPasswordReset({required String email}) =>
      _inner.requestPasswordReset(email: email);

  @override
  Future<void> exchangeRecoveryLink(Uri link) =>
      _inner.exchangeRecoveryLink(link);

  @override
  Future<void> updatePassword(String newPassword) =>
      _inner.updatePassword(newPassword);

  @override
  Future<void> signOut() => _inner.signOut();
}
