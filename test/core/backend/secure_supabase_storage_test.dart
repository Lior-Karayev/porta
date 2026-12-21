// The Supabase session in secure storage, with the migration of a session an
// earlier build left in SharedPreferences (RQA-A-01, #162).
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/backend/secure_supabase_storage.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';

const _key = 'sb-abc-auth-token';
const _session =
    '{"access_token":"a","refresh_token":"REFRESH-TOKEN","token_type":"bearer"}';

/// A store that fails the way a broken keystore does.
class _BrokenStorage implements LocalStringStorage {
  @override
  Future<String?> read(String key) async => throw StateError('keystore');

  @override
  Future<void> write(String key, String value) async =>
      throw StateError('keystore');

  @override
  Future<void> remove(String key) async => throw StateError('keystore');
}

/// A store whose every call never answers (a hung keystore).
class _HangingStorage implements LocalStringStorage {
  @override
  Future<String?> read(String key) => Completer<String?>().future;

  @override
  Future<void> write(String key, String value) => Completer<void>().future;

  @override
  Future<void> remove(String key) => Completer<void>().future;
}

/// A store whose write is accepted but does not read back.
class _ForgetfulStorage extends InMemoryStringStorage {
  @override
  Future<void> write(String key, String value) async {}
}

void main() {
  late InMemoryStringStorage secure;
  late InMemoryStringStorage legacy;
  late SecureSupabaseLocalStorage storage;

  setUp(() {
    secure = InMemoryStringStorage();
    legacy = InMemoryStringStorage();
    storage = SecureSupabaseLocalStorage(
      secure: secure,
      legacy: legacy,
      persistSessionKey: _key,
    );
  });

  group('the key', () {
    test('is the SDK key: sb-<first label of the host>-auth-token', () {
      expect(
        supabasePersistSessionKeyFor('https://abc.supabase.co'),
        'sb-abc-auth-token',
      );
      expect(
        supabasePersistSessionKeyFor('http://127.0.0.1:54321'),
        'sb-127-auth-token',
      );
    });
  });

  group('storing the session', () {
    test('persist, read and remove go to secure storage only', () async {
      await storage.initialize();
      expect(await storage.hasAccessToken(), isFalse);

      await storage.persistSession(_session);
      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), _session);
      expect(secure.values[_key], _session);
      expect(legacy.values, isEmpty, reason: 'nothing in SharedPreferences');

      await storage.removePersistedSession();
      expect(await storage.hasAccessToken(), isFalse);
      expect(secure.values, isEmpty);
    });

    test('a read that fails answers "no session" (fail closed)', () async {
      final broken = SecureSupabaseLocalStorage(
        secure: _BrokenStorage(),
        persistSessionKey: _key,
      );
      expect(await broken.hasAccessToken(), isFalse);
      expect(await broken.accessToken(), isNull);
    });

    test('a write that fails throws, for the SDK to log', () async {
      final broken = SecureSupabaseLocalStorage(
        secure: _BrokenStorage(),
        persistSessionKey: _key,
      );
      expect(() => broken.persistSession(_session), throwsStateError);
    });

    test('removing never throws and also scrubs a leftover old copy', () async {
      legacy.values[_key] = _session;
      await storage.removePersistedSession();
      expect(legacy.values, isEmpty);

      final broken = SecureSupabaseLocalStorage(
        secure: _BrokenStorage(),
        legacy: _BrokenStorage(),
        persistSessionKey: _key,
      );
      await broken.removePersistedSession();
    });
  });

  group('migration of a session from SharedPreferences', () {
    test('moves it: signed in after the update, no plain copy left', () async {
      legacy.values[_key] = _session;

      await storage.initialize();

      expect(secure.values[_key], _session);
      expect(legacy.values.containsKey(_key), isFalse);
      expect(await storage.accessToken(), _session);
    });

    test('other SharedPreferences keys are left alone', () async {
      legacy.values[_key] = _session;
      legacy.values['porta.drafts.user-a'] = 'drafts';
      await storage.initialize();
      expect(legacy.values, {'porta.drafts.user-a': 'drafts'});
    });

    test('a newer secure session wins over an older leftover copy', () async {
      secure.values[_key] = 'NEWER';
      legacy.values[_key] = _session;

      await storage.initialize();

      expect(secure.values[_key], 'NEWER');
      expect(legacy.values, isEmpty);
    });

    test('running it twice changes nothing more', () async {
      legacy.values[_key] = _session;
      await storage.initialize();
      await storage.initialize();
      expect(secure.values[_key], _session);
      expect(legacy.values, isEmpty);
    });

    test('without an old session nothing is written', () async {
      await storage.initialize();
      expect(secure.values, isEmpty);
      expect(legacy.values, isEmpty);
    });

    test('secure storage unusable: the old copy is removed anyway and the '
        'user signs in again', () async {
      legacy.values[_key] = _session;
      final broken = SecureSupabaseLocalStorage(
        secure: _BrokenStorage(),
        legacy: legacy,
        persistSessionKey: _key,
      );

      await broken.initialize();

      expect(legacy.values, isEmpty, reason: 'no plain-text refresh token');
      expect(await broken.hasAccessToken(), isFalse);
    });

    test('a write that does not read back is not trusted: the old copy is '
        'removed, signed out', () async {
      legacy.values[_key] = _session;
      final forgetful = SecureSupabaseLocalStorage(
        secure: _ForgetfulStorage(),
        legacy: legacy,
        persistSessionKey: _key,
      );

      await forgetful.initialize();

      expect(legacy.values, isEmpty);
      expect(await forgetful.hasAccessToken(), isFalse);
    });

    test('an unreadable old store does not stop the start', () async {
      final storage = SecureSupabaseLocalStorage(
        secure: secure,
        legacy: _BrokenStorage(),
        persistSessionKey: _key,
      );
      await storage.initialize();
      expect(secure.values, isEmpty);
    });
  });

  group('PKCE code verifier', () {
    test('lives in secure storage under its own prefix', () async {
      final pkce = SecureGotrueAsyncStorage(secure: secure, legacy: legacy);
      await pkce.setItem(key: pkceCodeVerifierKey, value: 'verifier/recovery');
      expect(await pkce.getItem(key: pkceCodeVerifierKey), 'verifier/recovery');
      expect(secure.values.keys.single, startsWith('porta.supabase.pkce.'));
      expect(legacy.values, isEmpty);

      await pkce.removeItem(key: pkceCodeVerifierKey);
      expect(await pkce.getItem(key: pkceCodeVerifierKey), isNull);
    });

    test('an old verifier in SharedPreferences is scrubbed', () async {
      legacy.values[pkceCodeVerifierKey] = 'old';
      legacy.values['other'] = 'kept';
      await SecureGotrueAsyncStorage(
        secure: secure,
        legacy: legacy,
      ).scrubLegacy();
      expect(legacy.values, {'other': 'kept'});
    });

    test('a failing store reads as empty and never throws on remove', () async {
      final pkce = SecureGotrueAsyncStorage(secure: _BrokenStorage());
      expect(await pkce.getItem(key: 'k'), isNull);
      await pkce.removeItem(key: 'k');
    });
  });

  group('other hosts and a hanging keystore (PR169-03)', () {
    test('sessions of other hosts are removed from SharedPreferences, not '
        'migrated', () async {
      legacy.values['sb-127-auth-token'] = 'LOCAL-STACK-SESSION';
      legacy.values['sb-oldref-auth-token'] = 'OLD-PROJECT-SESSION';
      legacy.values[_key] = _session;
      legacy.values['porta.drafts.user-a'] = 'drafts';
      final other = SecureSupabaseLocalStorage(
        secure: secure,
        legacy: legacy,
        persistSessionKey: _key,
        otherLegacyKeys: () async =>
            legacy.values.keys.where(legacySessionKeyPattern.hasMatch),
      );

      await other.initialize();

      expect(legacy.values, {'porta.drafts.user-a': 'drafts'});
      expect(secure.values, {_key: _session}, reason: 'only this host moves');
    });

    test('the key pattern matches session keys only', () {
      expect(legacySessionKeyPattern.hasMatch('sb-abc-auth-token'), isTrue);
      expect(legacySessionKeyPattern.hasMatch('sb-127-auth-token'), isTrue);
      expect(legacySessionKeyPattern.hasMatch('porta.auth.record.v1'), isFalse);
      expect(legacySessionKeyPattern.hasMatch('sb-abc-other'), isFalse);
      expect(
        legacySessionKeyPattern.hasMatch('x-sb-abc-auth-token-x'),
        isFalse,
      );
    });

    test('a keystore that never answers reads as no session, and the start '
        'goes on (PR169-05)', () async {
      final hung = SecureSupabaseLocalStorage(
        secure: _HangingStorage(),
        legacy: legacy,
        persistSessionKey: _key,
        ioTimeout: const Duration(milliseconds: 30),
      );
      legacy.values[_key] = _session;

      await hung.initialize(); // returns after the time bound
      expect(await hung.accessToken(), isNull);
      expect(await hung.hasAccessToken(), isFalse);
    });
  });

  group('Android backup and device transfer (RQA-A-01, PR169-01)', () {
    String manifestApplication() {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync()
          .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
      return RegExp(
        r'<application\b[^>]*>',
        dotAll: true,
      ).firstMatch(manifest)!.group(0)!;
    }

    String xml(String name) =>
        File('android/app/src/main/res/xml/$name.xml')
            .readAsStringSync()
            .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

    const domains = ['root', 'file', 'database', 'sharedpref', 'external'];

    void expectExcludesEverything(String section) {
      for (final domain in domains) {
        expect(
          RegExp('<exclude\\s+domain="$domain"\\s+path="\\."\\s*/>')
              .hasMatch(section),
          isTrue,
          reason: 'domain $domain is excluded',
        );
      }
    }

    test('the manifest turns Auto Backup off and names both rule files', () {
      final application = manifestApplication();
      expect(application, contains('android:allowBackup="false"'));
      expect(
        application,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      expect(
        application,
        contains('android:fullBackupContent="@xml/backup_rules"'),
      );
    });

    test('allowBackup alone does not stop device transfer on Android 12+: '
        'the extraction rules exclude every domain from cloud backup AND '
        'device transfer', () {
      final rules = xml('data_extraction_rules');
      final cloud = RegExp(
        r'<cloud-backup\b.*?</cloud-backup>',
        dotAll: true,
      ).firstMatch(rules)!.group(0)!;
      final transfer = RegExp(
        r'<device-transfer\b.*?</device-transfer>',
        dotAll: true,
      ).firstMatch(rules)!.group(0)!;
      expectExcludesEverything(cloud);
      expectExcludesEverything(transfer);
      expect(rules, isNot(contains('<include')), reason: 'nothing is allowed');
    });

    test('the Android 11 and below rules exclude every domain too', () {
      final rules = xml('backup_rules');
      expectExcludesEverything(rules);
      expect(rules, isNot(contains('<include')));
    });
  });
}
