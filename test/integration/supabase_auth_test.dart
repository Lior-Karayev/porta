import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';
import 'package:porta/features/auth/data/supabase/supabase_client_auth_port.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';
import 'package:porta/core/time/clock.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test of the Supabase auth adapter against the **local
/// Supabase stack** (P-F01.2, AC-14.22 to AC-14.31, AC-14.42).
///
/// It runs only when the stack is up and these environment variables are set
/// (the same two as `supabase_connectivity_test.dart`; they are not
/// `--dart-define`s, so the build-time names stay the five of D-69). Without
/// them every test is skipped, so the normal `flutter test` and CI stay green
/// with no backend:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key (printed
///   by `supabase status`)
///
/// The accounts, the community id and the shared test-only password are the
/// local seed's (`supabase/seed.sql`, CONTRACTS.md §5.8, #76). The seed is
/// never applied to the hosted project, and the password must never be used
/// there. Each run signs up new users with a unique email, so it can be
/// repeated against the same stack.
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';
const _communityId = '5eed0001-0000-4000-8000-000000000001';

/// The storage the SDK needs for the PKCE flow, which `supabase_flutter` uses
/// by default; in the app `Supabase.initialize` supplies it.
class _MemoryAsyncStorage extends GotrueAsyncStorage {
  final Map<String, String> _values = {};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _values[key] = value;
}

class _Device {
  _Device(this.url, this.key)
    : client = SupabaseClient(
        url,
        key,
        authOptions: AuthClientOptions(pkceAsyncStorage: _MemoryAsyncStorage()),
      ),
      storage = InMemoryStringStorage();

  final String url;
  final String key;
  final SupabaseClient client;
  final InMemoryStringStorage storage;

  SupabaseAuthRepository repository({PreSignOutHooks? hooks}) =>
      SupabaseAuthRepository(
        port: SupabaseClientAuthPort(client),
        clock: const SystemClock(),
        records: SessionRecordStore(storage),
        hooks: hooks,
        requestTimeout: const Duration(seconds: 10),
        restoreTimeout: const Duration(seconds: 10),
      );
}

