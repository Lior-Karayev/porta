import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/local/local_string_storage.dart';
import 'secure_supabase_storage.dart';

/// Creates the one [SupabaseClient] of the app from the build-time values.
///
/// The composition root takes a factory so tests can pass one that returns a
/// client without any plugin or network (AC-INF1.1, AC-INF1.7).
typedef SupabaseClientFactory = Future<SupabaseClient> Function({
  required String url,
  required String publishableKey,
});

/// The real factory: initialises `supabase_flutter` once and returns its
/// client (INF1-2, D-69).
///
/// Only the project URL and the **publishable** key are passed. `initialize`
/// reads a stored session from the device but makes no request when there is
/// none; whether a stored session survives offline is P-F01.2's (INF1-6).
///
/// The SDK's session (refresh token included) and its PKCE code verifier are
/// kept in **secure storage**, not in `SharedPreferences` (RQA-A-01, #162);
/// a session of an earlier build is moved there on the first start
/// (`SecureSupabaseLocalStorage.initialize`).
///
/// The SDK's own deep-link handling is switched off: the app opens the
/// password-reset link itself through `AuthRepository.openRecoveryLink`, so a
/// link can never sign anybody in behind the repository's back (P-F01.2).
/// The flow stays PKCE: a reset link works only in the install that asked.
Future<SupabaseClient> initializeSupabaseClient({
  required String url,
  required String publishableKey,
}) async {
  final preferences = await SharedPreferences.getInstance();
  final legacy = SharedPreferencesStringStorage(preferences);
  final secure = createSecureStorage();
  final pkce = SecureGotrueAsyncStorage(secure: secure, legacy: legacy);
  await pkce.scrubLegacy();
  final supabase = await Supabase.initialize(
    url: url,
    publishableKey: publishableKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: SecureSupabaseLocalStorage(
        secure: secure,
        legacy: legacy,
        persistSessionKey: supabasePersistSessionKeyFor(url),
        // Sessions of other hosts (a development build against a local stack).
        otherLegacyKeys: () async => preferences.getKeys().where(
          (key) => legacySessionKeyPattern.hasMatch(key),
        ),
      ),
      pkceAsyncStorage: pkce,
      authFlowType: AuthFlowType.pkce,
      detectSessionInUri: false,
    ),
  );
  return supabase.client;
}
