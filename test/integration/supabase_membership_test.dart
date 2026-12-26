// P-F01.3 against the local Supabase stack with the demo seed. Skipped unless
// PORTA_IT_SUPABASE_URL and PORTA_IT_PUBLISHABLE_KEY are set.
//
// Only calls that write nothing on the seeded database, or that are undone by
// the test itself, so the other integration tests keep their seed state.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/data/supabase/supabase_membership_port.dart';
import 'package:porta/features/community/data/supabase/supabase_membership_repository.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:porta/features/community/domain/membership_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';
const _seedJoinCode = 'DEMOJOIN001';

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; P-F01.3)';

  late SupabaseClient client;

  setUp(() {
    if (configured) client = SupabaseClient(url, key);
  });

  tearDown(() async {
    if (configured) await client.dispose();
  });

  Future<SupabaseMembershipRepository> repositoryAs(String email) async {
    await client.auth.signInWithPassword(email: email, password: _seedPassword);
    return SupabaseMembershipRepository(port: SupabaseMembershipPort(client));
  }

  test(
    'a member who sends the code again is still joined (AC-10.7a)',
    () async {
      final repository = await repositoryAs('resident@demo.porta.test');
      expect(await repository.join(' demojoin001 '), JoinOutcome.joined);
    },
    skip: skip,
  );

  test('the community name is the caller\'s own', () async {
    final repository = await repositoryAs('resident@demo.porta.test');
    expect(await repository.communityName(), 'Porta Demo Community');
  }, skip: skip);

  test('a newcomer joins, is pending, cancels once and not twice', () async {
    final repository = await repositoryAs('none@demo.porta.test');
    expect(await repository.join(_seedJoinCode), JoinOutcome.joined);
    await repository.cancelJoin();
    await expectLater(
      repository.cancelJoin(),
      throwsA(isA<MembershipNotPendingFailure>()),
    );
  }, skip: skip);

  test('the administrator sees the seeded request (AC-10.14)', () async {
    final repository = await repositoryAs('admin@demo.porta.test');
    final pending = await repository.listPending();
    expect(
      pending.map((member) => member.email),
      contains('pending@demo.porta.test'),
    );
  }, skip: skip);

  test('a resident can neither list nor decide (AC-10.16)', () async {
    final repository = await repositoryAs('resident@demo.porta.test');
    await expectLater(
      repository.listPending(),
      throwsA(isA<MembershipNotAllowedFailure>()),
    );
    await expectLater(
      repository.decide(
        '5eed0003-0000-4000-8000-000000000003',
        MembershipDecision.approve,
      ),
      throwsA(isA<MembershipNotAllowedFailure>()),
    );
  }, skip: skip);
}
