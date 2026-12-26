import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/loopback_host.dart';
import 'package:porta/features/activity/data/supabase/supabase_notification_settings.dart';
import 'package:porta/features/activity/domain/notification_settings_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test against the **local Supabase stack** (P-F05.4, AC-06.53 to
/// AC-06.55): the global switch as the seeded users read and change it through
/// the real client. It runs only with these environment variables set; without
/// them every test is skipped:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key
///
/// The accounts and the test-only password are the local seed's (CONTRACTS.md
/// §5.8).
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; P-F05.4)';

  // The seed password must never reach another project.
  setUpAll(() {
    if (configured && !isLoopbackHost(Uri.parse(url).host)) {
      throw StateError('PORTA_IT_SUPABASE_URL must be the local stack');
    }
  });

  /// Signs in as [email] on a new client, as on a new phone.
  Future<SupabaseNotificationSettings> phoneOf(String email) async {
    final client = SupabaseClient(url!, key!);
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: email, password: _seedPassword);
    return SupabaseNotificationSettings(client);
  }

  test('a change on one phone is seen on another, and only by its owner '
      '(AC-06.53, AC-06.54)', () async {
    final first = await phoneOf('resident@demo.porta.test');
    final second = await phoneOf('resident@demo.porta.test');
    final admin = await phoneOf('admin@demo.porta.test');
    addTearDown(() => first.setAllEntries(true));
    await first.setAllEntries(true);
    await admin.setAllEntries(true);

    await first.setAllEntries(false);
    expect(await second.allEntriesOn(), isFalse);
    expect(await admin.allEntriesOn(), isTrue);
    await second.setAllEntries(true);
    expect(await first.allEntriesOn(), isTrue);
  }, skip: skip);

  test('a pending member and a user with no membership are refused '
      '(AC-06.55)', () async {
    final notAllowed = throwsA(isA<NotificationSettingsNotAllowedFailure>());
    for (final email in ['pending@demo.porta.test', 'none@demo.porta.test']) {
      final settings = await phoneOf(email);
      await expectLater(settings.allEntriesOn(), notAllowed, reason: email);
      await expectLater(
        settings.setAllEntries(false),
        notAllowed,
        reason: email,
      );
    }
  }, skip: skip);
}
