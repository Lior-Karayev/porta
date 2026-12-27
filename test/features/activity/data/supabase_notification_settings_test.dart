import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/supabase/supabase_notification_settings.dart';
import 'package:porta/features/activity/domain/notification_settings_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// P-F05.4: the global switch on the server, against a fake call.
void main() {
  late List<(String, Map<String, dynamic>?)> calls;
  late FutureOr<dynamic> Function() answer;

  setUp(() => calls = []);

  SupabaseNotificationSettings settings() =>
      SupabaseNotificationSettings.withCall((function, params) async {
        calls.add((function, params));
        return answer();
      }, timeout: const Duration(milliseconds: 20));

  for (final value in [true, false]) {
    test('reads $value, and sends no user id (AC-06.54)', () async {
      answer = () => value;
      expect(await settings().allEntriesOn(), value);
      expect(calls, [('get_entry_notifications', null)]);
    });

    test('saves $value with the value only', () async {
      answer = () => value;
      await settings().setAllEntries(value);
      final (function, params) = calls.single;
      expect(function, 'set_entry_notifications');
      expect(params, {'p_on': value});
    });
  }

  test('an answer with another value than the one sent is not a save', () {
    answer = () => true;
    expect(
      settings().setAllEntries(false),
      throwsA(isA<NotificationSettingsUnavailableFailure>()),
    );
  });

  test('permission-not-allowed is "not allowed", for both calls '
      '(AC-06.71)', () async {
    answer = () => throw const PostgrestException(
      message: 'permission-not-allowed',
      code: 'P0001',
    );
    final notAllowed = throwsA(isA<NotificationSettingsNotAllowedFailure>());
    await expectLater(settings().allEntriesOn(), notAllowed);
    await expectLater(settings().setAllEntries(true), notAllowed);
  });

  for (final (error, detail) in <(Exception, String)>[
    (
      const PostgrestException(
        message: 'Failing row contains (Noa Levi)',
        code: '23514',
      ),
      'PostgrestException 23514',
    ),
    (const SocketException('Noa Levi'), 'SocketException'),
  ]) {
    test('the failure keeps the kind of the error, not its text: '
        '$detail', () async {
      answer = () => throw error;
      await expectLater(
        settings().allEntriesOn(),
        throwsA(
          isA<NotificationSettingsUnavailableFailure>().having(
            (f) => f.detail,
            'detail',
            detail,
          ),
        ),
      );
    });
  }

  final failures = <String, FutureOr<dynamic> Function()>{
    'offline': () => throw const SocketException('offline'),
    'another server error': () => throw const PostgrestException(
      message: 'permission-not-allowed',
      code: '42501',
    ),
    'another refusal': () => throw const PostgrestException(
      message: 'notification-setting-invalid',
      code: 'P0001',
    ),
    'no answer in time': () => Completer<dynamic>().future,
    'an empty answer': () => null,
    'an answer that is not a boolean': () => 'true',
  };
  for (final MapEntry(key: name, value: failure) in failures.entries) {
    test('$name is "unavailable", never a value (AC-06.56)', () async {
      answer = failure;
      final unavailable = throwsA(
        isA<NotificationSettingsUnavailableFailure>(),
      );
      await expectLater(settings().allEntriesOn(), unavailable);
      await expectLater(settings().setAllEntries(true), unavailable);
    });
  }
}
