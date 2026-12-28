import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/core/backend/supabase_client_factory.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/config/build_flavor.dart';
import 'package:porta/features/activity/data/local/local_notification_settings.dart';
import 'package:porta/features/activity/data/supabase/supabase_notification_settings.dart';
import 'package:porta/features/ai_draft/domain/draft_context.dart';
import 'package:porta/features/auth/data/local/local_auth_repository.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/community/data/supabase/supabase_community_context.dart';
import 'package:porta/features/community/data/supabase/supabase_gate_repository.dart';
import 'package:porta/features/invitations/data/platform_share_service.dart';
import 'package:porta/features/invitations/data/supabase/supabase_invitation_repository.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';
import 'package:porta/features/permissions/data/local/permission_cache.dart';
import 'package:porta/features/permissions/data/supabase/supabase_permission_repository.dart';
import 'package:porta/features/permissions/domain/permission_feature_set.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/fake_clock.dart';
import '../helpers/pump_app.dart';

Future<AppDependencies> _create(
  BuildFlavor flavor, {
  AppConfig? config,
  InMemoryStringStorage? users,
  InMemoryStringStorage? session,
  SupabaseClientFactory? factory,
}) => AppDependencies.create(
  flavor: flavor,
  config: config,
  userStorage: users ?? InMemoryStringStorage(),
  sessionStorage: session ?? InMemoryStringStorage(),
  clock: FakeClock(),
  supabaseClientFactory: factory ?? _CountingFactory().call,
);

// Assembled at run time so no key-shaped literal is committed (D-69).
final _publishableKey =
    'sb_'
    'publishable_'
    'testtesttesttest';

/// A valid Supabase configuration for [flavor]: the loopback `http` URL for
/// development, an `https` URL for production.
AppConfig _supabaseConfig(BuildFlavor flavor) => AppConfig.resolve(
  flavor: flavor,
  backendDefine: 'supabase',
  supabaseUrlDefine: flavor == BuildFlavor.development
      ? 'http://127.0.0.1:54321'
      : 'https://example.supabase.test',
  supabasePublishableKeyDefine: _publishableKey,
);

/// A client factory that counts calls and builds a real [SupabaseClient]
/// without any plugin or network: the constructor opens no connection.
class _CountingFactory {
  int calls = 0;
  String? lastKey;

