// The transitions of FD-02.10, over the `transitions` cases of
// `permission_rule_vectors.json` (P-F02.3 §13). The local repository runs them
// here, and the SQL test `42_` runs them against the server functions. The
// database container cannot read the file, so `42_` repeats the cases; the
// first test keeps the two lists equal.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/local_seed/local_seed.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:porta/features/permissions/data/local/local_permission_repository.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';

const _fixturePath = 'test/fixtures/permission_rule_vectors.json';
const _sqlPath = 'supabase/tests/database/42_permission_lifecycle_test.sql';
const _storageKey = 'porta.permissions.user-a';

const _seed = LocalSeed(
  community: SeedCommunity(
    id: 'community-demo',
    name: 'Demo community',
    timeZone: 'Asia/Jerusalem',
  ),
  gates: [
    Gate(
      id: 'gate-main',
      communityId: 'community-demo',
      name: 'Main',
      isActive: true,
    ),
  ],
  users: [],
);

const _resident = AppUser(
  id: 'user-a',
  fullName: 'user-a',
  email: 'user-a@porta.local',
  role: UserRole.resident,
  membershipStatus: MembershipStatus.approved,
  communityId: 'community-demo',
);

void main() {
  final fixture =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  final cases = (fixture['transitions'] as List).cast<Map<String, dynamic>>();

  /// A repository with one permission in the state that [vector] starts from.
  ///
  /// The permission is valid from one to three hours after its creation; the
  /// clock is then moved to before, inside or after that period. The stored
  /// status and the counter are written into the saved record, because the app
  /// itself never writes the counter.
  Future<(LocalPermissionRepository, String)> start(
    Map<String, dynamic> vector,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await SharedPreferences.getInstance();
    final clock = FakeClock();
    final repository = LocalPermissionRepository(
      storage: storage,
      clock: clock,
      currentUser: () => _resident,
      gates: const LocalGateRepository(seed: _seed),
      community: const LocalCommunityContext(seed: _seed),
      newId: () => 'perm-1',
    );
    final created = await repository.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: 'Noa',
        gateId: 'gate-main',
        validFrom: clock.now().add(const Duration(hours: 1)),
        validUntil: clock.now().add(const Duration(hours: 3)),
      ),
      clientRequestId: 'req-1',
    );
    final records = (jsonDecode(storage.getString(_storageKey)!) as List)
        .cast<Map<String, dynamic>>();
    records.single['storedStatus'] = (vector['stored'] as String).toLowerCase();
    if (vector['allUsed'] as bool) {
      records.single['usedOpenings'] = created.permission.maxOpenings;
    }
    await storage.setString(_storageKey, jsonEncode(records));
    clock.advance(switch (vector['period'] as String) {
      'before' => const Duration(minutes: 30),
      'inside' => const Duration(hours: 2),
      'after' => const Duration(hours: 4),
      final other => throw StateError('unknown period $other'),
    });
    return (repository, created.id);
  }

  test('42_ repeats every transition', () {
    final row = RegExp(
      r"^  \('([^']+)', '([a-z]+)', '([A-Z]+)', '([a-z]+)', (true|false), "
      r"'([A-Za-z]+)', (true|false)\)",
      multiLine: true,
    );
    final sql = File(_sqlPath).readAsStringSync();
    final inSql = [
      for (final m in row.allMatches(sql))
        (
          m.group(1),
          m.group(2),
          m.group(3),
          m.group(4),
          m.group(5) == 'true',
          m.group(6),
          m.group(7) == 'true',
        ),
    ];
    expect(inSql, [
      for (final c in cases)
        (
          c['id'],
          c['action'],
          c['stored'],
          c['period'],
          c['allUsed'],
          c['expect'],
          c['changes'],
        ),
    ]);
  });

  for (final vector in cases) {
    test('vector: ${vector['id']}', () async {
      final (repository, id) = await start(vector);
      final before = await repository.getPermission(id);
      final call = switch (vector['action'] as String) {
        'suspend' => repository.suspendPermission,
        'resume' => repository.resumePermission,
        'cancel' => repository.cancelPermission,
        final other => throw StateError('unknown action $other'),
      };

      if (vector['expect'] == 'refused') {
        await expectLater(
          call(id),
          throwsA(isA<PermissionInvalidTransitionFailure>()),
        );
      } else {
        final after = await call(id);
        expect(after.status.name.toUpperCase(), vector['expect']);
      }

      final stored = await repository.getPermission(id);
      expect(
        stored.permission.updatedAt != before.permission.updatedAt,
        vector['changes'],
        reason: 'updatedAt moves only with a real change',
      );
      expect(
        stored.permission.usedOpenings,
        before.permission.usedOpenings,
        reason: 'the counter is never touched (FD-02.11)',
      );
    });
  }
}
