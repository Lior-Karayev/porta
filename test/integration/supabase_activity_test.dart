import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/loopback_host.dart';
import 'package:porta/features/activity/data/supabase/supabase_access_event_list_port.dart';
import 'package:porta/features/activity/data/supabase/supabase_access_event_repository.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test against the **local Supabase stack** (P-F05.2, AC-06.16,
/// AC-06.17, AC-06.19, AC-06.20): the activity history as the seeded users
/// read it through the real client. It runs only with these environment
/// variables set; without them every test is skipped:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key
///
/// Run `supabase/demo/p_f05_2_events.sql` first (`supabase/README.md`, "Demo
/// data"). The accounts and the test-only password are the local seed's
/// (CONTRACTS.md §5.8).
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';
const _demoPermissionId = '5eed0004-0000-4000-8000-000000000001';

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; P-F05.2)';

  // The seed password and the write attempts below must never reach another
  // project.
  setUpAll(() {
    if (configured && !isLoopbackHost(Uri.parse(url).host)) {
      throw StateError('PORTA_IT_SUPABASE_URL must be the local stack');
    }
  });

  /// Signs in as [email] on a new client, as on a new device.
  Future<SupabaseAccessEventRepository> deviceOf(String email) async {
    final client = SupabaseClient(url!, key!);
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: email, password: _seedPassword);
    return SupabaseAccessEventRepository(
      port: SupabaseAccessEventListPort(client),
    );
  }

  test('the resident reads the demo events, newest first and with the gate '
      'names, and the same list on a second device (AC-06.16)', () async {
    final events = await (await deviceOf('resident@demo.porta.test'))
        .listMine(permissionId: _demoPermissionId);
    expect(
      events.length,
      greaterThanOrEqualTo(3),
      reason: 'run supabase/demo/p_f05_2_events.sql first',
    );
    final times = [for (final event in events) event.occurredAt];
    expect(times, [...times]..sort((a, b) => b.compareTo(a)));

    final burst = events.firstWhere(
      (event) => event.kind == AccessEventKind.rateLimitSummary,
    );
    expect(burst.attemptCount! % 30, 0);
    expect(burst.reason, AccessReason.rateLimited);
    expect(burst.guestNameSnapshot, isNull);
    final denied = events.firstWhere(
      (event) => event.reason == AccessReason.gateNotAllowed,
    );
    expect(denied.requestedGateName, 'Parking gate');
    final granted = events.firstWhere(
      (event) => event.result == AccessResult.granted,
    );
    expect(granted.requestedGateName, 'Main gate');
    expect(granted.guestNameSnapshot, 'דנה לוי');
    expect(granted.remainingAfter, 4);

    final second = await (await deviceOf('resident@demo.porta.test'))
        .listMine(permissionId: _demoPermissionId);
    expect([for (final e in second) e.id], [for (final e in events) e.id]);
  }, skip: skip);

  test('the result filter runs on the server (AC-06.20)', () async {
    final resident = await deviceOf('resident@demo.porta.test');
    for (final result in AccessResult.values) {
      final events = await resident.listMine(result: result);
      expect(events, isNotEmpty);
      expect(events.every((event) => event.result == result), isTrue);
    }
  }, skip: skip);

  test('the administrator, who owns no permission, sees nothing, also with '
      "the resident's permission as the filter (AC-06.17)", () async {
    final admin = await deviceOf('admin@demo.porta.test');
    expect(await admin.listMine(permissionId: _demoPermissionId), isEmpty);
  }, skip: skip);

  test('a pending member and a user with no membership are refused '
      '(AC-06.19)', () async {
    for (final email in ['pending@demo.porta.test', 'none@demo.porta.test']) {
      final repository = await deviceOf(email);
      await expectLater(
        repository.listMine(),
        throwsA(isA<AccessEventsNotAllowedFailure>()),
        reason: email,
      );
    }
  }, skip: skip);

  test('the client can neither read nor write the table itself, and the API '
      'does not expose the recording functions (AC-06.9)', () async {
    final client = SupabaseClient(url!, key!);
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'resident@demo.porta.test',
      password: _seedPassword,
    );
    final table = client.from('access_events');
    final denied = throwsA(
      isA<PostgrestException>().having((e) => e.code, 'code', '42501'),
    );
    await expectLater(table.select(), denied);
    await expectLater(table.insert({'kind': 'RECEIPT'}), denied);
    await expectLater(
      table.update({'attempt_count': 1}).eq('kind', 'RATE_LIMIT_SUMMARY'),
      denied,
    );
    await expectLater(
      table.delete().eq('permission_id', _demoPermissionId),
      denied,
    );
    await expectLater(
      client.rpc<dynamic>(
        'record_rate_limit_summary',
        params: {
          'p_invitation_id': null,
          'p_channel': 'WEB',
          'p_window_start': '2026-12-26T10:00:00Z',
        },
      ),
      throwsA(
        isA<PostgrestException>().having((e) => e.code, 'code', 'PGRST202'),
      ),
    );
  }, skip: skip);
}
