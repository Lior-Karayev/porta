import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/local/local_string_storage.dart';

/// The key the SDK uses for the stored session in `SharedPreferences`
/// (`sb-<first label of the host>-auth-token`), which is also the key this
/// app uses in secure storage.
String supabasePersistSessionKeyFor(String url) =>
    'sb-${Uri.parse(url).host.split('.').first}-auth-token';

/// The keys under which any earlier build kept a session in
/// `SharedPreferences`: `sb-<first label of a host>-auth-token`.
final RegExp legacySessionKeyPattern = RegExp(r'^sb-.+-auth-token$');

/// The SDK's own key for the PKCE code verifier. The SDK writes it through
/// `GotrueAsyncStorage`, by default to `SharedPreferences`.
const String pkceCodeVerifierKey = 'supabase.auth.token-code-verifier';

/// Where the Supabase session is kept: **secure storage**, not
/// `SharedPreferences` (RQA-A-01, Master PRD §12).
///
/// By default `supabase_flutter` writes the whole session, **refresh token
/// included**, as plain text in `SharedPreferences`, a file that Android Auto
/// Backup would copy. This class replaces that store. The SDK calls it
/// through `FlutterAuthClientOptions.localStorage`.
///
/// **Migration.** A device that ran an earlier build has the session in
/// `SharedPreferences` under [persistSessionKey]. [initialize] moves it: it
/// copies the value into secure storage, checks that it reads back, then
/// removes the old copy, so the user stays signed in and no plain-text copy
/// is left. When secure storage cannot be used, the old copy is removed
/// anyway and the user signs in again: PRD §12 says "if secure storage is
/// unavailable, the user must sign in each launch", and a refresh token must
/// not stay where a backup could take it.
///
/// **Failure.** A read that fails answers "no session" (fail closed); a
/// failed write throws, and the SDK logs it and keeps working with the
/// session it holds in memory.
///
/// **Time bound.** The SDK initialises before the first frame, so reads and
/// the migration are bounded by [ioTimeout]: a keystore that hangs reads as
/// "no session" (fail closed) and the app still starts.
///
/// **Other hosts.** A development build pointed at a local stack stores its
/// session under another key (`sb-127-auth-token`). [otherLegacyKeys] lists
/// such keys in the old store; they are removed, not migrated, so no refresh
/// token of any project stays in `SharedPreferences` (PR169-03).
class SecureSupabaseLocalStorage extends LocalStorage {
  /// Creates the store. [legacy] is the old `SharedPreferences` store to
  /// migrate from and scrub; pass null when there is none (tests).
  const SecureSupabaseLocalStorage({
    required this.secure,
    required this.persistSessionKey,
    this.legacy,
    this.otherLegacyKeys,
    this.ioTimeout = const Duration(seconds: 3),
  });

  /// Where the session is kept now.
  final LocalStringStorage secure;

  /// The key of the session, in both stores.
  final String persistSessionKey;

  /// The store of the earlier builds, or null.
  final LocalStringStorage? legacy;

  /// Lists the keys of sessions of other hosts in [legacy] to remove, or
  /// null.
  final Future<Iterable<String>> Function()? otherLegacyKeys;

  /// How long one secure-storage step may take before it counts as failed.
  final Duration ioTimeout;

  @override
  Future<void> initialize() async {
    try {
      await _migrate().timeout(ioTimeout);
    } on Object {
      // A storage that hangs or fails must not stop the start; the next start
      // tries again.
    }
  }

  Future<void> _migrate() async {
    final old = legacy;
    if (old == null) return;
    await _removeOtherHosts(old);
    String? oldValue;
    try {
      oldValue = await old.read(persistSessionKey);
    } on Object {
      return;
    }
    if (oldValue == null) return;
    try {
      if (await secure.read(persistSessionKey) == null) {
        await secure.write(persistSessionKey, oldValue);
        if (await secure.read(persistSessionKey) != oldValue) {
          throw StateError(
            'The session did not read back from secure storage.',
          );
        }
      }
    } on Object {
      // Secure storage cannot be used: the user signs in again.
    }
    try {
      await old.remove(persistSessionKey);
    } on Object {
      // Nothing more can be done.
    }
  }

  Future<void> _removeOtherHosts(LocalStringStorage old) async {
    try {
      final keys = (await otherLegacyKeys?.call() ?? const <String>[]).toList();
      for (final key in keys) {
        if (key != persistSessionKey) await old.remove(key);
      }
    } on Object {
      // Nothing more can be done.
    }
  }

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() async {
    try {
      return await secure.read(persistSessionKey).timeout(ioTimeout);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) =>
      secure.write(persistSessionKey, persistSessionString);

  @override
  Future<void> removePersistedSession() async {
    try {
      await secure.remove(persistSessionKey);
    } on Object {
      // The SDK has already dropped the session in memory.
    }
    try {
      await legacy?.remove(persistSessionKey);
    } on Object {
      // Nothing more can be done.
    }
  }
}

/// The PKCE code verifier of a password reset (P-F01.2), kept in secure
/// storage as well: with the reset link it can finish the exchange, so it is
/// not left in `SharedPreferences` either.
class SecureGotrueAsyncStorage extends GotrueAsyncStorage {
  /// Creates the store. [legacy] is scrubbed of the SDK's old verifier key.
  const SecureGotrueAsyncStorage({required this.secure, this.legacy});

  /// Where the values are kept.
  final LocalStringStorage secure;

  /// The old `SharedPreferences` store, or null.
  final LocalStringStorage? legacy;

  String _key(String key) => 'porta.supabase.pkce.$key';

  /// Removes a verifier an earlier build left in `SharedPreferences`.
  Future<void> scrubLegacy() async {
    try {
      await legacy?.remove(pkceCodeVerifierKey);
    } on Object {
      // Nothing more can be done.
    }
  }

  @override
  Future<String?> getItem({required String key}) async {
    try {
      return await secure.read(_key(key));
    } on Object {
      return null;
    }
  }

  @override
  Future<void> setItem({required String key, required String value}) =>
      secure.write(_key(key), value);

  @override
  Future<void> removeItem({required String key}) async {
    try {
      await secure.remove(_key(key));
    } on Object {
      // A verifier that cannot be removed is overwritten by the next request.
    }
  }
}
