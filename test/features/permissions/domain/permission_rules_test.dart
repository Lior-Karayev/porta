import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/rules/permission_limits.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:porta/features/permissions/domain/local_time.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_validation.dart';

/// Reads the shared rule vectors (P-F02 §13.2).
Map<String, dynamic> loadVectors() => jsonDecode(
  File('test/fixtures/permission_rule_vectors.json').readAsStringSync(),
) as Map<String, dynamic>;

/// Parses `2027-03-26T02:30` into a wall-clock value.
LocalDateTime parseLocal(String text) {
  // Parsed as UTC only to read the fields: a plain DateTime.parse would use
  // the computer's own zone and shift a time that does not exist there.
  final d = DateTime.parse('${text}Z');
  return LocalDateTime(d.year, d.month, d.day, d.hour, d.minute);
}

const mainGate = Gate(
  id: 'gate-main',
  communityId: 'community-demo',
  name: 'Main',
  isActive: true,
);

NewOneTimePermission input({
  String guestName = 'Noa',
  String gateId = 'gate-main',
  required DateTime validFrom,
  required DateTime validUntil,
  int maxOpenings = 2,
}) => NewOneTimePermission(
  guestName: guestName,
  gateId: gateId,
  validFrom: validFrom,
  validUntil: validUntil,
  maxOpenings: maxOpenings,
);

