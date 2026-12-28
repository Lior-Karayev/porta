import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_repository.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_repository.dart';
import 'package:porta/features/permissions/domain/permission_validation.dart';
import 'package:porta/features/permissions/presentation/create_permission_controller.dart';
import 'package:porta/features/permissions/presentation/permission_details_screen.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_server_permissions.dart';
import '../../../helpers/pump_app.dart';

/// A one-time draft for Wed 16 Dec 2026, 10:00–14:00 (community time).
Draft oneTimeDraft({String? gateName = 'Main', String? guestName = 'Noa'}) =>
    Draft(
      type: DraftPermissionType.oneTime,
      guestName: guestName,
      gateName: gateName,
      validFrom: DateTime(2026, 12, 16, 10),
      validUntil: DateTime(2026, 12, 16, 14),
      maxOpenings: 2,
    );

PermissionDraft saved(
  Draft draft, {
  String id = 'draft-1',
  DraftSource source = DraftSource.localEngine,
}) => PermissionDraft(
  id: id,
  ownerUserId: residentId,
  source: source,
  draft: draft,
  createdAt: DateTime.utc(2026, 12, 15, 8),
  updatedAt: DateTime.utc(2026, 12, 15, 8),
);

/// A draft repository whose delete fails.
class UndeletableDrafts implements DraftRepository {
  UndeletableDrafts(this._inner);

  final DraftRepository _inner;

  @override
  Future<PermissionDraft?> get({
    required String id,
    required String ownerUserId,
  }) => _inner.get(id: id, ownerUserId: ownerUserId);

  @override
  Future<void> delete({required String id, required String ownerUserId}) =>
      Future.error(const DraftStorageFailure());

  @override
  Future<DraftList> list({required String ownerUserId}) =>
      _inner.list(ownerUserId: ownerUserId);

  @override
  Future<PermissionDraft> save(PermissionDraft draft) => _inner.save(draft);
}

