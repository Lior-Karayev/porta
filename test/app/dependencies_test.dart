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
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:porta/features/auth/data/local/local_auth_repository.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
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

/// A `FunctionsClient` that counts `invoke` calls and answers each with a
/// Gemini draft. `invoke` has a parameter of a package this project does not
/// depend on directly, so the call is read through `noSuchMethod`.
class _SpyFunctions extends Fake implements FunctionsClient {
  int invocations = 0;

  /// What the next calls answer; a draft unless a test changes it.
  int status = 200;
  Object data = const {
    'draft': {'guestName': 'Remote Dana'},
  };

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #invoke) {
      invocations++;
      return Future<FunctionResponse>.value(
        FunctionResponse(data: data, status: status),
      );
    }
    // The client constructor sets the default headers on every sub-client.
    if (invocation.isGetter && invocation.memberName == #headers) {
      return <String, String>{};
    }
    return super.noSuchMethod(invocation);
  }
}

/// A real client whose `functions` part is [spy]: no function request leaves
/// the test, and its auth part is the real one, so a session can be set.
class _SpyClient extends SupabaseClient {
  _SpyClient(super.supabaseUrl, super.supabaseKey, this.spy);

  final _SpyFunctions spy;

  @override
  FunctionsClient get functions => spy;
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
    });

    test('the switch for entry notifications is on the server in the Supabase '
        'build and on the device in the local build (P-F05.4)', () async {
      final remote = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
      );
      addTearDown(remote.dispose);
      expect(remote.notificationSettings, isA<SupabaseNotificationSettings>());
      final local = await _create(BuildFlavor.development);
      addTearDown(local.dispose);
      expect(local.notificationSettings, isA<LocalNotificationSettings>());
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

    test('saved activity is deleted at app start when nobody is signed in '
        '(AC-06.66, PR256-F1)', () async {
      const copy = 'porta.activityCache.user-1';
      final deps = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
      );
      addTearDown(deps.dispose);
      final storage = await SharedPreferences.getInstance();
      await storage.setString(copy, '{}');

      await deps.session.restore(); // what main() does before runApp
      expect(storage.containsKey(copy), isTrue);
      await deps.onSessionRestored!();
      expect(storage.containsKey(copy), isFalse);
    });

    test("when a user's session starts, somebody else's saved activity is "
        'deleted; at sign-out also their own (AC-06.32, PR256-F1)', () async {
      const own = 'porta.activityCache.user-1';
      const other = 'porta.activityCache.user-2';
      final saved = InMemoryStringStorage();
      await SessionRecordStore(saved).write(
        SessionRecord(
          user: const AppUser(
            id: 'user-1',
            fullName: 'User One',
            email: 'one@example.com',
            role: UserRole.resident,
            membershipStatus: MembershipStatus.approved,
            communityId: 'community-1',
          ),
          lastAuthenticatedAt: FakeClock().now(),
        ),
      );
      late SupabaseClient client;
      final deps = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
        session: saved,
        factory: ({required url, required publishableKey}) async =>
            client = SupabaseClient(url, publishableKey),
      );
      addTearDown(deps.dispose);
      await client.auth.recoverSession(_sessionJson('user-1'));
      final storage = await SharedPreferences.getInstance();
      await storage.setString(own, '{}');
      await storage.setString(other, '{}');

      await deps.session.restore();
      expect(deps.session.session?.user.id, 'user-1');
      await pumpEventQueue();
      expect(storage.containsKey(own), isTrue);
      expect(storage.containsKey(other), isFalse);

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

    test('the Supabase build reads the activity history from the server and '
        'keeps a copy for the time without a connection; "Simulate entry" is '
        'not offered (AC-06.27, AC-06.28, PR258-F1)', () async {
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = overrides);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final asked = <String>[];
      server.listen((request) async {
        final body = await utf8.decodeStream(request);
        if (request.uri.path.endsWith('/list_my_access_events')) {
          asked.add('${request.method} ${request.uri} $body');
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode([
              {
                'id': 'event-1',
                'kind': 'RECEIPT',
                'community_id': 'community-1',
                'permission_id': 'permission-1',
                'requested_gate_id': 'gate-1',
                'requested_gate_name': 'Main gate',
                'guest_name_snapshot': 'Dana',
                'occurred_at': '2026-12-26T10:00:00+00:00',
                'channel': 'WEB',
                'result': 'GRANTED',
                'reason_code': null,
                'remaining_after': 4,
                'attempt_count': null,
              },
            ]),
          );
        } else {
          request.response.statusCode = HttpStatus.serviceUnavailable;
        }
        await request.response.close();
      });
      final saved = InMemoryStringStorage();
      await SessionRecordStore(saved).write(
        SessionRecord(
          user: const AppUser(
            id: 'user-1',
            fullName: 'User One',
            email: 'one@example.com',
            role: UserRole.resident,
            membershipStatus: MembershipStatus.approved,
            communityId: 'community-1',
          ),
          lastAuthenticatedAt: FakeClock().now(),
        ),
      );
      late SupabaseClient client;
      final deps = await _create(
        BuildFlavor.development,
        config: AppConfig(
          backendKind: BackendKind.supabase,
          supabaseUrl: 'http://127.0.0.1:${server.port}',
          supabasePublishableKey: _publishableKey,
        ),
        session: saved,
        factory: ({required url, required publishableKey}) async =>
            client = SupabaseClient(url, publishableKey),
      );
      addTearDown(deps.dispose);
      await client.auth.recoverSession(_sessionJson('user-1'));
      await deps.session.restore();
      expect(deps.session.session?.user.communityId, 'community-1');

      expect(deps.demoAccessEventRecorder, isNull);
      final current = await deps.activityHistory!.load();
      expect(current.events.single.requestedGateName, 'Main gate');
      expect(current.savedAt, isNull);
      expect(asked, [
        'POST /rest/v1/rpc/list_my_access_events '
            '{"p_permission_id":null,"p_result":null}',
      ]);

      await server.close(force: true);
      final offline = await deps.activityHistory!.load();
      expect(offline.events.single.id, 'event-1');
      expect(offline.savedAt, isNotNull);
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

    test('the remote engine exists only with Supabase: its notice store is '
        'wired, and signed out the first draft is local with no call '
        '(AC-13.45)', () async {
      final deps = await _create(
        BuildFlavor.development,
        config: _supabaseConfig(BuildFlavor.development),
      );
      addTearDown(deps.dispose);
      expect(deps.dataUseAcknowledgement, isNotNull);
      expect(deps.aiAvailability, isNotNull);
      final result = await deps.aiDraftService.createDraft(
        text: 'Dana tomorrow 16:00-18:00',
        referenceInstant: DateTime(2026, 12, 15, 9),
        timeZone: 'Asia/Jerusalem',
        activeGateNames: const [],
      );
      // Nobody is signed in: the remote engine is skipped before any request,
      // so this offline test cannot have called the network.
      expect(result.source, DraftSource.localEngine);
      expect(result.fallbackReason, AiUnavailableReason.notConfigured);
    });

    group(
      'signed in on the Supabase branch (AC-13.45, PR183-01, PR183-02)',
      () {
        Future<(AppDependencies, _SpyClient, _SpyFunctions)> signedIn(
          String userId,
        ) async {
          SharedPreferences.setMockInitialValues({});
          final functions = _SpyFunctions();
          late _SpyClient client;
          final deps = await _create(
            BuildFlavor.development,
            config: _supabaseConfig(BuildFlavor.development),
            factory: ({required url, required publishableKey}) async =>
                client = _SpyClient(url, publishableKey, functions),
          );
          addTearDown(deps.dispose);
          await client.auth.recoverSession(_sessionJson(userId));
          return (deps, client, functions);
        }

        Future<DraftResult> ask(AppDependencies deps) =>
            deps.aiDraftService.createDraft(
              text: 'Dana tomorrow 16:00-18:00',
              referenceInstant: DateTime(2026, 12, 15, 9),
              timeZone: 'Asia/Jerusalem',
              activeGateNames: const [],
            );

        test('no function call before the notice is accepted, exactly one '
            'after', () async {
          final (deps, _, functions) = await signedIn('user-1');

          final before = await ask(deps);
          expect(functions.invocations, 0);
          expect(before.source, DraftSource.localEngine);
          expect(before.fallbackReason, AiUnavailableReason.notAcknowledged);

          await deps.dataUseAcknowledgement!.accept('user-1');
          final after = await ask(deps);
          expect(functions.invocations, 1);
          expect(after.source, DraftSource.gemini);
        });

        test("another user's acceptance does not unlock the signed-in "
            'user: the policy follows the client session', () async {
          final (deps, _, functions) = await signedIn('user-1');
          await deps.dataUseAcknowledgement!.accept('user-2');

          final result = await ask(deps);
          expect(functions.invocations, 0);
          expect(result.fallbackReason, AiUnavailableReason.notAcknowledged);
        });

        test('after sign-out no call is made, even for an accepted '
            'user', () async {
          final (deps, client, functions) = await signedIn('user-1');
          await deps.dataUseAcknowledgement!.accept('user-1');
          // The SDK drops the session first, then tells the server; with no
          // network (every request here answers 400) that last step throws.
          try {
            await client.auth.signOut(scope: SignOutScope.local);
          } on AuthException {
            // Expected in this test: the session is already gone.
          }
          expect(client.auth.currentSession, isNull);

          final result = await ask(deps);
          expect(functions.invocations, 0);
          expect(result.fallbackReason, AiUnavailableReason.notConfigured);
        });

        test('a refusal is remembered for the signed-in user, stops further '
            'calls and is forgotten by the sign-out hooks (P-F06.3 AC-13.54, '
            'AC-13.55)', () async {
          final (deps, _, functions) = await signedIn('user-1');
          await deps.dataUseAcknowledgement!.accept('user-1');
          functions.status = 429;
          functions.data = const {
            'error': {'code': 'AI_QUOTA_USER'},
          };

          final refused = await ask(deps);
          final again = await ask(deps);
          expect(functions.invocations, 1);
          expect(refused.fallbackReason, AiUnavailableReason.dailyLimitReached);
          expect(again.fallbackReason, AiUnavailableReason.dailyLimitReached);
          expect(
            deps.aiAvailability!.rememberedRefusal,
            AiUnavailableReason.dailyLimitReached,
          );

          await deps.preSignOutHooks.runAll(
            timeout: const Duration(seconds: 5),
          );
          expect(deps.aiAvailability!.rememberedRefusal, isNull);
          await ask(deps);
          expect(functions.invocations, 2);
        });
      },
    );

    test(
      'the local backend has no remote engine and no notice (AC-13.28)',
      () async {
        final deps = await _create(BuildFlavor.development);
        addTearDown(deps.dispose);
        expect(deps.dataUseAcknowledgement, isNull);
      },
    );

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
