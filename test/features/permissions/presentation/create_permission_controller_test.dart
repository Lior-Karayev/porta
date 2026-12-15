import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/permissions/domain/local_time.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_repository.dart';
import 'package:porta/features/permissions/domain/permission_validation.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';
import 'package:porta/features/permissions/presentation/create_permission_controller.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/pump_app.dart';

/// Records every create call; fails while [failWith] is set.
class RecordingRepository implements PermissionRepository {
  final requestIds = <String>[];
  final inputs = <NewOneTimePermission>[];
  final recurringInputs = <NewRecurringPermission>[];
  PermissionFailure? failWith;

  @override
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  }) async {
    requestIds.add(clientRequestId);
    inputs.add(input);
    if (failWith case final failure?) throw failure;
    final now = DateTime.utc(2026, 12, 15, 9);
    return PermissionView.at(
      Permission(
        id: 'perm-1',
        residentId: 'user-resident',
        communityId: 'community-demo',
        gateId: input.gateId,
        guestName: input.guestName.trim(),
        type: PermissionType.oneTime,
        validFrom: input.validFrom,
        validUntil: input.validUntil,
        maxOpenings: input.maxOpenings,
        usedOpenings: 0,
        storedStatus: PermissionStoredStatus.active,
        notifyOnEntry: input.notifyOnEntry,
        createdVia: input.createdVia,
        createRequestId: clientRequestId,
        createdAt: now,
        updatedAt: now,
      ),
      now,
    );
  }

  @override
  Future<PermissionView> createRecurringPermission({
    required NewRecurringPermission input,
    required String clientRequestId,
  }) async {
    requestIds.add(clientRequestId);
    recurringInputs.add(input);
    if (failWith case final failure?) throw failure;
    final now = DateTime.utc(2026, 12, 15, 9);
    return PermissionView.at(
      Permission(
        id: 'perm-2',
        residentId: 'user-resident',
        communityId: 'community-demo',
        gateId: input.gateId,
        guestName: input.guestName.trim(),
        type: PermissionType.recurring,
        validFrom: null,
        validUntil: null,
        schedule: input.schedule,
        maxOpenings: input.maxOpenings,
        usedOpenings: 0,
        storedStatus: PermissionStoredStatus.active,
        notifyOnEntry: input.notifyOnEntry,
        createdVia: input.createdVia,
        createRequestId: clientRequestId,
        createdAt: now,
        updatedAt: now,
      ),
      now,
      location: locationFor('Asia/Jerusalem'),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late RecordingRepository repository;
  late CreatePermissionController controller;
  var ids = 0;

  Future<void> open() async {
    controller = CreatePermissionController(
      repository: repository,
      gates: const LocalGateRepository(seed: draftTestSeed),
      community: const LocalCommunityContext(seed: draftTestSeed),
      // Tue 15 Dec 2026, 09:00Z = 11:00 in Jerusalem.
      clock: FakeClock(),
      newRequestId: () => 'req-${++ids}',
    );
    addTearDown(controller.dispose);
    while (controller.isLoading) {
      await pumpEventQueue();
    }
  }

  /// Fills in a valid form: 16 Dec 10:00–14:00 local.
  void fill() {
    controller
      ..setGuestName('Noa')
      ..setStartDate(DateTime.utc(2026, 12, 16))
      ..setStartTime(10, 0)
      ..setEndDate(DateTime.utc(2026, 12, 16))
      ..setEndTime(14, 0);
  }

  setUp(() async {
    ids = 0;
    repository = RecordingRepository();
    await open();
  });

  test('the single active gate is pre-selected; the limit starts at 2', () {
    expect(controller.gateId, 'gate-main');
    expect(controller.openingsText, '2');
    expect(controller.localNow, DateTime.utc(2026, 12, 15, 11));
  });

  test('AC-01.3 required errors appear only after the first save', () async {
    expect(controller.errorFor(PermissionField.guestName), isNull);
    expect(controller.canSave, isTrue);
    expect(await controller.save(), isNull);
    expect(
      controller.errorFor(PermissionField.guestName),
      PermissionFieldErrorCode.required,
    );
    expect(repository.requestIds, isEmpty);
  });

  test(
    'wall-clock times are converted in the community zone (FD-02.06)',
    () async {
      fill();
      final view = await controller.save();
      expect(view, isNotNull);
      // Jerusalem is UTC+2 in December.
      expect(repository.inputs.single.validFrom, DateTime.utc(2026, 12, 16, 8));
      expect(
        repository.inputs.single.validUntil,
        DateTime.utc(2026, 12, 16, 12),
      );
    },
  );

  test('AC-01.7 more than 168 hours is shown at once and blocks Save', () {
    fill();
    controller
      ..setEndDate(DateTime.utc(2026, 12, 23))
      ..setEndTime(10, 1);
    expect(
      controller.errorFor(PermissionField.validUntil),
      PermissionFieldErrorCode.windowTooLong,
    );
    expect(controller.canSave, isFalse);
  });

  test('AC-01.4 a retry after a failure sends the same request ID', () async {
    fill();
    repository.failWith = const PermissionUnavailableFailure();
    expect(await controller.save(), isNull);
    expect(controller.failure, isA<PermissionUnavailableFailure>());
    expect(controller.guestName, 'Noa');

    repository.failWith = null;
    expect(await controller.save(), isNotNull);
    expect(repository.requestIds, ['req-1', 'req-1']);
  });

  test('editing after a failure makes it a new request (FD-02.16)', () async {
    fill();
    repository.failWith = const PermissionUnavailableFailure();
    await controller.save();
    controller.setGuestName('Dan');
    expect(controller.failure, isNull);

    repository.failWith = null;
    await controller.save();
    expect(repository.requestIds, ['req-1', 'req-2']);
  });

  test('server field errors are shown under the field', () async {
    fill();
    repository.failWith = const PermissionValidationFailure([
      PermissionFieldError(
        PermissionField.gate,
        PermissionFieldErrorCode.gateInactive,
      ),
    ]);
    await controller.save();
    expect(
      controller.errorFor(PermissionField.gate),
      PermissionFieldErrorCode.gateInactive,
    );
  });

  group('recurring (FR-07)', () {
    void fillRecurring() {
      controller
        ..setType(PermissionType.recurring)
        ..setGuestName('Cleaner')
        ..setStartDate(DateTime.utc(2026, 12, 1))
        ..setEndDate(DateTime.utc(2027, 3, 31))
        ..toggleDay(DateTime.tuesday)
        ..setStartTime(8, 0)
        ..setEndTime(12, 0);
    }

    test('the default limit follows the type unless it was edited', () {
      controller.setType(PermissionType.recurring);
      expect(controller.openingsText, '20');
      controller.setType(PermissionType.oneTime);
      expect(controller.openingsText, '2');
      controller
        ..setOpeningsText('5')
        ..setType(PermissionType.recurring);
      expect(controller.openingsText, '5');
    });

    test('saves local dates and times, not instants (FD-02.07)', () async {
      fillRecurring();
      controller
        ..setEndOfDay(true)
        ..setNotifyOnEntry(false);
      expect(await controller.save(), isNotNull);
      final input = repository.recurringInputs.single;
      expect(input.schedule.firstDate, DateTime.utc(2026, 12, 1));
      expect(input.schedule.lastDate, DateTime.utc(2027, 3, 31));
      expect(input.schedule.daysOfWeek, [DateTime.tuesday]);
      expect(input.schedule.startMinute, 8 * 60);
      expect(input.schedule.endMinute, 24 * 60);
      expect(input.maxOpenings, 20);
      expect(input.notifyOnEntry, isFalse);
    });

    test(
      'AC-02.3 an overnight window shows at once; no day after Save',
      () async {
        fillRecurring();
        controller
          ..setStartTime(22, 0)
          ..setEndTime(2, 0);
        expect(
          controller.errorFor(PermissionField.endTime),
          PermissionFieldErrorCode.windowCrossesMidnight,
        );
        controller
          ..setEndTime(23, 0)
          ..toggleDay(DateTime.tuesday);
        expect(controller.errorFor(PermissionField.daysOfWeek), isNull);
        await controller.save();
        expect(
          controller.errorFor(PermissionField.daysOfWeek),
          PermissionFieldErrorCode.required,
        );
        expect(repository.recurringInputs, isEmpty);
      },
    );

    test('AC-02.7 a range that has ended shows at once', () {
      fillRecurring();
      controller.setEndDate(DateTime.utc(2026, 12, 8));
      expect(
        controller.errorFor(PermissionField.endDate),
        PermissionFieldErrorCode.rangeEnded,
      );
      expect(controller.canSave, isFalse);
    });
  });
}
