// The reset-link deep link must agree in three places: the Dart constant, the
// Supabase redirect allow-list (config.toml) and the Android intent filter
// (P-F01.2, K10/K12). A mismatch makes the email link open nothing, or makes
// Supabase refuse the redirect, and only a device run would show it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/recovery_link.dart';

void main() {
  group('isRecoveryCallback', () {
    test('accepts the callback with a code, an error or nothing', () {
      for (final link in [
        'il.ac.kinneret.porta://recovery-callback/',
        'il.ac.kinneret.porta://recovery-callback',
        'il.ac.kinneret.porta://recovery-callback/?code=abc',
        'il.ac.kinneret.porta://recovery-callback/?error=access_denied'
            '&error_code=otp_expired',
        'il.ac.kinneret.porta://recovery-callback/#error=access_denied',
      ]) {
        expect(isRecoveryCallback(Uri.parse(link)), isTrue, reason: link);
      }
    });

    test('refuses other schemes and hosts', () {
      for (final link in [
        'https://recovery-callback/?code=abc',
        'il.ac.kinneret.porta://invite/?code=abc',
        'il.ac.kinneret.porta://recovery-callback.evil.example/?code=abc',
        'other.app://recovery-callback/?code=abc',
        'il.ac.kinneret.porta:///recovery-callback',
      ]) {
        expect(isRecoveryCallback(Uri.parse(link)), isFalse, reason: link);
      }
    });

    test('the constant is itself a recovery callback', () {
      expect(isRecoveryCallback(Uri.parse(recoveryRedirectUrl)), isTrue);
    });
  });

  group('the three places agree', () {
    test('the scheme is the Android applicationId', () {
      final kts = File('android/app/build.gradle.kts');
      final gradle = kts.existsSync()
          ? kts.readAsStringSync()
          : File('android/app/build.gradle').readAsStringSync();
      expect(gradle, contains('applicationId = "il.ac.kinneret.porta"'));
      expect(Uri.parse(recoveryRedirectUrl).scheme, 'il.ac.kinneret.porta');
    });

    test('config.toml allows the redirect, with and without the slash', () {
      final config = File('supabase/config.toml').readAsStringSync();
      final list = RegExp(
        r'additional_redirect_urls\s*=\s*\[(.*?)\]',
        dotAll: true,
      ).firstMatch(config)!.group(1)!;
      final withoutSlash = recoveryRedirectUrl.substring(
        0,
        recoveryRedirectUrl.length - 1,
      );
      expect(list, contains('"$recoveryRedirectUrl"'));
      expect(list, contains('"$withoutSlash"'));
    });

    test('the Android manifest opens the app for the callback and leaves '
        'route handling to the plugin', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync()
          .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
      final uri = Uri.parse(recoveryRedirectUrl);
      expect(manifest, contains('android:scheme="${uri.scheme}"'));
      expect(manifest, contains('android:host="${uri.host}"'));
      expect(manifest, contains('android.intent.action.VIEW'));
      expect(manifest, contains('android.intent.category.BROWSABLE'));
      expect(
        RegExp(r'flutter_deeplinking_enabled"\s+android:value="false"')
            .hasMatch(manifest),
        isTrue,
      );
    });

    test('the redirect is not an App Link (no http or https)', () {
      expect(recoveryRedirectUrl, isNot(startsWith('http')));
    });
  });
}