void main() {
  late FakeClock clock;

  setUp(() => clock = FakeClock());

  Future<AppDependencies> withDraft(
    PermissionDraft draft, {
    bool withPermissions = true,
  }) async {
    final deps = await buildDependencies(
      signedIn: true,
      withPermissions: withPermissions,
      clock: clock,
    );
    await deps.draftRepository.save(draft);
    return deps;
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('AC-01.15 a complete draft becomes one permission, the draft '
      'is deleted and S-04 opens', (tester) async {
    final deps = await withDraft(saved(oneTimeDraft()));
    await pumpAppWith(tester, deps, initialLocation: '/drafts/edit?id=draft-1');

    await reveal(tester, find.byKey(const Key('convertDraft')));
    await tester.tap(find.byKey(const Key('convertDraft')));
    await tester.pumpAndSettle();

    // S-03, filled from the draft.
    expect(find.text('New permission'), findsOneWidget);
    expect(find.text('Noa'), findsOneWidget);
    expect(find.text('Main'), findsOneWidget);
    await reveal(tester, find.byKey(const Key('savePermission')));
    await tester.tap(find.byKey(const Key('savePermission')));
    await tester.pumpAndSettle();

    expect(find.byType(PermissionDetailsScreen), findsOneWidget);
    final permissions = await deps.permissionRepository!.listMyPermissions();
    expect(permissions, hasLength(1));
    final permission = permissions.single.permission;
    expect(permission.createdVia, PermissionCreatedVia.aiDraft);
    expect(permission.createRequestId, 'draft-1');
    // 10:00 local in December is 08:00Z.
    expect(permission.validFrom, DateTime.utc(2026, 12, 16, 8));
    expect(
      await deps.draftRepository.get(id: 'draft-1', ownerUserId: residentId),
      isNull,
    );
  });

  testWidgets('AC-01.16 an unmatched gate is "please choose" and blocks Save', (
    tester,
  ) async {
    final deps = await withDraft(saved(oneTimeDraft(gateName: 'Main gate')));
    await pumpAppWith(
      tester,
      deps,
      initialLocation: '/permissions/new?draftId=draft-1',
    );
    expect(find.text('Please choose'), findsOneWidget);
    await reveal(tester, find.byKey(const Key('savePermission')));
    final save = tester.widget<FilledButton>(
      find.byKey(const Key('savePermission')),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('AC-01.17 a draft converted before returns the same permission', (
    tester,
  ) async {
    final deps = await withDraft(saved(oneTimeDraft()));
    // The first conversion saved the permission but could not delete the
    // draft.
    await deps.permissionRepository!.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: 'Noa',
        gateId: 'gate-main',
        validFrom: DateTime.utc(2026, 12, 16, 8),
        validUntil: DateTime.utc(2026, 12, 16, 12),
        createdVia: PermissionCreatedVia.aiDraft,
      ),
      clientRequestId: 'draft-1',
    );
    await pumpAppWith(
      tester,
      deps,
      initialLocation: '/permissions/new?draftId=draft-1',
    );
    await reveal(tester, find.byKey(const Key('savePermission')));
    await tester.tap(find.byKey(const Key('savePermission')));
    await tester.pumpAndSettle();

    expect(
      find.text('This draft was already turned into a permission.'),
      findsOneWidget,
    );
    expect(find.byType(PermissionDetailsScreen), findsOneWidget);
    expect(await deps.permissionRepository!.listMyPermissions(), hasLength(1));
    expect(
      await deps.draftRepository.get(id: 'draft-1', ownerUserId: residentId),
      isNull,
    );
  });

  testWidgets('AC-01.18 an incomplete draft has no "Create permission"', (
    tester,
  ) async {
    final deps = await withDraft(saved(oneTimeDraft(guestName: null)));
    await pumpAppWith(tester, deps, initialLocation: '/drafts/edit?id=draft-1');
    expect(find.byKey(const Key('convertDraft')), findsNothing);
  });

  testWidgets('AC-01.18 without P-F02 there is no button at all', (
    tester,
  ) async {
    final deps = await withDraft(saved(oneTimeDraft()), withPermissions: false);
    await pumpAppWith(tester, deps, initialLocation: '/drafts/edit?id=draft-1');
    await reveal(tester, find.text('Save draft'));
    expect(find.text('Save draft'), findsOneWidget);
    expect(find.byKey(const Key('convertDraft')), findsNothing);
  });

  testWidgets('a missing draft shows a message and a blank form', (
    tester,
  ) async {
    await pumpPortaApp(
      tester,
      withPermissions: true,
      clock: clock,
      initialLocation: '/permissions/new?draftId=gone',
    );
    expect(find.text('This draft no longer exists.'), findsOneWidget);
    expect(find.text('Noa'), findsNothing);
  });

  group('mapping (§8.3)', () {
    Future<CreatePermissionController> open(
      DraftRepository drafts, {
      String draftId = 'draft-1',
      PermissionRepository? repository,
    }) async {
      final deps = await buildDependencies(
        signedIn: true,
        withPermissions: true,
        clock: clock,
        draftRepository: drafts,
      );
      addTearDown(deps.dispose);
      final controller = CreatePermissionController(
        repository: repository ?? deps.permissionRepository!,
        gates: const LocalGateRepository(seed: draftTestSeed),
        community: const LocalCommunityContext(seed: draftTestSeed),
        clock: clock,
        draftId: draftId,
        drafts: drafts,
        draftOwnerId: () => residentId,
      );
      addTearDown(controller.dispose);
      while (controller.isLoading) {
        await pumpEventQueue();
      }
      return controller;
    }

    Future<DraftRepository> draftsWith(PermissionDraft draft) async {
      final deps = await buildDependencies(signedIn: true, clock: clock);
      addTearDown(deps.dispose);
      await deps.draftRepository.save(draft);
      return deps.draftRepository;
    }

    test('a recurring draft fills days, hours and "until 24:00"; a MANUAL '
        'draft is created via FORM', () async {
      final drafts = await draftsWith(
        saved(
          const Draft(
            type: DraftPermissionType.recurring,
            guestName: 'Cleaner',
            gateName: 'Main',
            daysOfWeek: [2],
            startTime: Duration(hours: 20),
            endTime: Duration(hours: 24),
            maxOpenings: 40,
          ).copyWithDates(DateTime(2026, 12, 1), DateTime(2027, 3, 31)),
          source: DraftSource.manual,
        ),
      );
      final controller = await open(drafts);
      expect(controller.isRecurring, isTrue);
      expect(controller.daysOfWeek, {DateTime.tuesday});
      expect(controller.startTime, (hour: 20, minute: 0));
      expect(controller.endOfDay, isTrue);
      expect(controller.openingsText, '40');
      final view = await controller.save();
      expect(view!.permission.createdVia, PermissionCreatedVia.form);
      expect(view.permission.schedule!.endMinute, 24 * 60);
    });

    test(
      'the draft ID stays the request key after a failed save and an edit',
      () async {
        final drafts = await draftsWith(saved(oneTimeDraft(guestName: '')));
        final controller = await open(drafts);
        expect(controller.requestId, 'draft-1');
        controller.setGuestName('Noa');
        expect(controller.requestId, 'draft-1');
        expect(controller.errorFor(PermissionField.guestName), isNull);
      },
    );

    test('the server is told that the key is a draft ID', () async {
      final server = RefusingServer();
      final drafts = await draftsWith(saved(oneTimeDraft()));
      final controller = await open(drafts, repository: server);
      await controller.save();
      expect(server.inputs.single.fromDraft, isTrue);
      expect(server.requestIds.single, 'draft-1');
    });

    test('Save is busy while the server is asked whether the draft was '
        'converted before (AC-01.5)', () async {
      final server = SlowServer();
      final drafts = await draftsWith(saved(oneTimeDraft()));
      final controller = await open(drafts, repository: server);
      final saving = controller.save();
      await pumpEventQueue();
      expect(controller.isSaving, isTrue);
      expect(controller.canSave, isFalse);
      expect(await controller.save(), isNull);
      expect(server.answers, hasLength(1));
      server.answers.single.completeError(const PermissionUnavailableFailure());
      expect(await saving, isNull);
      expect(controller.isSaving, isFalse);
    });

    test('a missing draft gives an ordinary form with a new key', () async {
      final server = RefusingServer();
      final drafts = await draftsWith(saved(oneTimeDraft()));
      final controller = await open(
        drafts,
        draftId: 'gone',
        repository: server,
      );
      expect(controller.draftMissing, isTrue);
      expect(controller.requestId, isNot('gone'));
      controller
        ..setGuestName('Noa')
        ..setGate('gate-main')
        ..setStartDate(DateTime(2026, 12, 16))
        ..setStartTime(12, 0)
        ..setEndDate(DateTime(2026, 12, 16))
        ..setEndTime(14, 0);
      await controller.save();
      controller.setGuestName('Dan');
      await controller.save();
      expect(server.inputs, hasLength(2));
      expect(server.inputs.any((input) => input.fromDraft), isFalse);
      expect(server.requestIds.toSet(), hasLength(2));
    });

    test('a failed draft delete keeps the permission and says so', () async {
      final drafts = await draftsWith(saved(oneTimeDraft()));
      final controller = await open(UndeletableDrafts(drafts));
      final view = await controller.save();
      expect(view, isNotNull);
      expect(controller.notice, DraftConversionNotice.draftNotRemoved);
    });
  });
}

extension on Draft {
  /// The same recurring draft with a first and last date.
  Draft copyWithDates(DateTime first, DateTime last) => Draft(
    type: type,
    guestName: guestName,
    gateName: gateName,
    startDate: first,
    endDate: last,
    daysOfWeek: daysOfWeek,
    startTime: startTime,
    endTime: endTime,
    maxOpenings: maxOpenings,
  );
}