  Future<SupabaseClient> call({
    required String url,
    required String publishableKey,
  }) async {
    calls++;
    lastKey = publishableKey;
    return SupabaseClient(url, publishableKey);
  }
}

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
    for (final flavor in [BuildFlavor.development, BuildFlavor.production]) {
      test('supabase in ${flavor.name} creates one client and no local '
          'repository (AC-INF1.1)', () async {
        final users = InMemoryStringStorage();
        final session = InMemoryStringStorage();
        final factory = _CountingFactory();
        final deps = await _create(
          flavor,
          config: _supabaseConfig(flavor),
          users: users,
          session: session,
          factory: factory.call,
        );
        addTearDown(deps.dispose);
        expect(factory.calls, 1);
        expect(factory.lastKey, _publishableKey);
        expect(deps.serverStatus, isNotNull);
        expect(deps.isDemoMode, isFalse);
        expect(deps.debugCredentials, isNull);
        expect(deps.authRepository, isNot(isA<LocalAuthRepository>()));
        expect(deps.gateRepository, isNot(isA<LocalGateRepository>()));
        expect(deps.authRepository, isA<SupabaseAuthRepository>());
        expect(deps.session.isSignedIn, isFalse);
        // Nothing of the local backend touched its storage.
        expect(users.values, isEmpty);
        expect(session.values, isEmpty);
      });
    }

    test('the Supabase build reads the gates and the permissions from the '
        'server, and offers only what it supports (AC-01.37)', () async {
      final deps = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
      );
      addTearDown(deps.dispose);
      expect(deps.gateRepository, isA<SupabaseGateRepository>());
      expect(deps.permissionRepository, isA<SupabasePermissionRepository>());
      expect(deps.permissionFeatures, same(PermissionFeatureSet.oneTimeOnly));
      expect(deps.communityContext, isA<SupabaseCommunityContext>());
      expect(deps.draftConversionLauncher, isNotNull);
      expect(deps.savedPermissions, isA<PermissionCache>());
      expect(deps.accessEventRepository, isNull);
      expect(deps.notificationSettings, isNull);
    });

    test('saved permissions are deleted at app start when nobody is signed in, '
        'and at sign-out (AC-01.36)', () async {
      const own = 'porta.permissionCache.user-1';
      late SupabaseClient client;
      final deps = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
        factory: ({required url, required publishableKey}) async =>
            client = SupabaseClient(url, publishableKey),
      );
      addTearDown(deps.dispose);
      final storage = await SharedPreferences.getInstance();
      await storage.setString(own, '{}');
      await deps.session.restore();
      expect(storage.containsKey(own), isTrue);
      await deps.onSessionRestored!();
      expect(storage.containsKey(own), isFalse);

      await storage.setString(own, '{}');
      await client.auth.recoverSession(_sessionJson('user-1'));
      await deps.preSignOutHooks.runAll(timeout: const Duration(seconds: 5));
      expect(storage.containsKey(own), isFalse);
    });

    test('the Supabase build reads the invitation link from the server and '
        'wires the share sheet with it (AC-05.23)', () async {
      final deps = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
      );
      addTearDown(deps.dispose);
      expect(deps.invitationRepository, isA<SupabaseInvitationRepository>());
      expect(deps.shareService, isA<PlatformShareService>());
      // This build has no PORTA_INVITE_BASE_URL: an error, never a made-up
      // link, and no request (AC-05.21).
      await expectLater(
        deps.invitationRepository!.linkFor('p1'),
        throwsA(isA<InvitationUnavailableFailure>()),
      );
    });

    test('the link is asked from link_for() with the permission only, and '
        'starts with the configured address (AC-05.20)', () async {
      const token = 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8';
      // A small server on this machine stands in for Supabase, so the real
      // client and the real wiring are used. The test binding blocks HTTP by
      // default; the override is put back afterwards.
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = overrides);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final asked = <String>[];
      server.listen((request) async {
        final body = await utf8.decodeStream(request);
        asked.add('${request.method} ${request.uri} $body');
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(token));
        await request.response.close();
      });

      final deps = await _create(
        BuildFlavor.development,
        config: AppConfig(
          backendKind: BackendKind.supabase,
          supabaseUrl: 'http://127.0.0.1:${server.port}',
          supabasePublishableKey: _publishableKey,
          inviteBaseUrl: 'https://guest.example/i/',
        ),
      );
      addTearDown(deps.dispose);

      expect(
        await deps.invitationRepository!.linkFor('p1'),
        'https://guest.example/i/#$token',
      );
      expect(asked, ['POST /rest/v1/rpc/link_for {"p_permission_id":"p1"}']);
    });

    test('an invitation address of another flavor is checked again and not '
        'used (AC-05.21)', () async {
      final deps = await _create(
        BuildFlavor.production,
        config: AppConfig(
          backendKind: BackendKind.supabase,
          supabaseUrl: 'https://example.supabase.test',
          supabasePublishableKey: _publishableKey,
          inviteBaseUrl: 'http://127.0.0.1:5000/i/',
        ),
      );
      addTearDown(deps.dispose);
      await expectLater(
        deps.invitationRepository!.linkFor('p1'),
        throwsA(
          isA<InvitationUnavailableFailure>().having(
            (e) => e.detail,
            'detail',
            contains('PORTA_INVITE_BASE_URL'),
          ),
        ),
      );
    });

    test('an injected config is checked again against the flavor, before any '
        'client is created (QA133-06)', () async {
      final factory = _CountingFactory();
      final badConfigs = <String, AppConfig>{
        // Resolved for development, handed to a production start.
        'a loopback http URL': _supabaseConfig(BuildFlavor.development),
        'a loopback https URL': AppConfig(
          backendKind: BackendKind.supabase,
          supabaseUrl: 'https://127.0.0.1',
          supabasePublishableKey: _publishableKey,
        ),
        'no URL': AppConfig(
          backendKind: BackendKind.supabase,
          supabasePublishableKey: _publishableKey,
        ),
        'no key': const AppConfig(
          backendKind: BackendKind.supabase,
          supabaseUrl: 'https://example.supabase.test',
        ),
        'a key that is not publishable': const AppConfig(
          backendKind: BackendKind.supabase,
          supabaseUrl: 'https://example.supabase.test',
          supabasePublishableKey: 'not-a-publishable-key',
        ),
      };
      for (final entry in badConfigs.entries) {
        await expectLater(
          _create(
            BuildFlavor.production,
            config: entry.value,
            factory: factory.call,
          ),
          throwsA(isA<BackendConfigException>()),
          reason: entry.key,
        );
      }
      expect(factory.calls, 0);
    });

    test('the local backend creates no Supabase client and no status '
        'service', () async {
      final factory = _CountingFactory();
      final deps = await _create(
        BuildFlavor.development,
        config: _localConfig,
        factory: factory.call,
      );
      addTearDown(deps.dispose);
      expect(factory.calls, 0);
      expect(deps.serverStatus, isNull);
    });

    test('start-up makes no network call (AC-INF1.7)', () async {
      // The factory never opens a connection, and create() itself must not
      // call the server: a dead loopback port would otherwise slow it down
      // or fail it. It completes at once with the first screen's objects.
      final stopwatch = Stopwatch()..start();
      final deps = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
        factory: _CountingFactory().call,
      );
      addTearDown(deps.dispose);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 2)));
      await deps.session.restore();
      expect(deps.session.isSignedIn, isFalse);
    });

    test('a failing client initialisation stops the start, no fallback', () {
      expect(
        _create(
          BuildFlavor.development,
          config: _supabaseConfig(BuildFlavor.development),
          factory: ({required url, required publishableKey}) =>
              throw StateError('init failed'),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('a Supabase config without a URL is refused before any client', () {
      expect(
        () => AppConfig.resolve(
          flavor: BuildFlavor.production,
          backendDefine: 'supabase',
          supabasePublishableKeyDefine: _publishableKey,
        ),
        throwsA(isA<BackendConfigException>()),
      );
    });

    test('production with the default config (supabase) refuses to start', () {
      // No `config`: create() reads it for the flavor, which is supabase.
      // With no SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY it stops on the
      // missing values; it never reaches the local backend.
      expect(
        _create(BuildFlavor.production),
        throwsA(isA<BackendConfigException>()),
      );
    });

    test('production with the local backend is still refused (guard)', () {
      expect(
        _create(BuildFlavor.production, config: _localConfig),
        throwsA(_acGuard),
      );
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

/// A stored session for [userId], not expired (its token has no `exp`).
String _sessionJson(String userId) => jsonEncode({
  'access_token': 'test-access-token',
  'token_type': 'bearer',
  'refresh_token': 'test-refresh-token',
  'expires_in': 3600,
  'user': {
    'id': userId,
    'aud': 'authenticated',
    'app_metadata': <String, Object?>{},
    'created_at': '2026-12-01T00:00:00Z',
  },
});
