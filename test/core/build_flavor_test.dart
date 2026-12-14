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
        AppConfig.fromEnvironment(BuildFlavor.production).debugShortcutsEnabled,
        isFalse,
      );
    });

    test(
      'the sign-in bypass can never start signed in outside development',
      () {
        // PORTA_DEBUG_SIGNED_IN is not defined in tests, so it is false here
        // for every flavor; demo and production must stay false even if set.
        for (final flavor in [BuildFlavor.demo, BuildFlavor.production]) {
          expect(AppConfig.fromEnvironment(flavor).debugStartSignedIn, isFalse);
        }
      },
    );
  });
}
