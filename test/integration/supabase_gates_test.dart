import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/data/supabase/supabase_gate_list_port.dart';
import 'package:porta/features/community/data/supabase/supabase_gate_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test against the **local Supabase stack** (P-F01.4, AC-10.33,
/// AC-10.34): the gate list as the seeded resident, administrator, pending
/// member and newcomer. It runs only with these environment variables set (not
/// `--dart-define`s, so the build-time names stay the five of D-69); without
/// them every test is skipped:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key
///
/// The accounts, the gates and the shared test-only password are the local
/// seed's (`supabase/seed.sql`, CONTRACTS.md §5.8). The seed is never applied
/// to the hosted project.
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';
const _seedCommunityId = '5eed0001-0000-4000-8000-000000000001';

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; P-F01.4 FR-04)';

  late SupabaseClient client;

  setUp(() {
    if (configured) client = SupabaseClient(url, key);
  });

  tearDown(() async {
    if (configured) await client.dispose();
  });

  /// Signs in as [email] and returns the repository the Supabase build uses,
  /// with the community of the session being [community].
  Future<SupabaseGateRepository> repositoryAs(
    String email, {
    String? community = _seedCommunityId,
  }) async {
    await client.auth.signInWithPassword(email: email, password: _seedPassword);
    return SupabaseGateRepository(
      port: SupabaseGateListPort(client),
      currentCommunityId: () => community,
      log: (_) {},
    );
  }

  for (final email in ['resident@demo.porta.test', 'admin@demo.porta.test']) {
    test('$email sees the two active gates, not the closed one', () async {
      final repository = await repositoryAs(email);
      final gates = await repository.listActiveGates(
        communityId: _seedCommunityId,
      );
      expect(
        [for (final gate in gates) gate.name],
        ['Main gate', 'Parking gate'],
      );
      expect(gates.every((gate) => gate.communityId == _seedCommunityId), true);
    }, skip: skip);
  }

  test('a pending member and a user with no membership get no gates (the '
      'server answers permission-not-allowed)', () async {
    for (final email in ['pending@demo.porta.test', 'none@demo.porta.test']) {
      await client.auth.signOut();
      final repository = await repositoryAs(email);
      expect(
        await repository.listActiveGates(communityId: _seedCommunityId),
        isEmpty,
        reason: email,
      );
    }
  }, skip: skip);

  test('another community id than the session: nothing is returned and no '
      'request is made', () async {
    final repository = await repositoryAs('resident@demo.porta.test');
    expect(
      await repository.listActiveGates(
        communityId: '5eed0001-0000-4000-8000-0000000000ff',
      ),
      isEmpty,
    );
  }, skip: skip);
}
