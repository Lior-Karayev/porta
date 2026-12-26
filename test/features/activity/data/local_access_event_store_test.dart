import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/local/local_access_event_store.dart';
import 'package:porta/features/activity/data/local/local_notification_settings.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:porta/features/activity/domain/notification_settings_failure.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';

AppUser user(
  String id, {
  UserRole role = UserRole.resident,
  MembershipStatus status = MembershipStatus.approved,
}) => AppUser(
  id: id,
  fullName: id,
  email: '$id@porta.local',
  role: role,
  membershipStatus: status,
  communityId: 'community-demo',
);

PermissionView view(
  String id,
  String guest,
  PermissionStatus status,
  DateTime now,
) => PermissionView(
  permission: Permission(
    id: id,
    residentId: 'resident-a',
    communityId: 'community-demo',
    gateId: 'gate-main',
    guestName: guest,
    type: PermissionType.oneTime,
    validFrom: now,
    validUntil: now.add(const Duration(hours: 4)),
    maxOpenings: 2,
    usedOpenings: 0,
    storedStatus: PermissionStoredStatus.active,
    notifyOnEntry: true,
    createdVia: PermissionCreatedVia.form,
    createRequestId: 'request-$id',
    createdAt: now,
    updatedAt: now,
  ),
  status: status,
  remainingOpenings: 2,
  serverTime: now,
);

void main() {
  late FakeClock clock;
  late SharedPreferences storage;
  late AppUser? signedIn;
  late LocalAccessEventStore store;

  LocalAccessEventStore openStore() => LocalAccessEventStore(
    storage: storage,
    clock: clock,
    currentUser: () => signedIn,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await SharedPreferences.getInstance();
    clock = FakeClock();
    signedIn = user('resident-a');
    store = openStore();
  });

  test('AC-06.3 a new resident has no events', () async {
    expect(await store.listMine(), isEmpty);
  });

  test('a simulated entry with an active permission is a granted receipt '
      'with the guest, gate and time', () async {
    final event = await store.recordEntryAttempt(
      view('p1', 'Noa', PermissionStatus.active, clock.now()),
    );
    expect(event.kind, AccessEventKind.receipt);
    expect(event.result, AccessResult.granted);
    expect(event.reason, isNull);
    expect(event.guestNameSnapshot, 'Noa');
    expect(event.requestedGateId, 'gate-main');
    expect(event.permissionId, 'p1');
    expect(event.occurredAt, clock.now().toUtc());
    expect(event.remainingAfter, 1);
  });

  test(
    'AC-06.5 a cancelled permission is recorded as denied CANCELLED',
    () async {
      final event = await store.recordEntryAttempt(
        view('p1', 'Noa', PermissionStatus.cancelled, clock.now()),
      );
      expect(event.result, AccessResult.denied);
      expect(event.reason, AccessReason.cancelled);
    },
  );

  test('events are listed newest first and kept after a restart', () async {
    await store.recordEntryAttempt(
      view('p1', 'Noa', PermissionStatus.active, clock.now()),
    );
    clock.advance(const Duration(minutes: 5));
    await store.recordEntryAttempt(
      view('p2', 'Dan', PermissionStatus.cancelled, clock.now()),
    );

    final events = await openStore().listMine();
    expect([for (final e in events) e.guestNameSnapshot], ['Dan', 'Noa']);
    expect(events.first.reason, AccessReason.cancelled);
  });

  test('AC-06.4 listMine filters by permission and result', () async {
    final noa = view('p1', 'Noa', PermissionStatus.active, clock.now());
    final dan = view('p2', 'Dan', PermissionStatus.cancelled, clock.now());
    await store.recordEntryAttempt(noa);
    await store.recordEntryAttempt(dan);
    await store.recordEntryAttempt(noa);

    expect(await store.listMine(permissionId: 'p1'), hasLength(2));
    expect(await store.listMine(result: AccessResult.denied), hasLength(1));
    expect(
      await store.listMine(permissionId: 'p1', result: AccessResult.denied),
      isEmpty,
    );
  });

  test(
    'AC-06.8 forty quick attempts are one summary row with 30 attempts',
    () async {
      final event = await store.recordRateLimitBurst(
        view('p1', 'Noa', PermissionStatus.active, clock.now()),
      );
      expect(event.kind, AccessEventKind.rateLimitSummary);
      expect(event.reason, AccessReason.rateLimited);
      expect(event.attemptCount, 30);
      expect(await store.listMine(), hasLength(1));
    },
  );

  test('each resident sees only their own events', () async {
    await store.recordEntryAttempt(
      view('p1', 'Noa', PermissionStatus.active, clock.now()),
    );
    signedIn = user('resident-b');
    expect(await store.listMine(), isEmpty);
  });

  test('an administrator or a signed-out user cannot read a history', () async {
    signedIn = user('admin-1', role: UserRole.admin);
    await expectLater(
      store.listMine(),
      throwsA(isA<AccessEventsNotAllowedFailure>()),
    );
    signedIn = null;
    await expectLater(
      store.listMine(),
      throwsA(isA<AccessEventsNotAllowedFailure>()),
    );
  });

  group('LocalNotificationSettings (S-12)', () {
    late LocalNotificationSettings settings;

    setUp(() {
      settings = LocalNotificationSettings(
        storage: storage,
        currentUser: () => signedIn,
      );
    });

    test('entry notifications are on by default', () async {
      expect(await settings.allEntriesOn(), isTrue);
    });

    test('the switch is saved per resident', () async {
      await settings.setAllEntries(false);
      expect(await settings.allEntriesOn(), isFalse);
      signedIn = user('resident-b');
      expect(await settings.allEntriesOn(), isTrue);
    });

    test('without an approved membership there is no switch, as on the server '
        '(P-F05.4 rule 6, AC-06.71)', () async {
      final notAllowed = throwsA(isA<NotificationSettingsNotAllowedFailure>());
      for (final caller in [
        null,
        user('pending', status: MembershipStatus.pending),
        user('removed', status: MembershipStatus.removed),
      ]) {
        signedIn = caller;
        await expectLater(settings.allEntriesOn(), notAllowed);
        await expectLater(settings.setAllEntries(false), notAllowed);
      }
      expect(storage.getKeys(), isEmpty);
    });
  });
}
