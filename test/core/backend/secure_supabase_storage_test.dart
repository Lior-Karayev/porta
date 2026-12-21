// The Supabase session in secure storage, with the migration of a session an
// earlier build left in SharedPreferences (RQA-A-01, #162).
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

  group('Android backup (RQA-A-01)', () {
    test('the manifest turns Auto Backup off', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync()
          .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
      final application = RegExp(
        r'<application\b[^>]*>',
        dotAll: true,
      ).firstMatch(manifest)!.group(0)!;
      expect(application, contains('android:allowBackup="false"'));
    });

    test('no backup rule file re-enables it', () {
      final res = Directory('android/app/src/main/res');
      final xml = res.existsSync()
          ? res
                .listSync(recursive: true)
                .whereType<File>()
                .where((f) => f.path.endsWith('.xml'))
                .map((f) => f.readAsStringSync())
                .join('\n')
          : '';
      expect(xml, isNot(contains('<full-backup-content')));
      expect(xml, isNot(contains('<data-extraction-rules')));
    });
  });
}
