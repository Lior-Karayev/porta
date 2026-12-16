import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';

final validFrom = DateTime.utc(2026, 12, 4, 17); // Fri 19:00 in Jerusalem
final validUntil = DateTime.utc(2026, 12, 4, 21, 59); // Fri 23:59

/// A one-time permission for the status tests.
Permission permission({
  PermissionStoredStatus stored = PermissionStoredStatus.active,
  int used = 0,
  int limit = 2,
}) => Permission(
  id: 'p1',
  residentId: 'user-resident',
  communityId: 'community-demo',
  gateId: 'gate-main',
  guestName: 'Noa',
  type: PermissionType.oneTime,
  validFrom: validFrom,
  validUntil: validUntil,
  maxOpenings: limit,
  usedOpenings: used,
  storedStatus: stored,
  notifyOnEntry: true,
  createdVia: PermissionCreatedVia.form,
  createRequestId: 'r1',
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

void main() {
  const ms = Duration(milliseconds: 1);
  final before = validFrom.subtract(const Duration(hours: 1));
  final during = validFrom.add(const Duration(hours: 1));
  final after = validUntil.add(const Duration(hours: 1));

  group('AC-03.8 precedence (FR-13, Master Diagram 2)', () {
    test('cancelled + expired → CANCELLED', () {
      expect(
        derivePermissionStatus(
          permission(stored: PermissionStoredStatus.cancelled),
          after,
        ),
        PermissionStatus.cancelled,
      );
    });

    test('suspended + expired → SUSPENDED', () {
      expect(
        derivePermissionStatus(
          permission(stored: PermissionStoredStatus.suspended),
          after,
        ),
        PermissionStatus.suspended,
      );
    });

    test('expired + used = limit → EXPIRED', () {
      expect(
        derivePermissionStatus(permission(used: 2), after),
        PermissionStatus.expired,
      );
    });

    test('used = limit + before start → EXHAUSTED', () {
      expect(
        derivePermissionStatus(permission(used: 2), before),
        PermissionStatus.exhausted,
      );
    });

    test('before start → SCHEDULED; otherwise → ACTIVE', () {
      expect(
        derivePermissionStatus(permission(), before),
        PermissionStatus.scheduled,
      );
      expect(
        derivePermissionStatus(permission(), during),
        PermissionStatus.active,
      );
    });
  });

  group('boundaries (FD-02.08, PD-F02-6)', () {
    test('at exactly validFrom → ACTIVE; 1 ms earlier → SCHEDULED', () {
      expect(
        derivePermissionStatus(permission(), validFrom),
        PermissionStatus.active,
      );
      expect(
        derivePermissionStatus(permission(), validFrom.subtract(ms)),
        PermissionStatus.scheduled,
      );
    });

    test('the end is inclusive: at validUntil ACTIVE, 1 ms later EXPIRED', () {
      expect(
        derivePermissionStatus(permission(), validUntil),
        PermissionStatus.active,
      );
      expect(
        derivePermissionStatus(permission(), validUntil.add(ms)),
        PermissionStatus.expired,
      );
    });
  });

  group('remaining openings (FR-08)', () {
    test('limit − used, never below 0', () {
      expect(permission(used: 0, limit: 5).remainingOpenings, 5);
      expect(permission(used: 3, limit: 5).remainingOpenings, 2);
      expect(permission(used: 7, limit: 5).remainingOpenings, 0);
    });
  });

  group('next window (FD-02.09)', () {
    test('one-time: its own window while SCHEDULED or ACTIVE', () {
      for (final now in [before, during]) {
        final view = PermissionView.at(permission(), now);
        expect(view.nextWindowStart, validFrom);
        expect(view.nextWindowEnd, validUntil);
      }
    });

    test('none when suspended, expired, exhausted or cancelled', () {
      final cases = [
        PermissionView.at(
          permission(stored: PermissionStoredStatus.suspended),
          during,
        ),
        PermissionView.at(permission(), after),
        PermissionView.at(permission(used: 2), during),
        PermissionView.at(
          permission(stored: PermissionStoredStatus.cancelled),
          during,
        ),
      ];
      for (final view in cases) {
        expect(view.nextWindowStart, isNull, reason: view.status.name);
        expect(view.nextWindowEnd, isNull, reason: view.status.name);
      }
    });
  });

  group('filters (FR-14, FD-02.12)', () {
    test('Active = active + scheduled; Suspended; Ended = the rest', () {
      final map = {
        for (final filter in PermissionFilter.values)
          filter: [
            for (final status in PermissionStatus.values)
              if (filter.includes(status)) status,
          ],
      };
      expect(map[PermissionFilter.active], [
        PermissionStatus.active,
        PermissionStatus.scheduled,
      ]);
      expect(map[PermissionFilter.suspended], [PermissionStatus.suspended]);
      expect(map[PermissionFilter.ended], [
        PermissionStatus.expired,
        PermissionStatus.exhausted,
        PermissionStatus.cancelled,
      ]);
    });
  });
}
