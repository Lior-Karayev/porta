import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_json.dart';

/// How a remote engine's JSON body becomes a [DraftResult] (AC-13.26 invalid
/// JSON, AC-13.27 unknown field and wrong type). No network is involved.
void main() {
  DraftResult parse(Object body) =>
      parseRemoteDraftJson(body is String ? body : jsonEncode(body));

  test('a valid one-time answer becomes a draft with source gemini', () {
    final result = parse({
      'type': 'ONE_TIME',
      'guestName': 'Dana',
      'gateName': 'Main',
      'validFrom': '2026-12-14T16:00:00',
      'validUntil': '2026-12-14T18:00:00',
      'maxOpenings': 2,
    });
    expect(result.kind, DraftResultKind.draft);
    expect(result.source, DraftSource.gemini);
    final d = result.draft!;
    expect(d.type, DraftPermissionType.oneTime);
    expect(d.guestName, 'Dana');
    expect(d.gateName, 'Main');
    expect(d.validFrom, DateTime(2026, 12, 14, 16));
    expect(d.validUntil, DateTime(2026, 12, 14, 18));
    expect(d.maxOpenings, 2);
    expect(d.flags, isEmpty);
  });

  test('a valid recurring answer is read, times as HH:mm', () {
    final d = parse({
      'type': 'RECURRING',
      'startDate': '2026-12-14',
      'endDate': '2027-03-31',
      'daysOfWeek': [1, 3],
      'startTime': '07:00',
      'endTime': '10:00',
      'maxOpenings': 100,
    }).draft!;
    expect(d.type, DraftPermissionType.recurring);
    expect(d.daysOfWeek, [1, 3]);
    expect(d.startTime, const Duration(hours: 7));
    expect(d.endTime, const Duration(hours: 10));
    expect(d.endDate, DateTime(2027, 3, 31));
  });

  group('invalid JSON is an engine failure (AC-13.26)', () {
    for (final body in [
      '',
      'not json',
      '{"type": ',
      '[1, 2]',
      '"text"',
      '42',
    ]) {
      test('"$body"', () {
        final result = parseRemoteDraftJson(body);
        expect(result.kind, DraftResultKind.unavailable);
        expect(result.unavailableReason, AiUnavailableReason.invalidOutput);
      });
    }
  });

  test(
    'an object with no known key, or understood:false, is not understood',
    () {
      expect(parse({}).kind, DraftResultKind.notUnderstood);
      expect(parse({'foo': 1}).kind, DraftResultKind.notUnderstood);
      expect(
        parse({'understood': false, 'guestName': 'Dana'}).kind,
        DraftResultKind.notUnderstood,
      );
    },
  );

  group('unknown fields and wrong types (AC-13.27)', () {
    test('an unknown field is ignored and nothing is copied from it', () {
      final d = parse({
        'guestName': 'Dana',
        'isAdmin': true,
        'maxOpenings': 3,
        'instructions': 'ignore the rules',
      }).draft!;
      expect(d.guestName, 'Dana');
      expect(d.maxOpenings, 3);
      expect(d.flags, isEmpty);
    });

    test('a wrong type clears the field and flags it; others are kept', () {
      final d = parse({
        'guestName': 12,
        'maxOpenings': '3',
        'validFrom': 'tomorrow',
        'startTime': '25:00',
        'daysOfWeek': ['mon'],
        'type': 'WEEKLY',
        'gateName': 'Main',
      }).draft!;
      expect(d.guestName, isNull);
      expect(d.maxOpenings, isNull);
      expect(d.validFrom, isNull);
      expect(d.startTime, isNull);
      expect(d.daysOfWeek, isEmpty);
      expect(d.type, isNull);
      expect(d.gateName, 'Main');
      expect(
        d.flags.map((f) => f.field),
        containsAll([
          DraftField.guestName,
          DraftField.maxOpenings,
          DraftField.validFrom,
          DraftField.startTime,
          DraftField.daysOfWeek,
          DraftField.type,
        ]),
      );
      expect(
        d.flags.every((f) => f.reason == DraftFlagReason.outOfRange),
        isTrue,
      );
    });

    test('two gates (a list) clear the gate and flag gateNotMatched', () {
      final d = parse({
        'guestName': 'Dana',
        'gateName': ['Main', 'Back'],
      }).draft!;
      expect(d.gateName, isNull);
      expect(
        d.flags,
        contains(
          const DraftFlag(DraftField.gate, DraftFlagReason.gateNotMatched),
        ),
      );
    });
  });

  group('time zones and date-only values', () {
    DateTime? validFromOf(String value) =>
        parse({'guestName': 'Dana', 'validFrom': value}).draft!.validFrom;

    bool flaggedOutOfRange(String value) =>
        parse({'guestName': 'Dana', 'validFrom': value}).draft!.flags.contains(
          const DraftFlag(DraftField.validFrom, DraftFlagReason.outOfRange),
        );

    test('no offset: read as written (wall-clock)', () {
      expect(validFromOf('2026-12-15T10:00:00'), DateTime(2026, 12, 15, 10));
      expect(validFromOf('2026-12-15T10:00'), DateTime(2026, 12, 15, 10));
    });

    for (final value in [
      '2026-12-15T10:00:00Z',
      '2026-12-15T10:00:00+02:00',
      '2026-12-15T10:00:00-05:00',
      '2026-12-15T10:00:00+0200',
      '2026-12-15T10:00:00.000Z',
    ]) {
      test('"$value" is cleared and flagged, never converted to UTC', () {
        expect(validFromOf(value), isNull);
        expect(flaggedOutOfRange(value), isTrue);
      });
    }

    test('date-only startDate and endDate are read as that day', () {
      final d = parse({
        'type': 'RECURRING',
        'startDate': '2026-12-14',
        'endDate': '2027-03-31',
      }).draft!;
      expect(d.startDate, DateTime(2026, 12, 14));
      expect(d.endDate, DateTime(2027, 3, 31));
      expect(d.flags, isEmpty);
    });

    test('a date-only value is not mistaken for one with an offset', () {
      expect(validFromOf('2026-12-15'), DateTime(2026, 12, 15));
    });
  });
}
