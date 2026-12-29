import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/local_seed/local_seed.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:porta/features/permissions/data/local/local_permission_repository.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_validation.dart';
import 'package:porta/features/permissions/domain/recurring_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';

const seed = LocalSeed(
  community: SeedCommunity(
    id: 'community-demo',
    name: 'Demo community',
    timeZone: 'Asia/Jerusalem',
  ),
  gates: [
    Gate(
      id: 'gate-main',
      communityId: 'community-demo',
      name: 'Main',
      isActive: true,
    ),
    Gate(
      id: 'gate-north',
      communityId: 'community-demo',
      name: 'North',
      isActive: false,
    ),
    Gate(
      id: 'gate-elsewhere',
      communityId: 'community-other',
      name: 'Elsewhere',
      isActive: true,
    ),
  ],
  users: [],
);

AppUser user(
  String id, {
  UserRole role = UserRole.resident,
  MembershipStatus status = MembershipStatus.approved,
  String? communityId = 'community-demo',
}) => AppUser(
  id: id,
  fullName: id,
  email: '$id@porta.local',
  role: role,
  membershipStatus: status,
  communityId: communityId,
);

void main() {
  late FakeClock clock;
  late SharedPreferences storage;
  late AppUser? signedIn;
  late LocalPermissionRepository repository;
  var ids = 0;

  // Clock: Tue 15 Dec 2026, 09:00Z (11:00 in Jerusalem).
  NewOneTimePermission input({
    String guestName = 'Noa',
    String gateId = 'gate-main',
    Duration startIn = const Duration(hours: 1),
    Duration length = const Duration(hours: 4),
    int maxOpenings = 2,
  }) {
    final start = clock.now().add(startIn);
    return NewOneTimePermission(
      guestName: guestName,
      gateId: gateId,
      validFrom: start,
      validUntil: start.add(length),
      maxOpenings: maxOpenings,
    );
  }

  LocalPermissionRepository open() => LocalPermissionRepository(
    storage: storage,
    clock: clock,
    currentUser: () => signedIn,
    gates: const LocalGateRepository(seed: seed),
    community: const LocalCommunityContext(seed: seed),
    newId: () => 'perm-${++ids}',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime.utc(2026, 12, 15, 9));
    signedIn = user('user-a');
    ids = 0;
    repository = open();
  });

  group('create (FR-06, FD-02.07)', () {
    test(
      'AC-01.1 a valid permission is saved as SCHEDULED, 2 of 2 left',
      () async {
        final view = await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'req-1',
        );
        expect(view.status, PermissionStatus.scheduled);
        expect(view.remainingOpenings, 2);
        expect(view.permission.usedOpenings, 0);
        expect(view.permission.storedStatus, PermissionStoredStatus.active);
        expect(view.permission.residentId, 'user-a');
        expect(view.permission.communityId, 'community-demo');
        expect(view.permission.notifyOnEntry, isTrue);
        expect(await repository.listMyPermissions(), hasLength(1));
      },
    );

    test('a start that has passed gives ACTIVE', () async {
      final view = await repository.createOneTimePermission(
        input: input(startIn: const Duration(hours: -1)),
        clientRequestId: 'req-1',
      );
      expect(view.status, PermissionStatus.active);
    });

    test('the guest name is stored trimmed', () async {
      final view = await repository.createOneTimePermission(
        input: input(guestName: '  Noa  '),
        clientRequestId: 'req-1',
      );
      expect(view.permission.guestName, 'Noa');
    });

    test('invalid input → permission-invalid, nothing saved', () async {
      await expectLater(
        repository.createOneTimePermission(
          input: input(length: const Duration(days: 8)),
          clientRequestId: 'req-1',
        ),
        throwsA(
          isA<PermissionValidationFailure>()
              .having((f) => f.code, 'code', 'permission-invalid')
              .having(
                (f) => f.errors.map((e) => e.code),
                'codes',
                contains(PermissionFieldErrorCode.windowTooLong),
              ),
        ),
      );
      expect(await repository.listMyPermissions(), isEmpty);
    });

    test(
      'AC-01.24 a crafted gate is rejected: unknown, inactive, other community',
      () async {
        for (final gateId in ['gate-unknown', 'gate-north', 'gate-elsewhere']) {
          await expectLater(
            repository.createOneTimePermission(
              input: input(gateId: gateId),
              clientRequestId: 'req-$gateId',
            ),
            throwsA(isA<PermissionValidationFailure>()),
            reason: gateId,
          );
        }
        expect(await repository.listMyPermissions(), isEmpty);
      },
    );

    test(
      'permissions survive a restart (a new repository on the same storage)',
      () async {
        await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'req-1',
        );
        expect(await open().listMyPermissions(), hasLength(1));
      },
    );
  });

  group('idempotency (FD-02.16)', () {
    test('AC-01.5 the same request ID and input → the first result', () async {
      final first = await repository.createOneTimePermission(
        input: input(),
        clientRequestId: 'req-1',
      );
      final again = await repository.createOneTimePermission(
        input: input(),
        clientRequestId: 'req-1',
      );
      expect(again.id, first.id);
      expect(await repository.listMyPermissions(), hasLength(1));
    });

    test(
      'AC-01.22 the same request ID with other input → request-reused',
      () async {
        await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'req-1',
        );
        await expectLater(
          repository.createOneTimePermission(
            input: input(guestName: 'Dan'),
            clientRequestId: 'req-1',
          ),
          throwsA(
            isA<PermissionRequestReusedFailure>().having(
              (f) => f.code,
              'code',
              'permission-request-reused',
            ),
          ),
        );
        expect(await repository.listMyPermissions(), hasLength(1));
      },
    );

    test(
      'AC-01.23 two residents with the same request ID → two permissions',
      () async {
        await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'shared',
        );
        signedIn = user('user-b');
        await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'shared',
        );
        expect(await repository.listMyPermissions(), hasLength(1));
        signedIn = user('user-a');
        expect(await repository.listMyPermissions(), hasLength(1));
      },
    );

    test(
      'AC-01.25 two concurrent creates with one request ID → one permission',
      () async {
        final results = await Future.wait([
          repository.createOneTimePermission(
            input: input(),
            clientRequestId: 'req-1',
          ),
          repository.createOneTimePermission(
            input: input(),
            clientRequestId: 'req-1',
          ),
        ]);
        expect(results[0].id, results[1].id);
        expect(await repository.listMyPermissions(), hasLength(1));
      },
    );

    test(
      'a retry after the end has passed still returns the saved one',
      () async {
        final first = await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'req-1',
        );
        clock.advance(const Duration(days: 2));
        final again = await repository.createOneTimePermission(
          input: input(
            startIn: const Duration(days: -2) + const Duration(hours: 1),
          ),
          clientRequestId: 'req-1',
        );
        expect(again.id, first.id);
      },
    );
  });

  group('who may act (FD-02.01)', () {
    test(
      'AC-01.12 admins and non-approved members get not-allowed everywhere',
      () async {
        final created = await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'req-1',
        );
        final recurring = NewRecurringPermission(
          guestName: 'Cleaner',
          gateId: 'gate-main',
          schedule: RecurringSchedule(
            firstDate: DateTime.utc(2026, 12, 1),
            lastDate: DateTime.utc(2027, 3, 31),
            daysOfWeek: const [DateTime.tuesday],
            startMinute: 8 * 60,
            endMinute: 12 * 60,
          ),
        );
        final refused = [
          user('user-a', role: UserRole.admin),
          user('user-a', status: MembershipStatus.none),
          user('user-a', status: MembershipStatus.pending),
          user('user-a', status: MembershipStatus.rejected),
          user('user-a', status: MembershipStatus.removed),
          user('user-a', communityId: null),
          null,
        ];
        for (final caller in refused) {
          signedIn = caller;
          final calls = <Future<Object?> Function()>[
            () => repository.createOneTimePermission(
              input: input(),
              clientRequestId: 'req-2',
            ),
            () => repository.createRecurringPermission(
              input: recurring,
              clientRequestId: 'req-3',
            ),
            repository.listMyPermissions,
            () => repository.getPermission(created.id),
            () => repository.suspendPermission(created.id),
            () => repository.resumePermission(created.id),
            () => repository.cancelPermission(created.id),
            () => repository.setNotifyOnEntry(created.id, false),
          ];
          for (final call in calls) {
            await expectLater(
              call(),
              throwsA(
                isA<PermissionNotAllowedFailure>().having(
                  (f) => f.code,
                  'code',
                  'permission-not-allowed',
                ),
              ),
              reason: '$caller',
            );
          }
        }
        signedIn = user('user-a');
        final after = await repository.getPermission(created.id);
        expect(after.permission.storedStatus, PermissionStoredStatus.active);
        expect(after.permission.notifyOnEntry, isTrue);
        expect(await repository.listMyPermissions(), hasLength(1));
      },
    );

    test(
      'AC-01.13 another resident\'s ID behaves like an unknown ID',
      () async {
        final mine = await repository.createOneTimePermission(
          input: input(),
          clientRequestId: 'req-1',
        );
        signedIn = user('user-b');
        for (final id in [mine.id, 'does-not-exist']) {
          for (final call in <Future<Object?> Function()>[
            () => repository.getPermission(id),
            () => repository.suspendPermission(id),
            () => repository.resumePermission(id),
            () => repository.cancelPermission(id),
          ]) {
            await expectLater(
              call(),
              throwsA(
                isA<PermissionNotFoundFailure>().having(
                  (f) => f.code,
                  'code',
                  'permission-not-found',
                ),
              ),
            );
          }
        }
        signedIn = user('user-a');
        expect(
          (await repository.getPermission(mine.id)).permission.storedStatus,
          PermissionStoredStatus.active,
        );
      },
    );
  });

  group('lifecycle (FR-10, FR-11, FD-02.10)', () {
    Future<String> create({
      Duration startIn = const Duration(hours: 1),
    }) async => (await repository.createOneTimePermission(
      input: input(startIn: startIn),
      clientRequestId: 'req-${++ids}',
    )).id;

    test(
      'AC-03.1 suspend then resume an ACTIVE permission; nothing reset',
      () async {
        final id = await create(startIn: const Duration(hours: -1));
        final suspended = await repository.suspendPermission(id);
        expect(suspended.status, PermissionStatus.suspended);
        expect(suspended.nextWindowStart, isNull);
        final resumed = await repository.resumePermission(id);
        expect(resumed.status, PermissionStatus.active);
        expect(resumed.permission.usedOpenings, 0);
        expect(resumed.permission.validFrom, suspended.permission.validFrom);
        expect(resumed.permission.validUntil, suspended.permission.validUntil);
      },
    );

    test(
      'AC-03.3 SCHEDULED → suspend → resume before the start → SCHEDULED',
      () async {
        final id = await create();
        expect(
          (await repository.suspendPermission(id)).status,
          PermissionStatus.suspended,
        );
        expect(
          (await repository.resumePermission(id)).status,
          PermissionStatus.scheduled,
        );
      },
    );

    test('AC-03.4 resume after the end → EXPIRED', () async {
      final id = await create();
      await repository.suspendPermission(id);
      clock.advance(const Duration(days: 1));
      expect(
        (await repository.resumePermission(id)).status,
        PermissionStatus.expired,
      );
    });

    test('AC-03.5 suspend on EXPIRED or CANCELLED, resume on CANCELLED → '
        'invalid transition, nothing changes', () async {
      final expired = await create();
      clock.advance(const Duration(days: 1));
      await expectLater(
        repository.suspendPermission(expired),
        throwsA(isA<PermissionInvalidTransitionFailure>()),
      );
      expect(
        (await repository.getPermission(expired)).status,
        PermissionStatus.expired,
      );

      final cancelled = await create();
      await repository.cancelPermission(cancelled);
      for (final call in [
        repository.suspendPermission,
        repository.resumePermission,
      ]) {
        await expectLater(
          call(cancelled),
          throwsA(
            isA<PermissionInvalidTransitionFailure>().having(
              (f) => f.code,
              'code',
              'permission-invalid-transition',
            ),
          ),
        );
      }
      expect(
        (await repository.getPermission(cancelled)).status,
        PermissionStatus.cancelled,
      );
    });

    test(
      'AC-03.6 suspend on SUSPENDED or resume on ACTIVE → success, no change',
      () async {
        final id = await create();
        final first = await repository.suspendPermission(id);
        clock.advance(const Duration(minutes: 5));
        final again = await repository.suspendPermission(id);
        expect(again.permission.updatedAt, first.permission.updatedAt);

        await repository.resumePermission(id);
        final active = await repository.getPermission(id);
        clock.advance(const Duration(minutes: 5));
        final resumedAgain = await repository.resumePermission(id);
        expect(resumedAgain.permission.updatedAt, active.permission.updatedAt);
      },
    );

    test(
      'AC-04.2 cancel from any status; a repeated cancel changes nothing',
      () async {
        final id = await create();
        await repository.suspendPermission(id);
        final cancelled = await repository.cancelPermission(id);
        expect(cancelled.status, PermissionStatus.cancelled);
        clock.advance(const Duration(minutes: 5));
        final again = await repository.cancelPermission(id);
        expect(again.status, PermissionStatus.cancelled);
        expect(again.permission.updatedAt, cancelled.permission.updatedAt);
      },
    );

    test(
      'AC-03.10 a suspend and a cancel at the same moment → CANCELLED',
      () async {
        final id = await create();
        final results = await Future.wait([
          repository.suspendPermission(id),
          repository.cancelPermission(id),
        ]);
        expect(results.last.status, PermissionStatus.cancelled);
        expect(
          (await repository.getPermission(id)).status,
          PermissionStatus.cancelled,
        );
      },
    );
  });

  group('list (FR-14, FD-02.12)', () {
    test('newest first; equal createdAt ordered by id, descending', () async {
      final a = await repository.createOneTimePermission(
        input: input(guestName: 'A'),
        clientRequestId: 'r-a',
      );
      final b = await repository.createOneTimePermission(
        input: input(guestName: 'B'),
        clientRequestId: 'r-b',
      );
      clock.advance(const Duration(minutes: 1));
      final c = await repository.createOneTimePermission(
        input: input(guestName: 'C'),
        clientRequestId: 'r-c',
      );
      final list = await repository.listMyPermissions();
      // c is newest; a and b share createdAt, so the larger id comes first.
      expect([for (final v in list) v.id], [c.id, b.id, a.id]);
    });

    test('an unreadable record is skipped, the rest still load', () async {
      await repository.createOneTimePermission(
        input: input(),
        clientRequestId: 'req-1',
      );
      final key = 'porta.permissions.user-a';
      final text = storage.getString(key)!;
      await storage.setString(
        key,
        text.replaceFirst('[', '[{"schemaVersion": 99}, "junk", '),
      );
      expect(await open().listMyPermissions(), hasLength(1));
    });

    test('damaged storage gives an empty list, not a crash', () async {
      await storage.setString('porta.permissions.user-a', '{not json');
      expect(await open().listMyPermissions(), isEmpty);
    });
  });

  group('recurring (FR-07)', () {
    // Tuesdays 08:00–12:00 local, 1 Dec 2026 – 31 Mar 2027.
    NewRecurringPermission cleaner({
      int maxOpenings = 40,
      bool notify = true,
    }) => NewRecurringPermission(
      guestName: 'Cleaner',
      gateId: 'gate-main',
      schedule: RecurringSchedule(
        firstDate: DateTime.utc(2026, 12, 1),
        lastDate: DateTime.utc(2027, 3, 31),
        daysOfWeek: const [DateTime.tuesday],
        startMinute: 8 * 60,
        endMinute: 12 * 60,
      ),
      maxOpenings: maxOpenings,
      notifyOnEntry: notify,
    );

    test(
      'saved with its schedule; next window from the community clock',
      () async {
        // Tue 15 Dec 2026, 11:00 local: inside today's window.
        final view = await repository.createRecurringPermission(
          input: cleaner(),
          clientRequestId: 'req-1',
        );
        expect(view.permission.type, PermissionType.recurring);
        expect(view.status, PermissionStatus.active);
        expect(view.remainingOpenings, 40);
        expect(view.nextWindowStart, DateTime.utc(2026, 12, 15, 6));
        expect(view.nextWindowEnd, DateTime.utc(2026, 12, 15, 10));

        final reloaded = (await open().listMyPermissions()).single;
        expect(
          reloaded.permission.schedule!.canonical,
          view.permission.schedule!.canonical,
        );
        expect(reloaded.nextWindowStart, view.nextWindowStart);
      },
    );

    test(
      'idempotent like one-time; another payload → request-reused',
      () async {
        final first = await repository.createRecurringPermission(
          input: cleaner(),
          clientRequestId: 'req-1',
        );
        final again = await repository.createRecurringPermission(
          input: cleaner(),
          clientRequestId: 'req-1',
        );
        expect(again.id, first.id);
        await expectLater(
          repository.createRecurringPermission(
            input: cleaner(maxOpenings: 41),
            clientRequestId: 'req-1',
          ),
          throwsA(isA<PermissionRequestReusedFailure>()),
        );
        // A one-time input with the same ID is a different payload too.
        await expectLater(
          repository.createOneTimePermission(
            input: input(),
            clientRequestId: 'req-1',
          ),
          throwsA(isA<PermissionRequestReusedFailure>()),
        );
      },
    );

    test('invalid input → permission-invalid, nothing saved', () async {
      await expectLater(
        repository.createRecurringPermission(
          input: cleaner(maxOpenings: 501),
          clientRequestId: 'req-1',
        ),
        throwsA(isA<PermissionValidationFailure>()),
      );
      expect(await repository.listMyPermissions(), isEmpty);
    });

    test('suspend, resume and cancel work the same way', () async {
      final id = (await repository.createRecurringPermission(
        input: cleaner(),
        clientRequestId: 'req-1',
      )).id;
      expect(
        (await repository.suspendPermission(id)).status,
        PermissionStatus.suspended,
      );
      expect(
        (await repository.resumePermission(id)).status,
        PermissionStatus.active,
      );
      expect(
        (await repository.cancelPermission(id)).status,
        PermissionStatus.cancelled,
      );
    });
  });

  group('notify on entry (FR-29, AC-F02.1–3)', () {
    test('AC-F02.1 on by default, off when the resident chose so', () async {
      final on = await repository.createOneTimePermission(
        input: input(),
        clientRequestId: 'req-1',
      );
      expect(on.permission.notifyOnEntry, isTrue);
      final off = await repository.createOneTimePermission(
        input: NewOneTimePermission(
          guestName: 'Dan',
          gateId: 'gate-main',
          validFrom: clock.now(),
          validUntil: clock.now().add(const Duration(hours: 2)),
          notifyOnEntry: false,
        ),
        clientRequestId: 'req-2',
      );
      expect(off.permission.notifyOnEntry, isFalse);
    });

    test('AC-F02.2 turning it off persists; nothing else changes', () async {
      final created = await repository.createOneTimePermission(
        input: input(),
        clientRequestId: 'req-1',
      );
      final off = await repository.setNotifyOnEntry(created.id, false);
      expect(off.permission.notifyOnEntry, isFalse);
      expect(off.status, created.status);
      expect(off.permission.validUntil, created.permission.validUntil);
      final reloaded = await open().getPermission(created.id);
      expect(reloaded.permission.notifyOnEntry, isFalse);
      // The same value again: success, no change.
      clock.advance(const Duration(minutes: 1));
      final again = await repository.setNotifyOnEntry(created.id, false);
      expect(again.permission.updatedAt, off.permission.updatedAt);
    });

    test('AC-F02.3 cancelled → invalid transition; another resident\'s ID → '
        'not found', () async {
      final created = await repository.createOneTimePermission(
        input: input(),
        clientRequestId: 'req-1',
      );
      await repository.cancelPermission(created.id);
      await expectLater(
        repository.setNotifyOnEntry(created.id, false),
        throwsA(isA<PermissionInvalidTransitionFailure>()),
      );
      signedIn = user('user-b');
      await expectLater(
        repository.setNotifyOnEntry(created.id, false),
        throwsA(isA<PermissionNotFoundFailure>()),
      );
    });
  });
}
