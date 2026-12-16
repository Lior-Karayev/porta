import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:porta/features/permissions/domain/local_time.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_validation.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';
import 'package:porta/features/permissions/domain/recurring_schedule.dart';

const mainGate = Gate(
  id: 'gate-main',
  communityId: 'community-demo',
  name: 'Main',
  isActive: true,
);

/// "08:00" → 480; "24:00" → 1440.
int minutes(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

DateTime date(String yyyyMmDd) => DateTime.parse('${yyyyMmDd}T00:00:00Z');

RecurringSchedule schedule({
  String first = '2026-12-01',
  String last = '2027-03-31',
  List<int> days = const [DateTime.tuesday],
  String start = '08:00',
  String end = '12:00',
}) => RecurringSchedule(
  firstDate: date(first),
  lastDate: date(last),
  daysOfWeek: days,
  startMinute: minutes(start),
  endMinute: minutes(end),
);

Permission recurring(
  RecurringSchedule schedule, {
  int max = 40,
  int used = 0,
  PermissionStoredStatus stored = PermissionStoredStatus.active,
}) => Permission(
  id: 'p1',
  residentId: 'user-a',
  communityId: 'community-demo',
  gateId: 'gate-main',
  guestName: 'Cleaner',
  type: PermissionType.recurring,
  validFrom: null,
  validUntil: null,
  schedule: schedule,
  maxOpenings: max,
  usedOpenings: used,
  storedStatus: stored,
  notifyOnEntry: true,
  createdVia: PermissionCreatedVia.form,
  createRequestId: 'r1',
  createdAt: DateTime.utc(2026, 11, 30),
  updatedAt: DateTime.utc(2026, 11, 30),
);

void main() {
  final jerusalem = locationFor('Asia/Jerusalem')!;
  // Tue 15 Dec 2026, 09:00Z = 11:00 in Jerusalem.
  final now = DateTime.utc(2026, 12, 15, 9);

  List<PermissionFieldError> validate(
    RecurringSchedule s, {
    int max = 20,
    DateTime? at,
    bool withZone = true,
  }) => validateNewRecurringPermission(
    NewRecurringPermission(
      guestName: 'Cleaner',
      gateId: 'gate-main',
      schedule: s,
      maxOpenings: max,
    ),
    now: at ?? now,
    activeGates: const [mainGate],
    location: withZone ? jerusalem : null,
  );

  group('window vectors (AC-02.4, 02.5, 02.10, 02.12; §13.2)', () {
    final vectors =
        (jsonDecode(
              File('test/fixtures/permission_rule_vectors.json')
                  .readAsStringSync(),
            ) as Map<String, dynamic>)['windows']
            as List<dynamic>;

    for (final raw in vectors) {
      final v = raw as Map<String, dynamic>;
      test(v['id'], () {
        final s = schedule(
          first: v['firstDate'] as String,
          last: v['lastDate'] as String,
          days: [for (final d in v['days'] as List) d as int],
          start: v['start'] as String,
          end: v['end'] as String,
        );
        final location = locationFor(v['zone'] as String)!;
        final wall = wallClockAt(
          DateTime.parse(v['nowUtc'] as String),
          location,
        );
        expect(s.isInsideWindow(wall), v['inside']);
      });
    }
  });

  group('status (FD-02.08, AC-02.6)', () {
    // Tuesdays 08:00–12:00, Tue 1 Dec – Tue 29 Dec 2026 (winter, UTC+2).
    final s = schedule(last: '2026-12-29');

    PermissionStatus at(DateTime instant, {int used = 0}) =>
        derivePermissionStatus(
          recurring(s, used: used),
          instant,
          location: jerusalem,
        );

    test('29 Dec 11:59:59.999 → ACTIVE', () {
      expect(
        at(DateTime.utc(2026, 12, 29, 9, 59, 59, 999)),
        PermissionStatus.active,
      );
    });

    test('29 Dec 12:00:00 → EXPIRED (the end is exclusive)', () {
      expect(at(DateTime.utc(2026, 12, 29, 10)), PermissionStatus.expired);
    });

    test('1 Dec 07:59:59.999 → SCHEDULED', () {
      expect(
        at(DateTime.utc(2026, 12, 1, 5, 59, 59, 999)),
        PermissionStatus.scheduled,
      );
    });

    test('between two windows it is ACTIVE', () {
      expect(at(DateTime.utc(2026, 12, 16, 12)), PermissionStatus.active);
    });

    test('used = limit → EXHAUSTED; expired still wins', () {
      expect(at(now, used: 40), PermissionStatus.exhausted);
      expect(
        at(DateTime.utc(2026, 12, 30), used: 40),
        PermissionStatus.expired,
      );
    });

    test('a recurring permission needs the time zone', () {
      expect(
        () => derivePermissionStatus(recurring(s), now),
        throwsArgumentError,
      );
    });
  });

  group('next window and remaining openings (FD-02.09, AC-02.13)', () {
    // Tuesdays 08:00–12:00, 1 Dec 2026 – 31 Mar 2027, limit 40.
    final s = schedule();

    PermissionView view(
      DateTime instant, {
      int used = 0,
      bool paused = false,
    }) => PermissionView.at(
      recurring(
        s,
        used: used,
        stored: paused
            ? PermissionStoredStatus.suspended
            : PermissionStoredStatus.active,
      ),
      instant,
      location: jerusalem,
    );

    test('inside a window → the current one', () {
      final v = view(DateTime.utc(2026, 12, 1, 7, 15)); // Tue 09:15
      expect(v.nextWindowStart, DateTime.utc(2026, 12, 1, 6));
      expect(v.nextWindowEnd, DateTime.utc(2026, 12, 1, 10));
    });

    test('on a Wednesday → Tue 8 Dec 08:00–12:00', () {
      final v = view(DateTime.utc(2026, 12, 2, 7, 15));
      expect(v.nextWindowStart, DateTime.utc(2026, 12, 8, 6));
      expect(v.nextWindowEnd, DateTime.utc(2026, 12, 8, 10));
    });

    test('after the last window → none', () {
      expect(s.windowAtOrAfter(DateTime.utc(2027, 3, 30, 12)), isNull);
      expect(view(DateTime.utc(2027, 4, 1)).nextWindowStart, isNull);
    });

    test('suspended → none', () {
      expect(view(now, paused: true).nextWindowStart, isNull);
    });

    test('used 9 of 40 → 31 left', () {
      expect(view(now, used: 9).remainingOpenings, 31);
    });

    test(
      'a window in the spring gap is shown from the jump (display only)',
      () {
        final gap = schedule(
          first: '2027-03-26',
          last: '2027-03-26',
          days: const [DateTime.friday],
          start: '02:30',
          end: '04:00',
        );
        final v = PermissionView.at(
          recurring(gap),
          DateTime.utc(2027, 3, 25, 12),
          location: jerusalem,
        );
        // 03:00 local (+03:00) is 00:00Z.
        expect(v.nextWindowStart, DateTime.utc(2027, 3, 26));
        expect(v.nextWindowEnd, DateTime.utc(2027, 3, 26, 1));
      },
    );
  });

  group('validation (FD-02.05)', () {
    Iterable<(PermissionField, PermissionFieldErrorCode)> codes(
      List<PermissionFieldError> errors,
    ) => errors.map((e) => (e.field, e.code));

    test('a valid schedule has no errors', () {
      expect(validate(schedule()), isEmpty);
    });

    test('AC-02.3 a window that crosses midnight, or no weekday', () {
      expect(codes(validate(schedule(start: '22:00', end: '02:00'))), [
        (
          PermissionField.endTime,
          PermissionFieldErrorCode.windowCrossesMidnight,
        ),
      ]);
      expect(codes(validate(schedule(days: const []))), [
        (PermissionField.daysOfWeek, PermissionFieldErrorCode.required),
      ]);
    });

    test('AC-02.7 last window already ended → rangeEnded', () {
      expect(
        codes(validate(schedule(first: '2026-11-01', last: '2026-12-08'))),
        [(PermissionField.endDate, PermissionFieldErrorCode.rangeEnded)],
      );
    });

    test('AC-02.7 no selected weekday in the range → noWindowInRange', () {
      // Wed 16 – Mon 21 Dec 2026 holds no Tuesday.
      expect(
        codes(validate(schedule(first: '2026-12-16', last: '2026-12-21'))),
        [
          (
            PermissionField.daysOfWeek,
            PermissionFieldErrorCode.noWindowInRange,
          ),
        ],
      );
    });

    test(
      'AC-02.8 365 dates save, 366 do not; limit 500 saves, 501 does not',
      () {
        final at = DateTime.utc(2026, 12, 20);
        expect(
          validate(
            schedule(first: '2027-01-01', last: '2027-12-31'),
            at: at,
          ),
          isEmpty,
        );
        expect(
          codes(
            validate(
              schedule(first: '2027-01-01', last: '2028-01-01'),
              at: at,
            ),
          ),
          [(PermissionField.endDate, PermissionFieldErrorCode.rangeTooLong)],
        );
        expect(validate(schedule(), max: 500), isEmpty);
        expect(codes(validate(schedule(), max: 501)), [
          (PermissionField.maxOpenings, PermissionFieldErrorCode.outOfRange),
        ]);
        expect(codes(validate(schedule(), max: 0)), [
          (PermissionField.maxOpenings, PermissionFieldErrorCode.outOfRange),
        ]);
      },
    );

    test('AC-02.9 ISO weekdays: Monday = 1, Sunday = 7', () {
      expect(DateTime.monday, 1);
      expect(DateTime.sunday, 7);
      // Tue 1 Dec 2026 is weekday 2.
      expect(date('2026-12-01').weekday, DateTime.tuesday);
      expect(codes(validate(schedule(days: const [0]))), [
        (PermissionField.daysOfWeek, PermissionFieldErrorCode.outOfRange),
      ]);
    });

    test('AC-02.11 a first date in the past is fine', () {
      expect(validate(schedule(first: '2026-12-14')), isEmpty);
    });

    test('AC-02.12 an end of 24:00 is fine; a start of 24:00 is not', () {
      expect(validate(schedule(start: '20:00', end: '24:00')), isEmpty);
      expect(codes(validate(schedule(start: '24:00', end: '24:00'))), [
        (PermissionField.startTime, PermissionFieldErrorCode.outOfRange),
      ]);
    });

    test('the last date before the first → endDate / endNotAfterStart', () {
      expect(
        codes(validate(schedule(first: '2027-01-10', last: '2027-01-09'))),
        [(PermissionField.endDate, PermissionFieldErrorCode.endNotAfterStart)],
      );
    });

    test('no time zone → timeZoneUnavailable', () {
      expect(codes(validate(schedule(), withZone: false)), [
        (
          PermissionField.startDate,
          PermissionFieldErrorCode.timeZoneUnavailable,
        ),
      ]);
    });
  });

  test('schedule JSON round trip', () {
    final s = schedule(days: const [7, 2, 2], end: '24:00');
    final back = RecurringSchedule.fromJson(s.toJson());
    expect(back.canonical, s.canonical);
    expect(back.daysOfWeek, [2, 7]);
  });
}
