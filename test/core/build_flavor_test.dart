import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/config/build_flavor.dart';

void main() {
  group('BuildFlavor.resolve (AC-14.17, contracts rev 3.1)', () {
    test('a debug build is development, with or without the flag', () {
      expect(
        BuildFlavor.resolve(
          isDebugBuild: true,
          isReleaseBuild: false,
          demoFlag: false,
        ),
        BuildFlavor.development,
      );
      expect(
        BuildFlavor.resolve(
          isDebugBuild: true,
          isReleaseBuild: false,
          demoFlag: true,
        ),
        BuildFlavor.development,
      );
    });

    test('a profile build is demo, with or without the flag', () {
      expect(
        BuildFlavor.resolve(
          isDebugBuild: false,
          isReleaseBuild: false,
          demoFlag: false,
        ),
        BuildFlavor.demo,
      );
      expect(
        BuildFlavor.resolve(
          isDebugBuild: false,
          isReleaseBuild: false,
          demoFlag: true,
        ),
        BuildFlavor.demo,
      );
    });

    test('a release build with the demo flag is demo', () {
      expect(
        BuildFlavor.resolve(
          isDebugBuild: false,
          isReleaseBuild: true,
          demoFlag: true,
        ),
        BuildFlavor.demo,
      );
    });

    test('a release build without the demo flag is production', () {
      expect(
        BuildFlavor.resolve(
          isDebugBuild: false,
          isReleaseBuild: true,
          demoFlag: false,
        ),
        BuildFlavor.production,
      );
    });
  });

  group('what each flavor allows', () {
    test('development: local backend and debug sign-in bypass', () {
      expect(BuildFlavor.development.allowsLocalBackend, isTrue);
      expect(BuildFlavor.development.allowsDebugSignInBypass, isTrue);
    });

    test('demo: local backend, no debug bypass', () {
      expect(BuildFlavor.demo.allowsLocalBackend, isTrue);
      expect(BuildFlavor.demo.allowsDebugSignInBypass, isFalse);
    });

    test('production: neither', () {
      expect(BuildFlavor.production.allowsLocalBackend, isFalse);
      expect(BuildFlavor.production.allowsDebugSignInBypass, isFalse);
    });
  });

  group('AppConfig.fromEnvironment', () {
    test('debug shortcuts follow the flavor', () {
      expect(
        AppConfig.fromEnvironment(BuildFlavor.development)
            .debugShortcutsEnabled,
        isTrue,
      );
      expect(
        AppConfig.fromEnvironment(BuildFlavor.demo).debugShortcutsEnabled,
        isFalse,
      );
      expect(
        AppConfig.resolve(
          flavor: BuildFlavor.production,
          supabaseUrlDefine: _url,
          supabasePublishableKeyDefine: _key,
        ).debugShortcutsEnabled,
        isFalse,
      );
    });

    test(
      'the sign-in bypass can never start signed in outside development',
      () {
        // PORTA_DEBUG_SIGNED_IN is not defined in tests, so it is false here
        // for every flavor; demo and production must stay false even if set.
        for (final flavor in [BuildFlavor.demo, BuildFlavor.production]) {
          expect(
            AppConfig.resolve(
              flavor: flavor,
              supabaseUrlDefine: _url,
              supabasePublishableKeyDefine: _key,
              signedInDefine: true,
            ).debugStartSignedIn,
            isFalse,
          );
        }
      },
    );
  });

  group('AppConfig.resolve: PORTA_BACKEND × flavor', () {
    BackendKind pick(BuildFlavor flavor, String define) => AppConfig.resolve(
      flavor: flavor,
      backendDefine: define,
      supabaseUrlDefine: _url,
      supabasePublishableKeyDefine: _key,
    ).backendKind;

    test(
      'not given: local in development and demo, supabase in production',
      () {
        expect(pick(BuildFlavor.development, ''), BackendKind.local);
        expect(pick(BuildFlavor.demo, ''), BackendKind.local);
        expect(
          AppConfig.resolveBackend(
            flavor: BuildFlavor.production,
            requested: '',
          ),
          BackendKind.supabase,
        );
      },
    );

    test('local: allowed in development and demo', () {
      expect(pick(BuildFlavor.development, 'local'), BackendKind.local);
      expect(pick(BuildFlavor.demo, 'local'), BackendKind.local);
    });

    test('local in production is rejected', () {
      expect(
        () => pick(BuildFlavor.production, 'local'),
        throwsA(
          isA<BackendConfigException>().having(
            (e) => e.message,
            'message',
            contains('production'),
          ),
        ),
      );
    });

    test('supabase: selectable in development and production', () {
      expect(pick(BuildFlavor.development, 'supabase'), BackendKind.supabase);
      expect(pick(BuildFlavor.production, 'supabase'), BackendKind.supabase);
    });

    test('supabase in a demo build is rejected: demo is local only (D-60)', () {
      expect(
        () => pick(BuildFlavor.demo, 'supabase'),
        throwsA(
          isA<BackendConfigException>().having(
            (e) => e.message,
            'message',
            contains('demo'),
          ),
        ),
      );
    });

    test('an unknown value fails loudly in every flavor', () {
      for (final flavor in BuildFlavor.values) {
        for (final bad in ['firebase', 'Local', 'SUPABASE', ' local', 'true']) {
          expect(
            () => pick(flavor, bad),
            throwsA(isA<BackendConfigException>()),
            reason: '${flavor.name} / "$bad"',
          );
        }
      }
    });

    test('the error message names the setting and no secret', () {
      try {
        pick(BuildFlavor.development, 'oops');
        fail('expected BackendConfigException');
      } on BackendConfigException catch (e) {
        expect(e.message, contains('PORTA_BACKEND'));
        expect(e.message, contains('"local"'));
        expect(e.message, contains('"supabase"'));
      }
    });

    test('the debug sign-in start needs a development build and the local '
        'backend (AC-14.17)', () {
      bool startsSignedIn(BuildFlavor flavor, String backend) =>
          AppConfig.resolve(
            flavor: flavor,
            backendDefine: backend,
            // Supabase needs its two values now (D-60); they are fake.
            supabaseUrlDefine: backend == 'supabase' ? _url : '',
            supabasePublishableKeyDefine: backend == 'supabase' ? _key : '',
            signedInDefine: true,
          ).debugStartSignedIn;

      // development + local (given or default): honoured.
      expect(startsSignedIn(BuildFlavor.development, 'local'), isTrue);
      expect(startsSignedIn(BuildFlavor.development, ''), isTrue);
      // development + supabase: no signed-in start.
      expect(startsSignedIn(BuildFlavor.development, 'supabase'), isFalse);
      // demo and production never honour it.
      expect(startsSignedIn(BuildFlavor.demo, ''), isFalse);
      expect(startsSignedIn(BuildFlavor.demo, 'local'), isFalse);
      expect(startsSignedIn(BuildFlavor.production, 'supabase'), isFalse);
    });

    test('fromEnvironment, with no define set, uses the flavor default', () {
      // PORTA_BACKEND is not defined in `flutter test`.
      expect(
        AppConfig.fromEnvironment(BuildFlavor.development).backendKind,
        BackendKind.local,
      );
      expect(
        AppConfig.fromEnvironment(BuildFlavor.demo).backendKind,
        BackendKind.local,
      );
      // Production defaults to supabase, which needs SUPABASE_URL and
      // SUPABASE_PUBLISHABLE_KEY: with none given it refuses, never local.
      expect(
        () => AppConfig.fromEnvironment(BuildFlavor.production),
        throwsA(isA<BackendConfigException>()),
      );
    });

    test('development with no selector is local and carries no Supabase '
        'values, even when URL and key are given', () {
      final config = AppConfig.resolve(
        flavor: BuildFlavor.development,
        supabaseUrlDefine: _url,
        supabasePublishableKeyDefine: _key,
      );
      expect(config.backendKind, BackendKind.local);
      expect(config.supabaseUrl, isNull);
      expect(config.supabasePublishableKey, isNull);
    });
  });

  group('AppConfig.resolve: SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY', () {
    AppConfig prod({String url = _url, String key = _key}) => AppConfig.resolve(
      flavor: BuildFlavor.production,
      supabaseUrlDefine: url,
      supabasePublishableKeyDefine: key,
    );

    test('production, no selector, valid URL and key: supabase', () {
      final config = prod();
      expect(config.backendKind, BackendKind.supabase);
      expect(config.supabaseUrl, _url);
      expect(config.supabasePublishableKey, _key);
    });

    test('production + local is rejected, even with a valid URL and key', () {
      expect(
        () => AppConfig.resolve(
          flavor: BuildFlavor.production,
          backendDefine: 'local',
          supabaseUrlDefine: _url,
          supabasePublishableKeyDefine: _key,
        ),
        throwsA(isA<BackendConfigException>()),
      );
    });

    test('production + empty SUPABASE_URL is rejected', () {
      expect(() => prod(url: ''), throwsA(isA<BackendConfigException>()));
      expect(() => prod(url: '   '), throwsA(isA<BackendConfigException>()));
    });

    test('production + non-https SUPABASE_URL is rejected', () {
      for (final bad in [
        'http://abcdefgh.supabase.co',
        'ftp://abcdefgh.supabase.co',
        'abcdefgh.supabase.co',
        'https://',
        'https://user:pw@abcdefgh.supabase.co',
      ]) {
        expect(
          () => prod(url: bad),
          throwsA(isA<BackendConfigException>()),
          reason: bad,
        );
      }
    });

    test('production + empty SUPABASE_PUBLISHABLE_KEY is rejected', () {
      expect(() => prod(key: ''), throwsA(isA<BackendConfigException>()));
    });

    test('a privileged key is rejected in every flavor that may use it', () {
      final serviceRole =
          '${base64Url.encode(utf8.encode('{"alg":"HS256"}'))}.'
          '${base64Url.encode(utf8.encode('{"role":"service_role"}'))}.sig';
      for (final bad in ['sb_secret_abc123', serviceRole]) {
        for (final flavor in [
          BuildFlavor.development,
          BuildFlavor.production,
        ]) {
          expect(
            () => AppConfig.resolve(
              flavor: flavor,
              backendDefine: 'supabase',
              supabaseUrlDefine: _url,
              supabasePublishableKeyDefine: bad,
            ),
            throwsA(isA<BackendConfigException>()),
            reason: '${flavor.name} / $bad',
          );
        }
      }
    });

    test('only the publishable key passes: anything else is refused '
        '(allowlist, QA133-01)', () {
      String jwt(Object payload) =>
          '${base64Url.encode(utf8.encode('{"alg":"HS256"}'))}.'
          '${base64Url.encode(utf8.encode(jsonEncode(payload)))}.sig';
      for (final bad in [
        // Assembled from fragments: no token-shaped literal is committed.
        'sbp_'
            '0123456789abcdef0123456789abcdef01234567', // access token
        'correct horse battery staple', // a password
        'postgres',
        'super-secret-jwt-secret-with-at-least-32-characters', // JWT secret
        'sb_publishable_', // no key after the prefix
        'sb_publishable_has space',
        'SB_PUBLISHABLE_abc', // the prefix is case-sensitive
        'xsb_publishable_abc',
        jwt({'role': 'authenticated'}),
        jwt({'role': 'supabase_admin'}),
        jwt({'iss': 'supabase'}), // no role at all
        jwt('anon'), // not an object
        'eyJhbGciOiJIUzI1NiJ9.e30', // two parts
        'a.b.c',
      ]) {
        for (final flavor in [
          BuildFlavor.development,
          BuildFlavor.production,
        ]) {
          expect(
            () => AppConfig.resolve(
              flavor: flavor,
              backendDefine: 'supabase',
              supabaseUrlDefine: _url,
              supabasePublishableKeyDefine: bad,
            ),
            throwsA(isA<BackendConfigException>()),
            reason: '${flavor.name} / ${bad.length} chars',
          );
        }
      }
    });

    test('a refused key is never repeated in the message', () {
      const token = 'plainpasswordvalue';
      try {
        AppConfig.validatePublishableKey(token);
        fail('expected BackendConfigException');
      } on BackendConfigException catch (e) {
        expect(e.message, isNot(contains(token)));
      }
    });

    test('a legacy anon-role JWT and an sb_publishable_ key are accepted', () {
      final anon =
          '${base64Url.encode(utf8.encode('{"alg":"HS256"}'))}.'
          '${base64Url.encode(utf8.encode('{"role":"anon"}'))}.sig';
      expect(prod(key: anon).backendKind, BackendKind.supabase);
      expect(prod(key: 'sb_publishable_abc').backendKind, BackendKind.supabase);
    });

    test('error messages never repeat the URL or the key', () {
      const secretKey = 'sb_secret_topsecretvalue';
      const badUrl = 'http://leaky.example.invalid';
      for (final call in <void Function()>[
        () => prod(key: secretKey),
        () => prod(url: badUrl),
      ]) {
        try {
          call();
          fail('expected BackendConfigException');
        } on BackendConfigException catch (e) {
          expect(e.message, isNot(contains('topsecretvalue')));
          expect(e.message, isNot(contains('leaky.example')));
        }
      }
    });

    test('development + supabase also needs a valid URL and key', () {
      expect(
        () => AppConfig.resolve(
          flavor: BuildFlavor.development,
          backendDefine: 'supabase',
        ),
        throwsA(isA<BackendConfigException>()),
      );
    });
  });
}

const _url = 'https://abcdefgh.supabase.co';
const _key = 'sb_publishable_testkey';