void main() {
  late Map<String, dynamic> vectors;

  setUpAll(() {
    vectors = loadVectors();
  });

  group('limits and weekdays (FD-02.02)', () {
    test('PermissionLimits matches the vectors and Master FR-06/FR-07', () {
      final limits = vectors['limits'] as Map<String, dynamic>;
      expect(PermissionLimits.guestNameMaxLength, limits['guestNameMaxLength']);
      expect(PermissionLimits.minOpenings, limits['minOpenings']);
      expect(PermissionLimits.oneTimeMaxOpenings, limits['oneTimeMaxOpenings']);
      expect(
        PermissionLimits.oneTimeDefaultOpenings,
        limits['oneTimeDefaultOpenings'],
      );
      expect(
        PermissionLimits.oneTimeMaxWindow,
        Duration(hours: limits['oneTimeMaxWindowHours'] as int),
      );
      expect(
        PermissionLimits.oneTimeMaxDaysAhead,
        limits['oneTimeMaxDaysAhead'],
      );
      expect(
        PermissionLimits.recurringMaxOpenings,
        limits['recurringMaxOpenings'],
      );
      expect(
        PermissionLimits.recurringDefaultOpenings,
        limits['recurringDefaultOpenings'],
      );
      expect(PermissionLimits.recurringMaxDays, limits['recurringMaxDays']);
    });

    test('ISO weekdays: Monday = 1 … Sunday = 7 (FD-02.05)', () {
      final days = vectors['weekdays'] as Map<String, dynamic>;
      expect(days['monday'], DateTime.monday);
      expect(days['tuesday'], DateTime.tuesday);
      expect(days['sunday'], DateTime.sunday);
    });
  });

  group('time-zone conversion (FD-02.06)', () {
    test('canary: the pinned Asia/Jerusalem data knows the 2027 change', () {
      final canary = vectors['canary'] as Map<String, dynamic>;
      final local = instantToLocal(
        DateTime.parse(canary['utc'] as String),
        locationFor(canary['zone'] as String)!,
      );
      final expected = parseLocal(canary['expectLocal'] as String);
      expect(
        LocalDateTime(
          local.year,
          local.month,
          local.day,
          local.hour,
          local.minute,
        ),
        expected,
      );
      expect(
        local.timeZoneOffset,
        Duration(minutes: canary['expectOffsetMinutes'] as int),
      );
    });

    test('an unknown zone gives null, so S-03 refuses to save', () {
      expect(locationFor('Mars/Olympus_Mons'), isNull);
    });

    test('vector conversions: gap, repeat and ordinary days', () {
      for (final raw in vectors['conversions'] as List) {
        final c = raw as Map<String, dynamic>;
        final result = localToInstant(
          parseLocal(c['local'] as String),
          locationFor(c['zone'] as String)!,
        );
        if (c['expect'] == 'timeDoesNotExist') {
          expect(result, isNull, reason: c['id'] as String);
        } else {
          expect(
            result,
            DateTime.parse(c['expectUtc'] as String),
            reason: c['id'] as String,
          );
          expect(result!.isUtc, isTrue);
        }
      }
    });
  });

  group('one-time validation (FD-02.04)', () {
    final now = DateTime.utc(2027, 1, 1);

    test('vector windows, including both clock changes (AC-01.6, AC-01.7)', () {
      for (final raw in vectors['oneTime'] as List) {
        final c = raw as Map<String, dynamic>;
        final zone = locationFor(c['zone'] as String)!;
        final errors = validateNewOneTimePermission(
          input(
            validFrom: localToInstant(
              parseLocal(c['startLocal'] as String),
              zone,
            )!,
            validUntil: localToInstant(
              parseLocal(c['endLocal'] as String),
              zone,
            )!,
          ),
          now: now,
          activeGates: const [mainGate],
        );
        final codes = errors.map((e) => e.code.name).toList();
        if (c['expect'] == 'ok') {
          expect(codes, isEmpty, reason: c['id'] as String);
        } else {
          expect(codes, contains(c['expect']), reason: c['id'] as String);
        }
      }
    });

    test('AC-01.6 one millisecond over 168 hours is too long', () {
      final start = DateTime.utc(2027, 1, 17, 8);
      final errors = validateNewOneTimePermission(
        input(
          validFrom: start,
          validUntil: start.add(const Duration(hours: 168, milliseconds: 1)),
        ),
        now: now,
        activeGates: const [mainGate],
      );
      expect(errors, [
        const PermissionFieldError(
          PermissionField.validUntil,
          PermissionFieldErrorCode.windowTooLong,
        ),
      ]);
    });

    test('AC-01.21 end = now is in the past; now + 1 ms saves', () {
      final at = DateTime.utc(2027, 1, 17, 8);
      List<PermissionFieldError> check(DateTime end) =>
          validateNewOneTimePermission(
            input(
              validFrom: at.subtract(const Duration(hours: 1)),
              validUntil: end,
            ),
            now: at,
            activeGates: const [mainGate],
          );
      expect(check(at), [
        const PermissionFieldError(
          PermissionField.validUntil,
          PermissionFieldErrorCode.endInPast,
        ),
      ]);
      expect(check(at.add(const Duration(milliseconds: 1))), isEmpty);
    });

    test('the start may already have passed (FD-02.04)', () {
      final errors = validateNewOneTimePermission(
        input(
          validFrom: now.subtract(const Duration(days: 2)),
          validUntil: now.add(const Duration(days: 1)),
        ),
        now: now,
        activeGates: const [mainGate],
      );
      expect(errors, isEmpty);
    });

    test('AC-01.10 opening limits: 0 and 21 rejected; 1 and 20 save', () {
      List<PermissionFieldErrorCode> check(int limit) => [
        for (final e in validateNewOneTimePermission(
          input(
            validFrom: now,
            validUntil: now.add(const Duration(hours: 2)),
            maxOpenings: limit,
          ),
          now: now,
          activeGates: const [mainGate],
        ))
          e.code,
      ];
      expect(check(0), [PermissionFieldErrorCode.outOfRange]);
      expect(check(21), [PermissionFieldErrorCode.outOfRange]);
      expect(check(1), isEmpty);
      expect(check(20), isEmpty);
    });

    test('AC-01.10 guest names counted in code points (vectors)', () {
      for (final raw in vectors['names'] as List) {
        final c = raw as Map<String, dynamic>;
        final text = c['text'] as String;
        expect(
          guestNameLength(text),
          c['codePoints'],
          reason: c['id'] as String,
        );
        final codes = validateNewOneTimePermission(
          input(
            guestName: text,
            validFrom: now,
            validUntil: now.add(const Duration(hours: 2)),
          ),
          now: now,
          activeGates: const [mainGate],
        ).map((e) => e.code.name);
        if (c['expect'] == 'ok') {
          expect(codes, isEmpty, reason: c['id'] as String);
        } else {
          expect(codes, [c['expect']], reason: c['id'] as String);
        }
      }
    });

    test('AC-01.3 / AC-01.24 gate: missing, unknown, inactive', () {
      List<PermissionFieldErrorCode> check(String gateId, List<Gate> gates) => [
        for (final e in validateNewOneTimePermission(
          input(
            gateId: gateId,
            validFrom: now,
            validUntil: now.add(const Duration(hours: 2)),
          ),
          now: now,
          activeGates: gates,
        ))
          e.code,
      ];
      expect(check('', const [mainGate]), [PermissionFieldErrorCode.required]);
      expect(check('gate-other', const [mainGate]), [
        PermissionFieldErrorCode.gateInactive,
      ]);
      expect(
        check('gate-main', const [
          Gate(
            id: 'gate-main',
            communityId: 'community-demo',
            name: 'Main',
            isActive: false,
          ),
        ]),
        [PermissionFieldErrorCode.gateInactive],
      );
    });
  });
}
