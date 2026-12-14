import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';

final DateTime now = DateTime(2026, 12, 13, 9);
const List<String> gates = ['Main', 'Side'];

Draft clean(Draft draft, {DateTime? at, List<String> activeGates = gates}) =>
    sanitizeDraft(
      draft,
      activeGateNames: activeGates,
      referenceInstant: at ?? now,
      timeZone: 'Asia/Jerusalem',
    );

bool flagged(Draft d, DraftField f, [DraftFlagReason? r]) =>
    d.flags.any((x) => x.field == f && (r == null || x.reason == r));

Draft oneTime({
  String? guest = 'Dana',
  String? gate = 'Main',
  DateTime? from,
  DateTime? until,
  int? openings = 2,
}) => Draft(
  type: DraftPermissionType.oneTime,
  guestName: guest,
  gateName: gate,
  validFrom: from ?? DateTime(2026, 12, 14, 16),
  validUntil: until ?? DateTime(2026, 12, 14, 18),
  maxOpenings: openings,
);

void main() {
  test('a valid one-time draft passes unchanged and has no flags', () {
    final d = clean(oneTime());
    expect(d.isComplete, isTrue);
    expect(d.guestName, 'Dana');
    expect(d.gateName, 'Main');
    expect(d.maxOpenings, 2);
  });

  group('required fields (undetermined)', () {
    test('every missing field is flagged "please choose"', () {
      final d = clean(const Draft());
      for (final field in [
        DraftField.type,
        DraftField.guestName,
        DraftField.gate,
        DraftField.validFrom,
        DraftField.validUntil,
        DraftField.startDate,
        DraftField.endDate,
        DraftField.daysOfWeek,
        DraftField.startTime,
        DraftField.endTime,
        DraftField.maxOpenings,
      ]) {
        expect(
          flagged(d, field, DraftFlagReason.undetermined),
          isTrue,
          reason: '$field',
        );
      }
    });

    test('a one-time draft is not flagged for recurring-only fields', () {
      final d = clean(oneTime());
      expect(flagged(d, DraftField.daysOfWeek), isFalse);
      expect(flagged(d, DraftField.startTime), isFalse);
    });
  });

  group('limits (AC-13.3, AC-13.27)', () {
    test('an opening limit of 1000 or 0 is cleared and flagged', () {
      for (final bad in [1000, 0, -3, 21]) {
        final d = clean(oneTime(openings: bad));
        expect(d.maxOpenings, isNull, reason: '$bad');
        expect(
          flagged(d, DraftField.maxOpenings, DraftFlagReason.outOfRange),
          isTrue,
        );
      }
    });

    test('a recurring limit may be up to 500', () {
      final base = Draft(
        type: DraftPermissionType.recurring,
        guestName: 'Gardener',
        gateName: 'Main',
        startDate: DateTime(2026, 12, 13),
        endDate: DateTime(2027, 3, 31),
        daysOfWeek: const [DateTime.sunday],
        startTime: const Duration(hours: 7),
        endTime: const Duration(hours: 10),
        maxOpenings: 500,
      );
      expect(clean(base).isComplete, isTrue);
      final over = Draft(
        type: base.type,
        guestName: base.guestName,
        gateName: base.gateName,
        startDate: base.startDate,
        endDate: base.endDate,
        daysOfWeek: base.daysOfWeek,
        startTime: base.startTime,
        endTime: base.endTime,
        maxOpenings: 501,
      );
      expect(clean(over).maxOpenings, isNull);
    });

    test('a guest name over 60 characters is cleared', () {
      final d = clean(oneTime(guest: 'x' * 61));
      expect(d.guestName, isNull);
      expect(
        flagged(d, DraftField.guestName, DraftFlagReason.outOfRange),
        isTrue,
      );
    });

    test('end must be after start and at most 7 days later', () {
      var d = clean(oneTime(until: DateTime(2026, 12, 14, 16)));
      expect(d.validUntil, isNull);
      expect(
        flagged(d, DraftField.validUntil, DraftFlagReason.outOfRange),
        isTrue,
      );

      d = clean(oneTime(until: DateTime(2026, 12, 21, 16)));
      expect(d.validUntil, DateTime(2026, 12, 21, 16)); // exactly 7 days
      d = clean(oneTime(until: DateTime(2026, 12, 21, 16, 1)));
      expect(d.validUntil, isNull);
    });

    test('an end in the past is flagged "end not in future" (AC-13.16)', () {
      final d = clean(
        oneTime(
          from: DateTime(2026, 12, 14, 10),
          until: DateTime(2026, 12, 14, 12),
        ),
        at: DateTime(2026, 12, 14, 14),
      );
      expect(d.validFrom, DateTime(2026, 12, 14, 10));
      expect(d.validUntil, isNull);
      expect(
        flagged(d, DraftField.validUntil, DraftFlagReason.endNotInFuture),
        isTrue,
      );
    });

    test('a recurring range over 365 days or reversed is cleared', () {
      Draft recurring(DateTime start, DateTime end) => Draft(
        type: DraftPermissionType.recurring,
        guestName: 'A',
        gateName: 'Main',
        startDate: start,
        endDate: end,
        daysOfWeek: const [1, 1, 9, 3],
        startTime: const Duration(hours: 9),
        endTime: const Duration(hours: 8),
        maxOpenings: 3,
      );
      var d = clean(recurring(DateTime(2026, 12, 13), DateTime(2027, 12, 13)));
      expect(d.endDate, isNull); // 366 days inclusive
      expect(
        flagged(d, DraftField.endDate, DraftFlagReason.outOfRange),
        isTrue,
      );
      d = clean(recurring(DateTime(2026, 12, 13), DateTime(2027, 12, 12)));
      expect(d.endDate, DateTime(2027, 12, 12)); // 365 days inclusive
      d = clean(recurring(DateTime(2026, 12, 20), DateTime(2026, 12, 14)));
      expect(d.endDate, isNull);
      // Weekdays are de-duplicated, sorted, and 9 is dropped; the daily end
      // before the start is cleared.
      expect(d.daysOfWeek, [1, 3]);
      expect(d.endTime, isNull);
      expect(
        flagged(d, DraftField.endTime, DraftFlagReason.outOfRange),
        isTrue,
      );
    });
  });

  group('gate must match exactly one active gate (AC-13.10)', () {
    test('a gate of another community is cleared', () {
      final d = clean(oneTime(gate: 'Other community gate'));
      expect(d.gateName, isNull);
      expect(
        flagged(d, DraftField.gate, DraftFlagReason.gateNotMatched),
        isTrue,
      );
    });

    test('matching ignores case and spaces and returns the real name', () {
      expect(clean(oneTime(gate: '  main ')).gateName, 'Main');
    });

    test('two gates with the same name match nothing', () {
      final d = clean(oneTime(gate: 'Main'), activeGates: ['Main', 'main']);
      expect(d.gateName, isNull);
      expect(
        flagged(d, DraftField.gate, DraftFlagReason.gateNotMatched),
        isTrue,
      );
    });
  });

  test('the engine\'s own reason is kept for a field that stays empty', () {
    final d = clean(
      const Draft(
        flags: [DraftFlag(DraftField.gate, DraftFlagReason.gateNotMatched)],
      ),
    );
    expect(flagged(d, DraftField.gate, DraftFlagReason.gateNotMatched), isTrue);
  });

  test('sanitising twice gives the same draft (idempotent)', () {
    final once = clean(oneTime(openings: 1000));
    final twice = clean(once);
    expect(twice.maxOpenings, once.maxOpenings);
    expect(twice.flags.toSet(), once.flags.toSet());
  });
}
