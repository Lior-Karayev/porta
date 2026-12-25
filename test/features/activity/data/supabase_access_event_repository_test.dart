import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/supabase/access_event_list_port.dart';
import 'package:porta/features/activity/data/supabase/supabase_access_event_list_port.dart';
import 'package:porta/features/activity/data/supabase/supabase_access_event_repository.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Answers with [rows] or throws [error], and records the filters.
class FakePort implements AccessEventListPort {
  FakePort({this.rows = const [], this.error});

  final List<Map<String, dynamic>> rows;
  final Object? error;
  final List<(String?, String?)> asked = [];

  @override
  Future<List<Map<String, dynamic>>> listMine({
    String? permissionId,
    String? result,
  }) async {
    asked.add((permissionId, result));
    if (error case final error?) throw error;
    return rows;
  }
}

/// A denied receipt as the server sends it (P-F05.2 §11), with [changes].
Map<String, dynamic> receipt([Map<String, dynamic> changes = const {}]) => {
  'id': 'event-1',
  'kind': 'RECEIPT',
  'community_id': 'community-1',
  'permission_id': 'permission-1',
  'requested_gate_id': 'gate-1',
  'requested_gate_name': 'Main',
  'guest_name_snapshot': 'Noa',
  'occurred_at': '2027-01-05T09:30:00.123456+00:00',
  'channel': 'WEB',
  'result': 'DENIED',
  'reason_code': 'CANCELLED',
  'remaining_after': 2,
  'attempt_count': null,
  ...changes,
};

/// A rate-limit summary of a known link.
final Map<String, dynamic> summary = receipt({
  'id': 'event-2',
  'kind': 'RATE_LIMIT_SUMMARY',
  'guest_name_snapshot': null,
  'channel': 'APP',
  'reason_code': 'RATE_LIMITED',
  'remaining_after': null,
  'attempt_count': 30,
});

