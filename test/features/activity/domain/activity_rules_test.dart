import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/local/demo_gate_decision.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/activity_rules.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';

final DateTime now = DateTime.utc(2026, 12, 15, 9);

AccessEvent event(
  String id, {
  required int minute,
  String permissionId = 'p1',
  AccessResult result = AccessResult.granted,
  AccessEventKind kind = AccessEventKind.receipt,
}) => AccessEvent(
  id: id,
  kind: kind,
  occurredAt: now.add(Duration(minutes: minute)),
  channel: AccessChannel.web,
  result: result,
  reason: result == AccessResult.denied ? AccessReason.cancelled : null,
  permissionId: permissionId,
);

PermissionView viewWith(
  PermissionStatus status, {
  PermissionType type = PermissionType.oneTime,
  DateTime? nextWindowStart,
}) => PermissionView(
  permission: Permission(
    id: 'p1',
    residentId: 'user-resident',
    communityId: 'community-demo',
    gateId: 'gate-main',
    guestName: 'Noa',
    type: type,
    validFrom: now,
    validUntil: now.add(const Duration(hours: 4)),
    maxOpenings: 2,
    usedOpenings: 0,
    storedStatus: PermissionStoredStatus.active,
    notifyOnEntry: true,
    createdVia: PermissionCreatedVia.form,
    createRequestId: 'request-1',
    createdAt: now,
    updatedAt: now,
  ),
  status: status,
  remainingOpenings: 2,
  serverTime: now,
  nextWindowStart: nextWindowStart,
);

void main() {
  group('filterAccessEvents (FR-27, AC-06.4)', () {
    final events = [
      event('a', minute: 1),
      event('b', minute: 3, permissionId: 'p2', result: AccessResult.denied),
      event('c', minute: 2, result: AccessResult.denied),
      event('d', minute: 4, permissionId: 'p2'),
    ];

    List<String> ids(List<AccessEvent> list) => [for (final e in list) e.id];

    test('newest first', () {
      expect(ids(filterAccessEvents(events)), ['d', 'b', 'c', 'a']);
    });

    test('only one permission', () {
      expect(ids(filterAccessEvents(events, permissionId: 'p1')), ['c', 'a']);
    });

    test('only denied', () {
      expect(ids(filterAccessEvents(events, result: AccessResult.denied)), [
        'b',
        'c',
      ]);
    });

    test('one permission and denied together', () {
      expect(
        ids(
          filterAccessEvents(
            events,
            permissionId: 'p1',
            result: AccessResult.denied,
          ),
        ),
        ['c'],
      );
    });

    test('two events at the same instant keep a stable order', () {
      final same = [event('x', minute: 5), event('y', minute: 5)];
      expect(ids(filterAccessEvents(same)), ['y', 'x']);
      expect(ids(filterAccessEvents(same.reversed)), ['y', 'x']);
    });
  });

  group('shouldNotifyEntry (FR-29, AC-06.11)', () {
    final granted = event('g', minute: 1);

    test('a granted entry with both switches on is notified', () {
      expect(
        shouldNotifyEntry(
          event: granted,
          allEntriesOn: true,
          permissionNotifyOn: true,
        ),
        isTrue,
      );
    });

    test('the global switch off overrides the permission toggle', () {
      expect(
        shouldNotifyEntry(
          event: granted,
          allEntriesOn: false,
          permissionNotifyOn: true,
        ),
        isFalse,
      );
    });

    test('the permission toggle off: no notification', () {
      expect(
        shouldNotifyEntry(
          event: granted,
          allEntriesOn: true,
          permissionNotifyOn: false,
        ),
        isFalse,
      );
    });

    test('a denial or a rate-limit summary is never notified', () {
      for (final e in [
        event('d', minute: 1, result: AccessResult.denied),
        event(
          's',
          minute: 1,
          result: AccessResult.denied,
          kind: AccessEventKind.rateLimitSummary,
        ),
      ]) {
        expect(
          shouldNotifyEntry(
            event: e,
            allEntriesOn: true,
            permissionNotifyOn: true,
          ),
          isFalse,
        );
      }
    });
  });

  group('demoGateDecision (local demo stand-in for P-F04)', () {
    test('an active one-time permission is granted', () {
      final decision = demoGateDecision(viewWith(PermissionStatus.active));
      expect(decision.result, AccessResult.granted);
      expect(decision.reason, isNull);
    });

    test('AC-06.5 a cancelled permission is denied with CANCELLED', () {
      final decision = demoGateDecision(viewWith(PermissionStatus.cancelled));
      expect(decision.result, AccessResult.denied);
      expect(decision.reason, AccessReason.cancelled);
      expect(decision.reason!.code, 'CANCELLED');
    });

    test('each status that cannot open gets its reason code', () {
      final expected = {
        PermissionStatus.scheduled: AccessReason.notStarted,
        PermissionStatus.suspended: AccessReason.suspended,
        PermissionStatus.expired: AccessReason.expired,
        PermissionStatus.exhausted: AccessReason.exhausted,
      };
      expected.forEach((status, reason) {
        final decision = demoGateDecision(viewWith(status));
        expect(decision.result, AccessResult.denied, reason: '$status');
        expect(decision.reason, reason, reason: '$status');
      });
    });

    test('a recurring permission between windows is OUTSIDE_HOURS', () {
      final decision = demoGateDecision(
        viewWith(
          PermissionStatus.active,
          type: PermissionType.recurring,
          nextWindowStart: now.add(const Duration(hours: 2)),
        ),
      );
      expect(decision.result, AccessResult.denied);
      expect(decision.reason, AccessReason.outsideHours);
    });

    test('a recurring permission inside its window is granted', () {
      final decision = demoGateDecision(
        viewWith(
          PermissionStatus.active,
          type: PermissionType.recurring,
          nextWindowStart: now.subtract(const Duration(minutes: 5)),
        ),
      );
      expect(decision.result, AccessResult.granted);
    });
  });

  test('reason codes round-trip and unknown codes give null', () {
    for (final reason in AccessReason.values) {
      expect(AccessReason.fromCode(reason.code), reason);
    }
    expect(AccessReason.fromCode('NOT_A_CODE'), isNull);
    expect(AccessReason.fromCode(null), isNull);
  });
}