Future<Object?> _failureOf(Future<Object?> Function() action) async {
  try {
    await action();
  } on Object catch (error) {
    return error;
  }
  return null;
}

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; P-F01.2 §13)';

  late _Device device;
  late SupabaseAuthRepository auth;

  setUp(() {
    if (!configured) return;
    device = _Device(url, key);
    auth = device.repository();
  });

  tearDown(() async {
    if (!configured) return;
    await auth.dispose();
    await device.client.dispose();
  });

  String uniqueEmail() =>
      'it.${DateTime.now().microsecondsSinceEpoch}@example.com';

  test('sign-up creates an account: status none, role resident, no community '
      '(AC-14.22)', () async {
    final email = uniqueEmail();
    final session = await auth.signUp(
      fullName: '  Integration Test  ',
      email: email,
      password: 'long-enough-1',
    );
    expect(session.user.fullName, 'Integration Test');
    expect(session.user.email, email);
    expect(session.role, UserRole.resident);
    expect(session.membershipStatus, MembershipStatus.none);
    expect(session.communityId, isNull);
    expect(device.client.auth.currentSession, isNotNull);
  }, skip: skip);

  test('signing up with an existing email is EmailAlreadyUsedFailure '
      '(AC-14.23)', () async {
    expect(
      await _failureOf(
        () => auth.signUp(
          fullName: 'Someone',
          email: ' Resident@Demo.Porta.test ',
          password: 'long-enough-1',
        ),
      ),
      isA<EmailAlreadyUsedFailure>(),
    );
    expect(device.client.auth.currentSession, isNull);
  }, skip: skip);

  test('the seeded approved resident signs in and the server supplies role '
      'and status (AC-14.25)', () async {
    final session = await auth.signIn(
      email: 'resident@demo.porta.test',
      password: _seedPassword,
    );
    expect(session.user.fullName, 'Demo Resident');
    expect(session.role, UserRole.resident);
    expect(session.membershipStatus, MembershipStatus.approved);
    expect(session.communityId, _communityId);
  }, skip: skip);

  test('the administrator, the pending member and the newcomer map '
      'correctly', () async {
    final admin = await auth.signIn(
      email: 'admin@demo.porta.test',
      password: _seedPassword,
    );
    expect(admin.role, UserRole.admin);
    expect(admin.membershipStatus, MembershipStatus.approved);

    final pending = await auth.signIn(
      email: 'pending@demo.porta.test',
      password: _seedPassword,
    );
    expect(pending.role, UserRole.resident);
    expect(pending.membershipStatus, MembershipStatus.pending);

    final newcomer = await auth.signIn(
      email: 'none@demo.porta.test',
      password: _seedPassword,
    );
    expect(newcomer.membershipStatus, MembershipStatus.none);
    expect(newcomer.communityId, isNull);
  }, skip: skip);

  test('a wrong password and an unknown email are InvalidCredentialsFailure '
      '(AC-14.26)', () async {
    expect(
      await _failureOf(
        () => auth.signIn(
          email: 'resident@demo.porta.test',
          password: 'not-the-password',
        ),
      ),
      isA<InvalidCredentialsFailure>(),
    );
    expect(
      await _failureOf(
        () => auth.signIn(email: uniqueEmail(), password: 'not-the-password'),
      ),
      isA<InvalidCredentialsFailure>(),
    );
  }, skip: skip);

  test('a new app instance over the same storage restores the session and '
      'reads the server again (AC-14.27)', () async {
    await auth.signIn(
      email: 'resident@demo.porta.test',
      password: _seedPassword,
    );
    final restarted = device.repository();
    addTearDown(restarted.dispose);
    final session = await restarted.currentSession();
    expect(session, isNotNull);
    expect(session!.membershipStatus, MembershipStatus.approved);
    expect(session.user.email, 'resident@demo.porta.test');
  }, skip: skip);

  test('a session the server revoked fails closed (AC-14.28)', () async {
    await auth.signIn(
      email: 'resident@demo.porta.test',
      password: _seedPassword,
    );
    // Another device signs in as the same user and ends every session.
    final other = SupabaseClient(
      url!,
      key!,
      authOptions: AuthClientOptions(pkceAsyncStorage: _MemoryAsyncStorage()),
    );
    addTearDown(other.dispose);
    await other.auth.signInWithPassword(
      email: 'resident@demo.porta.test',
      password: _seedPassword,
    );
    await other.auth.signOut(scope: SignOutScope.global);

    final restarted = device.repository();
    addTearDown(restarted.dispose);
    expect(await restarted.currentSession(), isNull);
    expect(device.client.auth.currentSession, isNull);
    expect(device.storage.values, isEmpty);
  }, skip: skip);

  test('sign-out runs the hook while the session still exists, then removes '
      'the session (AC-14.30, AC-14.42)', () async {
    final sawSession = <bool>[];
    final hooks = PreSignOutHooks()
      ..register(() async {
        sawSession.add(device.client.auth.currentSession != null);
      });
    await auth.dispose();
    auth = device.repository(hooks: hooks);
    await auth.signIn(
      email: 'resident@demo.porta.test',
      password: _seedPassword,
    );
    await auth.signOut();
    expect(sawSession, [true]);
    expect(device.client.auth.currentSession, isNull);
    expect(device.storage.values, isEmpty);
    expect(await auth.currentSession(), isNull);
  }, skip: skip);

  test('an unreachable server is AuthUnavailableFailure and nothing is '
      'stored (AC-14.31)', () async {
    final dead = _Device('http://127.0.0.1:1', key!);
    addTearDown(dead.client.dispose);
    final repository = dead.repository();
    addTearDown(repository.dispose);
    expect(
      await _failureOf(
        () => repository.signIn(
          email: 'resident@demo.porta.test',
          password: _seedPassword,
        ),
      ),
      isA<AuthUnavailableFailure>(),
    );
    expect(dead.storage.values, isEmpty);
  }, skip: skip);
}