void main() {
  Future<List<AccessEvent>> read(List<Map<String, dynamic>> rows) =>
      SupabaseAccessEventRepository(port: FakePort(rows: rows)).listMine();

  group('SupabaseAccessEventRepository', () {
    test('translates a receipt (AC-06.5)', () async {
      final event = (await read([receipt()])).single;

      expect(event.id, 'event-1');
      expect(event.kind, AccessEventKind.receipt);
      expect(event.communityId, 'community-1');
      expect(event.permissionId, 'permission-1');
      expect(event.requestedGateId, 'gate-1');
      expect(event.requestedGateName, 'Main');
      expect(event.guestNameSnapshot, 'Noa');
      expect(event.occurredAt, DateTime.utc(2027, 1, 5, 9, 30, 0, 123, 456));
      expect(event.occurredAt.isUtc, isTrue);
      expect(event.channel, AccessChannel.web);
      expect(event.result, AccessResult.denied);
      expect(event.reason, AccessReason.cancelled);
      expect(event.remainingAfter, 2);
      expect(event.attemptCount, isNull);
    });

    test('translates a rate-limit summary (AC-06.8)', () async {
      final event = (await read([summary])).single;

      expect(event.kind, AccessEventKind.rateLimitSummary);
      expect(event.channel, AccessChannel.app);
      expect(event.reason, AccessReason.rateLimited);
      expect(event.attemptCount, 30);
      expect(event.guestNameSnapshot, isNull);
    });

    test('a granted event has no reason, and a time with another offset is '
        'read as the same instant', () async {
      final event = (await read([
        receipt({
          'result': 'GRANTED',
          'reason_code': null,
          'occurred_at': '2027-01-05T11:30:00+02:00',
        }),
      ])).single;

      expect(event.result, AccessResult.granted);
      expect(event.reason, isNull);
      expect(event.occurredAt, DateTime.utc(2027, 1, 5, 9, 30));
    });

    test('knows every reason code', () async {
      for (final reason in AccessReason.values) {
        final event = (await read([
          receipt({'reason_code': reason.code}),
        ])).single;
        expect(event.reason, reason);
      }
    });

    test('keeps the order of the server', () async {
      final events = await read([
        receipt({'id': 'b'}),
        receipt({'id': 'a'}),
        receipt({'id': 'c'}),
      ]);
      expect([for (final event in events) event.id], ['b', 'a', 'c']);
    });

    test('passes the filters on in the casing of the server', () async {
      final port = FakePort();
      final repository = SupabaseAccessEventRepository(port: port);
      expect(await repository.listMine(), isEmpty);
      await repository.listMine(
        permissionId: 'permission-1',
        result: AccessResult.denied,
      );
      await repository.listMine(result: AccessResult.granted);

      expect(port.asked, [
        (null, null),
        ('permission-1', 'DENIED'),
        (null, 'GRANTED'),
      ]);
    });

    test('a refused caller is "not allowed" (AC-06.19)', () {
      final repository = SupabaseAccessEventRepository(
        port: FakePort(error: const AccessEventListRefused()),
      );
      expect(
        repository.listMine(),
        throwsA(isA<AccessEventsNotAllowedFailure>()),
      );
    });

    for (final (name, changes) in [
      ('kind', {'kind': 'OTHER'}),
      ('channel', {'channel': 'web'}),
      ('result', {'result': 'MAYBE'}),
      ('reason', {'reason_code': 'NEW_REASON'}),
      ('missing reason of a denied event', {'reason_code': null}),
      ('reason of a granted event', {'result': 'GRANTED'}),
      ('missing id', {'id': null}),
      ('missing time', {'occurred_at': null}),
      ('time without an offset', {'occurred_at': '2027-01-05T09:30:00'}),
      ('type of the attempt count', {'attempt_count': '30'}),
    ]) {
      test('a bad row fails the whole read: $name (AC-06.25)', () async {
        await expectLater(
          read([receipt(), receipt(changes)]),
          throwsA(isA<AccessEventsUnavailableFailure>()),
        );
      });
    }

    test('any other error is "unavailable" and its text is not kept', () async {
      for (final error in [
        TimeoutException('Noa'),
        const PostgrestException(message: 'Noa', code: '42883'),
        Exception('Noa'),
      ]) {
        final repository = SupabaseAccessEventRepository(
          port: FakePort(error: error),
        );
        await expectLater(
          repository.listMine(),
          throwsA(
            isA<AccessEventsUnavailableFailure>().having(
              (failure) => '$failure ${failure.detail}',
              'text',
              isNot(contains('Noa')),
            ),
          ),
        );
      }
    });
  });

  group('SupabaseAccessEventListPort', () {
    test('sends only the two filters and returns the rows', () async {
      final sent = <Map<String, dynamic>>[];
      final port = SupabaseAccessEventListPort.withCall((params) async {
        sent.add(params);
        return <dynamic>[receipt()];
      });

      expect(await port.listMine(permissionId: 'p1', result: 'DENIED'), [
        receipt(),
      ]);
      expect(sent, [
        {'p_permission_id': 'p1', 'p_result': 'DENIED'},
      ]);
    });

    Future<Object?> errorOf(Future<dynamic> Function() answer) async {
      try {
        await SupabaseAccessEventListPort.withCall(
          (_) => answer(),
          timeout: const Duration(milliseconds: 20),
        ).listMine();
      } on Object catch (error) {
        return error;
      }
      return null;
    }

    test('knows the registered refusal only', () async {
      expect(
        await errorOf(
          () async => throw const PostgrestException(
            message: 'permission-not-allowed',
            code: 'P0001',
          ),
        ),
        isA<AccessEventListRefused>(),
      );
      for (final (message, code) in [
        ('permission-not-allowed', '42501'),
        ('activity-filter-invalid', 'P0001'),
      ]) {
        expect(
          await errorOf(
            () async => throw PostgrestException(message: message, code: code),
          ),
          isA<PostgrestException>(),
        );
      }
    });

    test('refuses an answer of the wrong shape, and stops waiting', () async {
      expect(await errorOf(() async => null), isA<FormatException>());
      expect(await errorOf(() async => 'text'), isA<FormatException>());
      expect(await errorOf(() async => [1]), isA<FormatException>());
      expect(
        await errorOf(() => Completer<dynamic>().future),
        isA<TimeoutException>(),
      );
    });
  });
}
