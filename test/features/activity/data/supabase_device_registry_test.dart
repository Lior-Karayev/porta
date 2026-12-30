import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/supabase/supabase_device_registry.dart';
import 'package:porta/features/activity/domain/device_registry.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// P-F05.3: the server's list of phones, against a fake call.
void main() {
  late List<(String, Map<String, dynamic>)> calls;
  late FutureOr<dynamic> Function() answer;
  late SupabaseDeviceRegistry registry;

  setUp(() {
    calls = [];
    answer = () => null;
    registry = SupabaseDeviceRegistry.withCall((function, params) async {
      calls.add((function, params));
      return answer();
    }, timeout: const Duration(milliseconds: 20));
  });

  test('sends the phone and never a user', () async {
    await registry.register('phone-1');
    await registry.unregister('phone-1');
    expect(calls.map((call) => call.$1), [
      'register_device',
      'unregister_device',
    ]);
    expect(calls[0].$2, {'p_push_token': 'phone-1', 'p_platform': 'ANDROID'});
    expect(calls[1].$2, {'p_push_token': 'phone-1'});
  });

  test('permission-not-allowed is "not allowed"', () async {
    answer = () => throw const PostgrestException(
      message: 'permission-not-allowed',
      code: 'P0001',
    );
    final refused = throwsA(isA<DeviceNotAllowedFailure>());
    await expectLater(registry.register('phone-1'), refused);
    await expectLater(registry.unregister('phone-1'), refused);
  });

  for (final (name, fail) in <(String, FutureOr<dynamic> Function())>[
    (
      'another refusal',
      () => throw const PostgrestException(
        message: 'notification-device-invalid phone-1',
        code: 'P0001',
      ),
    ),
    ('a network error', () => throw Exception('phone-1')),
    ('no answer', () => Completer<dynamic>().future),
  ]) {
    test('$name is "unavailable", without the ID of the phone', () async {
      answer = fail;
      await expectLater(
        registry.register('phone-1'),
        throwsA(
          isA<DeviceRegistryUnavailableFailure>().having(
            (failure) => '$failure ${failure.detail}',
            'text',
            isNot(contains('phone-1')),
          ),
        ),
      );
    });
  }
}
