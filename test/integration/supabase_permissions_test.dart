import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/loopback_host.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/permissions/data/permission_view_json.dart';
import 'package:porta/features/permissions/data/supabase/supabase_permission_repository.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test against the **local Supabase stack** (P-F02.2, AC-01.31):
/// a permission created in one session appears in a second session of the same
/// resident with the same list entry, details, status and remaining openings.
/// It runs only with these environment variables set; without them it is
/// skipped:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key
///
/// The account, the gate and the test-only password are the local seed's
/// (CONTRACTS.md §5.8). Every run leaves three permissions of the seeded
/// resident; `supabase db reset` removes them.
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';
const _mainGateId = '5eed0002-0000-4000-8000-000000000001';

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; P-F02.2)';

  // The seed password must never reach another project.
  setUpAll(() {
    if (configured && !isLoopbackHost(Uri.parse(url).host)) {
      throw StateError('PORTA_IT_SUPABASE_URL must be the local stack');
    }
  });

  /// The seeded resident's permissions on a new client with its own sign-in,
  /// as on another device.
  Future<SupabasePermissionRepository> session() async {
    final client = SupabaseClient(url!, key!);
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'resident@demo.porta.test',
      password: _seedPassword,
    );
    return SupabasePermissionRepository(
      client,
      // Only the app's own quick check reads this; the server decides.
      currentUser: () => AppUser(
        id: client.auth.currentUser!.id,
        fullName: 'Demo Resident',
        email: 'resident@demo.porta.test',
        role: UserRole.resident,
        membershipStatus: MembershipStatus.approved,
      ),
    );
  }

  /// A new request ID: 32 lower-case hexadecimal characters.
  String newRequestId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Everything the server says about [view], except when it said it.
  Map<String, Object?> shown(PermissionView view) =>
      permissionViewToJson(view)..remove('server_time');

  test('a second session shows the same list entry, details, status and '
      'remaining openings (AC-01.31)', () async {
    final first = await session();
    final now = DateTime.now().toUtc();

    Future<PermissionView> create(DateTime from) =>
        first.createOneTimePermission(
          input: NewOneTimePermission(
            guestName: 'Noa',
            gateId: _mainGateId,
            validFrom: from,
            validUntil: from.add(const Duration(hours: 2)),
            maxOpenings: 2,
          ),
          clientRequestId: newRequestId(),
        );

    final created = [
      (await create(now), PermissionStatus.active),
      (
        await create(now.add(const Duration(days: 1))),
        PermissionStatus.scheduled,
      ),
    ];

    final second = await session();
    final firstList = {
      for (final view in await first.listMyPermissions()) view.id: view,
    };
    final secondList = await second.listMyPermissions();
    expect(
      secondList.map((view) => view.id),
      firstList.keys,
      reason: 'the same permissions in the same order',
    );

    for (final (view, status) in created) {
      expect(view.status, status);
      expect(view.remainingOpenings, 2);

      final entry = secondList.singleWhere((other) => other.id == view.id);
      expect(shown(entry), shown(firstList[view.id]!), reason: 'list entry');

      final details = await second.getPermission(view.id);
      expect(
        shown(details),
        shown(await first.getPermission(view.id)),
        reason: 'details',
      );
      expect(shown(details), shown(view), reason: 'as it was created');
      expect(details.status, status);
      expect(details.remainingOpenings, 2);
    }
  }, skip: skip);

  test('the entry notification changed in one session shows in a second one '
      '(AC-06.72)', () async {
    final first = await session();
    final from = DateTime.now().toUtc();
    final created = await first.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: 'Noa',
        gateId: _mainGateId,
        validFrom: from,
        validUntil: from.add(const Duration(hours: 2)),
        maxOpenings: 2,
      ),
      clientRequestId: newRequestId(),
    );
    expect(created.permission.notifyOnEntry, isTrue);

    final changed = await first.setNotifyOnEntry(created.id, false);
    expect(changed.permission.notifyOnEntry, isFalse);

    final second = await session();
    final details = await second.getPermission(created.id);
    expect(shown(details), shown(changed));
  }, skip: skip);
}
