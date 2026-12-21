import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/backend/server_status.dart';
import 'package:porta/core/backend/supabase_server_status_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test against the **local Supabase stack** (INF.1, AC-INF1.2).
///
/// It runs only when the stack is up and these environment variables are set
/// (they are not `--dart-define`s, so the build-time names stay the five of
/// D-69). Without them every test is skipped, so the normal `flutter test`
/// and CI stay green with no backend:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key (printed
///   by `supabase status`)
///
/// The accounts, the community name and the shared test-only password are the
/// local seed's (`supabase/seed.sql`, CONTRACTS.md §5.8, #76). The seed is
/// never applied to the hosted project, and the password must never be used
/// there.
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';
const _seedCommunity = 'Porta Demo Community';

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; INF.1 §9)';

  late SupabaseClient client;
  late SupabaseServerStatusService service;

  setUp(() {
    if (!configured) return;
    client = SupabaseClient(url, key);
    service = SupabaseServerStatusService(
      client: client,
      url: url,
      publishableKey: key,
    );
  });

  tearDown(() async {
    if (configured) await client.dispose();
  });

  Future<ServerStatus> checkAs(String email) async {
    await client.auth.signInWithPassword(email: email, password: _seedPassword);
    return service.check();
  }

  test('the local Auth health endpoint answers: connected, no sign-in, no '
      'community', () async {
    expect(await service.check(), const ServerConnected());
  }, skip: skip);

  test('the approved resident sees the seeded community through '
      'get_my_session() and get_community_context() (AC-INF1.2)', () async {
    expect(
      await checkAs('resident@demo.porta.test'),
      const ServerConnected(communityName: _seedCommunity),
    );
  }, skip: skip);

  test('the administrator sees the same community', () async {
    expect(
      await checkAs('admin@demo.porta.test'),
      const ServerConnected(communityName: _seedCommunity),
    );
  }, skip: skip);

  test('a pending member is connected but gets no community (the server '
      'answers permission-not-allowed)', () async {
    expect(await checkAs('pending@demo.porta.test'), const ServerConnected());
  }, skip: skip);

  test('a user with no membership (NONE) is connected, no community', () async {
    expect(await checkAs('none@demo.porta.test'), const ServerConnected());
  }, skip: skip);

  test('a stopped server is "not reachable" and nothing throws '
      '(AC-INF1.6)', () async {
    final dead = SupabaseServerStatusService(
      client: client,
      url: 'http://127.0.0.1:1',
      publishableKey: key!,
      timeout: const Duration(seconds: 2),
    );
    expect(await dead.check(), const ServerNotReachable());
  }, skip: skip);
}
