import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/local_seed/local_seed.dart';
import 'package:porta/features/auth/data/local/local_auth_repository.dart';
import 'package:porta/features/auth/data/local/local_session_store.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/local/local_user_store.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';

import '../../../helpers/fake_clock.dart';

/// A "device": the two storages survive while repository objects are
/// re-created, which models closing and reopening the app (AC-14.6).
class Device {
  final InMemoryStringStorage userStorage = InMemoryStringStorage();
  final InMemoryStringStorage sessionStorage = InMemoryStringStorage();
  final FakeClock clock = FakeClock();

  LocalAuthRepository openApp() => LocalAuthRepository(
    seed: LocalSeed.demo,
    clock: clock,
    users: LocalUserStore(userStorage),
    session: LocalSessionStore(sessionStorage),
  );
}

const _password = 'a-good-password';

void main() {
  late Device device;
  late LocalAuthRepository repo;

  setUp(() {
    device = Device();
    repo = device.openApp();
  });

  tearDown(() => repo.dispose());

  group('sign-in (AC-14.5, AC-14.2)', () {
    test('a seeded resident signs in with the demo password', () async {
      final session = await repo.signIn(
        email: 'resident@porta.local',
        password: LocalSeed.demoPassword,
      );
      expect(session.userId, 'user-resident');
      expect(session.role, UserRole.resident);
      expect(session.membershipStatus, MembershipStatus.approved);
      expect(session.communityId, 'community-demo');
      expect(session.lastAuthenticatedAt, device.clock.now());
    });

    test('a seeded administrator exists and is an admin', () async {
      final session = await repo.signIn(
        email: 'admin@porta.local',
        password: LocalSeed.demoPassword,
      );
      expect(session.role, UserRole.admin);
    });

    test('the email is trimmed and compared in lower case', () async {
      final session = await repo.signIn(
        email: '  Resident@PORTA.local ',
        password: LocalSeed.demoPassword,
      );
      expect(session.userId, 'user-resident');
    });

    test('a wrong password gives the generic failure', () async {
      await expectLater(
        repo.signIn(email: 'resident@porta.local', password: 'nope-nope'),
        throwsA(isA<InvalidCredentialsFailure>()),
      );
      expect(await repo.currentSession(), isNull);
    });

    test(
      'an unknown email gives the same failure as a wrong password',
      () async {
        Object? unknown;
        Object? wrong;
        try {
          await repo.signIn(email: 'nobody@example.com', password: _password);
        } on Object catch (e) {
          unknown = e;
        }
        try {
          await repo.signIn(email: 'resident@porta.local', password: _password);
        } on Object catch (e) {
          wrong = e;
        }
        expect(unknown, isA<InvalidCredentialsFailure>());
        expect(wrong, isA<InvalidCredentialsFailure>());
        expect(
          (unknown! as InvalidCredentialsFailure).code,
          'auth-invalid-credentials',
        );
      },
    );

    test(
      'empty email and password are rejected as invalid credentials',
      () async {
        await expectLater(
          repo.signIn(email: '', password: ''),
          throwsA(isA<InvalidCredentialsFailure>()),
        );
      },
    );

    test('the password is case sensitive and not trimmed', () async {
      for (final password in ['PORTA-DEMO', ' porta-demo', 'porta-demo ']) {
        await expectLater(
          repo.signIn(email: 'resident@porta.local', password: password),
          throwsA(isA<InvalidCredentialsFailure>()),
          reason: password,
        );
      }
    });
  });

  group('sign-up (AC-14.1, 14.3, 14.4, 14.13, 14.19)', () {
    test(
      'creates an approved resident in the demo community and signs in',
      () async {
        final session = await repo.signUp(
          fullName: '  Noa Levi ',
          email: 'Noa@Example.com ',
          password: _password,
        );
        expect(session.user.fullName, 'Noa Levi');
        expect(session.user.email, 'noa@example.com');
        expect(session.role, UserRole.resident);
        expect(session.membershipStatus, MembershipStatus.approved);
        expect(session.communityId, 'community-demo');
        expect(session.userId, isNotEmpty);
        expect(await repo.currentSession(), isNotNull);
      },
    );

    test('the new account can sign in again after sign-out', () async {
      final created = await repo.signUp(
        fullName: 'Noa Levi',
        email: 'noa@example.com',
        password: _password,
      );
      await repo.signOut();
      final again = await repo.signIn(
        email: 'NOA@example.com',
        password: _password,
      );
      expect(again.userId, created.userId);
    });

    test('a duplicate email (any case, any spacing) is refused', () async {
      await repo.signUp(
        fullName: 'Noa Levi',
        email: 'noa@example.com',
        password: _password,
      );
      for (final email in [
        'noa@example.com',
        ' NOA@Example.COM ',
        'resident@porta.local',
      ]) {
        await expectLater(
          repo.signUp(fullName: 'Other', email: email, password: _password),
          throwsA(isA<EmailAlreadyUsedFailure>()),
          reason: email,
        );
      }
    });

    test(
      'two simultaneous sign-ups with one email create one account',
      () async {
        final results = await Future.wait([
          repo
              .signUp(
                fullName: 'A',
                email: 'same@example.com',
                password: _password,
              )
              .then<Object>((s) => s, onError: (Object e) => e),
          repo
              .signUp(
                fullName: 'B',
                email: 'same@example.com',
                password: _password,
              )
              .then<Object>((s) => s, onError: (Object e) => e),
        ]);
        expect(results.whereType<EmailAlreadyUsedFailure>(), hasLength(1));
        final users = await LocalUserStore(device.userStorage).readAll();
        expect(
          users.where((u) => u.user.email == 'same@example.com'),
          hasLength(1),
        );
      },
    );

    test('invalid input reports every bad field and creates nothing', () async {
      Future<Set<AuthInputField>> fieldsOf({
        required String name,
        required String email,
        required String password,
      }) async {
        try {
          await repo.signUp(fullName: name, email: email, password: password);
        } on InvalidInputFailure catch (e) {
          return e.fields;
        }
        fail('expected InvalidInputFailure');
      }

      expect(await fieldsOf(name: '', email: 'a@b.co', password: _password), {
        AuthInputField.fullName,
      });
      expect(
        await fieldsOf(name: '   ', email: 'a@b.co', password: _password),
        {AuthInputField.fullName},
      );
      expect(
        await fieldsOf(name: 'x' * 81, email: 'a@b.co', password: _password),
        {AuthInputField.fullName},
      );
      expect(
        await fieldsOf(name: 'Noa', email: 'not-an-email', password: _password),
        {AuthInputField.email},
      );
      expect(
        await fieldsOf(name: 'Noa', email: 'a@b.co', password: '1234567'),
        {AuthInputField.password},
      );
      expect(await fieldsOf(name: '', email: '', password: ''), {
        AuthInputField.fullName,
        AuthInputField.email,
        AuthInputField.password,
      });
      expect(await repo.currentSession(), isNull);
      final users = await LocalUserStore(device.userStorage).readAll();
      expect(users.where((u) => u.user.email == 'a@b.co'), isEmpty);
    });

    test('a password of exactly 8 characters is accepted', () async {
      final session = await repo.signUp(
        fullName: 'Noa',
        email: 'noa@example.com',
        password: '12345678',
      );
      expect(session.role, UserRole.resident);
    });

    test(
      'nobody can sign up as an administrator or in another community',
      () async {
        // The contract has no role or community parameter, so a crafted email
        // or name cannot select one either (AC-14.13, AC-14.19).
        final session = await repo.signUp(
          fullName: 'role: admin, community: other',
          email: 'admin+community-other@example.com',
          password: _password,
        );
        expect(session.role, UserRole.resident);
        expect(session.communityId, 'community-demo');
        expect(session.membershipStatus, MembershipStatus.approved);
        final restored = await device.openApp().currentSession();
        expect(restored!.role, UserRole.resident);
      },
    );
  });

  group('sign-out and session restore (AC-14.6, 14.7, 14.12)', () {
    test(
      'a new app instance over the same storage restores the session',
      () async {
        final signedIn = await repo.signIn(
          email: 'resident@porta.local',
          password: LocalSeed.demoPassword,
        );
        final reopened = device.openApp();
        addTearDown(reopened.dispose);
        final restored = await reopened.currentSession();
        expect(restored!.userId, signedIn.userId);
        expect(restored.user, signedIn.user);
      },
    );

    test('a signed-up user is restored after a restart', () async {
      final created = await repo.signUp(
        fullName: 'Noa',
        email: 'noa@example.com',
        password: _password,
      );
      final reopened = device.openApp();
      addTearDown(reopened.dispose);
      expect((await reopened.currentSession())!.userId, created.userId);
    });

    test('there is no session before anyone signs in', () async {
      expect(await repo.currentSession(), isNull);
    });

    test('sign-out removes the saved session', () async {
      await repo.signIn(
        email: 'resident@porta.local',
        password: LocalSeed.demoPassword,
      );
      await repo.signOut();
      expect(device.sessionStorage.values, isEmpty);
      expect(await repo.currentSession(), isNull);
      final reopened = device.openApp();
      addTearDown(reopened.dispose);
      expect(await reopened.currentSession(), isNull);
    });

    test('sign-out without a session does not throw', () async {
      await repo.signOut();
      await repo.signOut();
    });

    test('unreadable session data fails closed to null', () async {
      for (final junk in [
        '',
        'not json',
        '[]',
        '{}',
        '{"userId":5}',
        '{"userId":"user-resident"}',
        '{"userId":"user-resident","lastAuthenticatedAt":"yesterday-ish"}',
      ]) {
        device.sessionStorage.values[LocalSessionStore.storageKey] = junk;
        final app = device.openApp();
        expect(await app.currentSession(), isNull, reason: junk);
        expect(device.sessionStorage.values, isEmpty, reason: junk);
        await app.dispose();
      }
    });

    test('a session of a user that no longer exists is not restored', () async {
      device.sessionStorage.values[LocalSessionStore.storageKey] = jsonEncode({
        'userId': 'deleted-user',
        'lastAuthenticatedAt': device.clock.now().toIso8601String(),
      });
      expect(await repo.currentSession(), isNull);
      expect(device.sessionStorage.values, isEmpty);
    });

    test('corrupt user data fails closed and sign-in is unavailable', () async {
      device.userStorage.values[LocalUserStore.storageKey] = '{broken';
      await expectLater(
        repo.signIn(
          email: 'resident@porta.local',
          password: LocalSeed.demoPassword,
        ),
        throwsA(isA<AuthUnavailableFailure>()),
      );
      expect(await repo.currentSession(), isNull);
    });

    test(
      'a failing session storage makes sign-in unavailable, not a crash',
      () async {
        final broken = LocalAuthRepository(
          seed: LocalSeed.demo,
          clock: device.clock,
          users: LocalUserStore(device.userStorage),
          session: LocalSessionStore(_FailingStorage()),
        );
        addTearDown(broken.dispose);
        await expectLater(
          broken.signIn(
            email: 'resident@porta.local',
            password: LocalSeed.demoPassword,
          ),
          throwsA(isA<AuthUnavailableFailure>()),
        );
        expect(await broken.currentSession(), isNull);
        await broken.signOut();
      },
    );
  });

  group('tampered session data (AC-14.14, AC-14.15)', () {
    test(
      'role and status are re-read from the user store, not the session',
      () async {
        await repo.signIn(
          email: 'resident@porta.local',
          password: LocalSeed.demoPassword,
        );
        // An attacker edits the saved session to claim ADMIN.
        device.sessionStorage.values[LocalSessionStore.storageKey] = jsonEncode(
          {
            'userId': 'user-resident',
            'lastAuthenticatedAt': device.clock.now().toIso8601String(),
            'role': 'admin',
            'membershipStatus': 'approved',
          },
        );
        final reopened = device.openApp();
        addTearDown(reopened.dispose);
        final restored = await reopened.currentSession();
        expect(restored!.role, UserRole.resident);
      },
    );

    test(
      'editing the user id in the session gives that user\'s own role',
      () async {
        await repo.signIn(
          email: 'resident@porta.local',
          password: LocalSeed.demoPassword,
        );
        device.sessionStorage.values[LocalSessionStore.storageKey] = jsonEncode(
          {
            'userId': 'user-admin',
            'lastAuthenticatedAt': device.clock.now().toIso8601String(),
          },
        );
        // The demo store is not security (see the DartDoc): a stolen id is the
        // same as being that user. The point is that role comes from the store.
        final restored = await device.openApp().currentSession();
        expect(restored!.user.email, 'admin@porta.local');
      },
    );

    test(
      'no password is stored in plain text; the session has two fields',
      () async {
        await repo.signUp(
          fullName: 'Noa',
          email: 'noa@example.com',
          password: 'my-secret-pass',
        );
        final users = device.userStorage.values[LocalUserStore.storageKey]!;
        expect(users, isNot(contains('my-secret-pass')));
        expect(users, isNot(contains(LocalSeed.demoPassword)));
        expect(users, contains('passwordHash'));
        expect(users, contains('passwordSalt'));
        final session = jsonDecode(
          device.sessionStorage.values[LocalSessionStore.storageKey]!,
        ) as Map<String, dynamic>;
        expect(session.keys.toSet(), {'userId', 'lastAuthenticatedAt'});
      },
    );

    test(
      'users with the same password get different salts and hashes',
      () async {
        final all = await () async {
          await repo.signIn(
            email: 'resident@porta.local',
            password: LocalSeed.demoPassword,
          );
          return LocalUserStore(device.userStorage).readAll();
        }();
        final resident = all.firstWhere((u) => u.user.id == 'user-resident');
        final admin = all.firstWhere((u) => u.user.id == 'user-admin');
        expect(resident.password.salt, isNot(admin.password.salt));
        expect(resident.password.hash, isNot(admin.password.hash));
      },
    );
  });

  group('30-day expiry with an injected clock (AC-14.16)', () {
    Future<LocalAuthRepository> afterIdle(Duration idle) async {
      await repo.signIn(
        email: 'resident@porta.local',
        password: LocalSeed.demoPassword,
      );
      device.clock.advance(idle);
      final app = device.openApp();
      addTearDown(app.dispose);
      return app;
    }

    test('29 days later the session is restored', () async {
      final app = await afterIdle(const Duration(days: 29));
      expect(await app.currentSession(), isNotNull);
    });

    test('exactly 30 days later the session is still restored', () async {
      final app = await afterIdle(const Duration(days: 30));
      expect(await app.currentSession(), isNotNull);
    });

    test('30 days and one second later there is no session', () async {
      final app = await afterIdle(const Duration(days: 30, seconds: 1));
      expect(await app.currentSession(), isNull);
      expect(device.sessionStorage.values, isEmpty);
    });

    test('a restore counts as use: the 30 days start again', () async {
      final first = await afterIdle(const Duration(days: 20));
      expect(await first.currentSession(), isNotNull);
      device.clock.advance(const Duration(days: 20));
      final second = device.openApp();
      addTearDown(second.dispose);
      expect(await second.currentSession(), isNotNull);
    });
  });

  group('sessionChanges', () {
    test(
      'a new listener first gets the current value, then each change',
      () async {
        final events = <String?>[];
        final sub = repo.sessionChanges().listen((s) => events.add(s?.userId));
        await Future<void>.delayed(Duration.zero);
        await repo.signIn(
          email: 'resident@porta.local',
          password: LocalSeed.demoPassword,
        );
        await repo.signOut();
        await Future<void>.delayed(Duration.zero);
        await sub.cancel();
        expect(events, [null, 'user-resident', null]);
      },
    );

    test('a late listener gets the signed-in session first', () async {
      await repo.signIn(
        email: 'resident@porta.local',
        password: LocalSeed.demoPassword,
      );
      final first = await repo.sessionChanges().first;
      expect(first!.userId, 'user-resident');
    });

    test('a restore is emitted to listeners', () async {
      await repo.signIn(
        email: 'resident@porta.local',
        password: LocalSeed.demoPassword,
      );
      final reopened = device.openApp();
      addTearDown(reopened.dispose);
      final events = <String?>[];
      final sub = reopened.sessionChanges().listen(
        (s) => events.add(s?.userId),
      );
      await reopened.currentSession();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(events, [null, 'user-resident']);
    });
  });
}

class _FailingStorage implements LocalStringStorage {
  @override
  Future<String?> read(String key) => throw StateError('disk read failed');

  @override
  Future<void> write(String key, String value) =>
      throw StateError('disk write failed');

  @override
  Future<void> remove(String key) => throw StateError('disk remove failed');
}
