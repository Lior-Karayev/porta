import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/config/build_flavor.dart';
import 'package:porta/features/ai_draft/domain/draft_context.dart';
import 'package:porta/features/auth/data/local/local_auth_repository.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_clock.dart';
import '../helpers/pump_app.dart';

Future<AppDependencies> _create(
  BuildFlavor flavor, {
  AppConfig? config,
  InMemoryStringStorage? users,
  InMemoryStringStorage? session,
}) => AppDependencies.create(
  flavor: flavor,
  config: config,
  userStorage: users ?? InMemoryStringStorage(),
  sessionStorage: session ?? InMemoryStringStorage(),
  clock: FakeClock(),
);

/// Matches the [UnsupportedError] thrown by the AC-14.17 production guard (the
/// local backend asked for in a production build), not any other refusal.
final _acGuard = isA<UnsupportedError>().having(
  (e) => e.message,
  'message',
  contains('AC-14.17'),
);

/// A config that asks for the local backend, so the guard (not the Supabase
/// refusal) is what stops a production build.
const _localConfig = AppConfig(backendKind: BackendKind.local);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Drafts are saved in shared_preferences; use the test double, not a phone.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('demo-only guard (AC-14.17)', () {
    test('a production build refuses to start: no local backend', () async {
      await expectLater(
        _create(BuildFlavor.production, config: _localConfig),
        throwsA(_acGuard),
      );
    });

    test('it refuses before touching any storage', () async {
      final users = InMemoryStringStorage();
      final session = InMemoryStringStorage();
      await expectLater(
        _create(
          BuildFlavor.production,
          config: _localConfig,
          users: users,
          session: session,
        ),
        throwsA(_acGuard),
      );
      expect(users.values, isEmpty);
      expect(session.values, isEmpty);
    });

    test('it also refuses when a config asks for the debug sign-in', () async {
      await expectLater(
        _create(
          BuildFlavor.production,
          config: const AppConfig(
            debugStartSignedIn: true,
            debugShortcutsEnabled: true,
          ),
        ),
        throwsA(_acGuard),
      );
    });

    for (final flavor in [BuildFlavor.development, BuildFlavor.demo]) {
      test(
        '${flavor.name} starts with the local backend in Demo Mode',
        () async {
          final deps = await _create(flavor);
          addTearDown(deps.dispose);
          expect(deps.isDemoMode, isTrue);
          expect(deps.authRepository, isA<LocalAuthRepository>());
          expect(deps.session.isSignedIn, isFalse);
        },
      );
    }
  });

  group('backend selection at start-up (no silent fallback)', () {
    const supabase = AppConfig(backendKind: BackendKind.supabase);

    for (final flavor in BuildFlavor.values) {
      test('supabase in ${flavor.name} fails fast, before any storage, '
          'and never falls back to local', () async {
        final users = InMemoryStringStorage();
        final session = InMemoryStringStorage();
        await expectLater(
          _create(flavor, config: supabase, users: users, session: session),
          throwsA(
            isA<UnsupportedError>().having(
              (e) => e.message,
              'message',
              contains('Supabase backend not available in this build yet'),
            ),
          ),
        );
        expect(users.values, isEmpty);
        expect(session.values, isEmpty);
      });
    }

    test('production with the default config (supabase) refuses to start', () {
      // No `config`: create() reads it for the flavor, which is supabase.
      expect(
        _create(BuildFlavor.production),
        throwsA(
          isA<UnsupportedError>().having(
            (e) => e.message,
            'message',
            contains('Supabase backend not available in this build yet'),
          ),
        ),
      );
    });

    test('production with the local backend is still refused (guard)', () {
      expect(
        _create(BuildFlavor.production, config: _localConfig),
        throwsA(_acGuard),
      );
    });

    test('the error message carries no URL or key', () async {
      try {
        await _create(BuildFlavor.development, config: supabase);
        fail('expected UnsupportedError');
      } on UnsupportedError catch (e) {
        expect(
          e.message,
          isNot(matches(RegExp('https?://|eyJ|key', caseSensitive: false))),
        );
      }
    });

    test('two compositions share no state (fresh stores per test)', () async {
      final a = await _create(BuildFlavor.demo);
      final b = await _create(BuildFlavor.demo);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await a.authRepository.signIn(
        email: residentEmail,
        password: demoPassword,
      );
      await b.session.restore();
      expect(b.session.isSignedIn, isFalse);
    });
  });

  group('debug sign-in bypass', () {
    const asksForBypass = AppConfig(
      debugStartSignedIn: true,
      debugShortcutsEnabled: true,
    );

    test('is honoured in a development build, with a real session', () async {
      final session = InMemoryStringStorage();
      final deps = await _create(
        BuildFlavor.development,
        config: asksForBypass,
        session: session,
      );
      addTearDown(deps.dispose);
      await deps.session.restore();
      expect(deps.session.session!.userId, 'user-resident');
      expect(deps.session.role, UserRole.resident);
      expect(session.values, isNotEmpty);
      expect(deps.debugCredentials, isNotNull);
    });

    test('is ignored in a demo release build', () async {
      final session = InMemoryStringStorage();
      final deps = await _create(
        BuildFlavor.demo,
        config: asksForBypass,
        session: session,
      );
      addTearDown(deps.dispose);
      await deps.session.restore();
      expect(deps.session.isSignedIn, isFalse);
      expect(session.values, isEmpty);
      expect(deps.debugCredentials, isNull);
    });
  });

  test('a saved session is restored by a new composition (restart)', () async {
    final users = InMemoryStringStorage();
    final session = InMemoryStringStorage();
    final first = await _create(
      BuildFlavor.demo,
      users: users,
      session: session,
    );
    await first.authRepository.signIn(
      email: residentEmail,
      password: demoPassword,
    );
    first.dispose();

    final second = await _create(
      BuildFlavor.demo,
      users: users,
      session: session,
    );
    addTearDown(second.dispose);
    expect(second.session.isSignedIn, isFalse);
    await second.session.restore(); // what main() does before runApp
    expect(second.session.session!.userId, 'user-resident');
  });

  test('the gate repository is wired to the demo seed', () async {
    final deps = await _create(BuildFlavor.demo);
    addTearDown(deps.dispose);
    final gates = await deps.gateRepository.listActiveGates(
      communityId: 'community-demo',
    );
    expect(gates, hasLength(1));
  });

  test('the draft context follows the signed-in user, never a placeholder '
      '(AC-13.21)', () async {
    final deps = await _create(BuildFlavor.demo);
    addTearDown(deps.dispose);
    await deps.session.restore();
    // Signed out: there is no owner, so asking for one fails.
    expect(deps.draftContext, throwsA(isA<NoSignedInUser>()));

    await deps.session.signIn(email: residentEmail, password: demoPassword);
    final resident = deps.draftContext();
    expect(resident.ownerUserId, 'user-resident');
    expect(resident.timeZone, 'Asia/Jerusalem');
    expect(resident.activeGateNames, ['Main gate']);

    await deps.session.signOut();
    await deps.session.signUp(
      fullName: 'Bea Newcomer',
      email: 'bea@example.com',
      password: 'a-long-password-1',
    );
    final bea = deps.draftContext();
    expect(bea.ownerUserId, deps.session.session!.userId);
    expect(bea.ownerUserId, isNot(resident.ownerUserId));
  });

  test('stored users contain no plain-text password', () async {
    final users = InMemoryStringStorage();
    final deps = await _create(BuildFlavor.demo, users: users);
    addTearDown(deps.dispose);
    await deps.authRepository.signIn(
      email: residentEmail,
      password: demoPassword,
    );
    final saved = users.values.values.single;
    expect(saved, isNot(contains(demoPassword)));
    expect(jsonDecode(saved), isA<List<dynamic>>());
  });
}
