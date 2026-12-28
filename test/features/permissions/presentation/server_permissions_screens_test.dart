// S-02, S-03 and S-04 as a Supabase build shows them (P-F02.2 §10): the saved
// copy without a connection, and only what the server supports.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/community/domain/community_context.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:porta/features/permissions/data/local/permission_cache.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_feature_set.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';
import 'package:porta/features/permissions/presentation/create_permission_controller.dart';
import 'package:porta/features/permissions/presentation/permissions_controller.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_server_permissions.dart';
import '../../../helpers/pump_app.dart';

/// Refuses every create the way the server does: with the code only.
class _RefusingServer extends FakeServerPermissions {
  _RefusingServer() : super([]);

  final requestIds = <String>[];
  final inputs = <NewOneTimePermission>[];

  @override
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  }) async {
    requestIds.add(clientRequestId);
    inputs.add(input);
    throw const PermissionValidationFailure([]);
  }
}

/// Fails until [online] is set.
class _FlakyCommunity implements CommunityContext {
  bool online = false;

  @override
  Future<CommunityInfo> current() async {
    if (!online) throw const CommunityUnavailableFailure();
    return const LocalCommunityContext(seed: draftTestSeed).current();
  }
}

/// Answers each list call when the test says so.
class _SlowServer extends FakeServerPermissions {
  _SlowServer() : super([]);

  final answers = <Completer<List<PermissionView>>>[];

  @override
  Future<List<PermissionView>> listMyPermissions() {
    final answer = Completer<List<PermissionView>>();
    answers.add(answer);
    return answer.future;
  }
}

void main() {
  late FakeClock clock;
  late FakeServerPermissions server;

  setUp(() {
    clock = FakeClock();
    server = FakeServerPermissions([sampleView()]);
  });

  Future<AppDependencies> build() => buildDependencies(
    signedIn: true,
    clock: clock,
    permissionRepository: server,
    permissionFeatures: PermissionFeatureSet.oneTimeOnly,
    withInvitations: true,
    savedPermissions: (storage, currentUser) => PermissionCache(
      storage: storage,
      clock: clock,
      currentUser: currentUser,
    ),
  );

  const mark = Key('activity-saved-mark');
  const retry = Key('activity-retry');

  testWidgets('AC-01.26 without a connection S-02 shows the saved list with '
      'its time, and Retry reads the server again', (tester) async {
    final deps = await build();
    // Saved by an earlier run. 09:00 UTC is 11:00 in the community.
    await deps.savedPermissions!.save(
      views: server.views,
      timeZone: 'Asia/Jerusalem',
      gateNames: const {'gate-main': 'Main'},
    );
    server.failWith = const PermissionUnavailableFailure();
    clock.advance(const Duration(minutes: 30));
    await pumpAppWith(tester, deps);
    expect(find.text('Noa'), findsOneWidget);
    expect(find.text('Offline: last updated 11:00'), findsOneWidget);

    server
      ..failWith = null
      ..views = [sampleView(guestName: 'Dan')];
    await tester.tap(find.byKey(retry));
    await tester.pumpAndSettle();
    expect(find.text('Dan'), findsOneWidget);
    expect(find.byKey(mark), findsNothing);
  });

  testWidgets('S-04 shows the saved permission without any action', (
    tester,
  ) async {
    final deps = await build();
    await pumpAppWith(tester, deps);
    server.failWith = const PermissionUnavailableFailure();
    await tester.tap(find.text('Noa'));
    await tester.pumpAndSettle();
    expect(find.byKey(mark), findsOneWidget);
    expect(find.text('1 of 2 openings left'), findsOneWidget);
    expect(find.byKey(const Key('action-share-invitation')), findsNothing);
  });

  testWidgets('AC-01.37 S-04 offers sharing, but no action of P-F02.3', (
    tester,
  ) async {
    await pumpAppWith(tester, await build());
    await tester.tap(find.text('Noa'));
    await tester.pumpAndSettle();
    expect(find.byKey(mark), findsNothing);
    expect(find.byKey(const Key('action-share-invitation')), findsOneWidget);
    expect(find.byKey(const Key('action-suspend')), findsNothing);
    expect(find.byKey(const Key('action-cancel')), findsNothing);
    expect(find.byKey(const Key('notifyOnEntry')), findsNothing);
  });

  testWidgets('AC-01.37 S-03 offers one-time permissions only', (tester) async {
    await pumpAppWith(
      tester,
      await build(),
      initialLocation: '/permissions/new',
    );
    expect(find.byKey(const Key('guestName')), findsOneWidget);
    expect(find.byKey(const Key('permissionType')), findsNothing);
  });

  group('S-03 controller', () {
    CreatePermissionController open({CommunityContext? community}) {
      final controller = CreatePermissionController(
        repository: server,
        gates: const LocalGateRepository(seed: draftTestSeed),
        community:
            community ?? const LocalCommunityContext(seed: draftTestSeed),
        clock: clock,
        recurringAvailable: false,
      );
      addTearDown(controller.dispose);
      return controller;
    }

    test('a refusal that names no field is still shown (Q-F022-1)', () async {
      final refusing = _RefusingServer();
      server = refusing;
      final controller = open();
      await pumpEventQueue();
      controller
        ..setGuestName('Noa')
        ..setStartDate(DateTime(2026, 12, 15))
        ..setStartTime(12, 0)
        ..setEndDate(DateTime(2026, 12, 15))
        ..setEndTime(14, 0);
      expect(await controller.save(), isNull);
      expect(controller.failure?.code, 'permission-invalid');
      expect(controller.isSaving, isFalse);
      expect(controller.gateId, 'gate-main');
      expect(refusing.inputs.single.fromDraft, isFalse);
      // After an edit it is a new request.
      controller.setGuestName('Dan');
      expect(controller.failure, isNull);
      await controller.save();
      expect(refusing.requestIds.toSet(), hasLength(2));
    });

    test('when the gates cannot be read, reload tries again', () async {
      final community = _FlakyCommunity();
      final controller = open(community: community);
      await pumpEventQueue();
      expect(controller.loadFailed, isTrue);
      expect(controller.canSave, isFalse);
      community.online = true;
      await controller.reload();
      expect(controller.loadFailed, isFalse);
      expect(controller.activeGates, hasLength(1));
    });

    test('a recurring permission cannot be saved', () async {
      final controller = open();
      await pumpEventQueue();
      controller.setType(PermissionType.recurring);
      expect(controller.recurringBlocked, isTrue);
      expect(controller.canSave, isFalse);
    });
  });

  test('AC-01.36 a slow answer for a user who signed out is dropped', () async {
    final slow = _SlowServer();
    AppUser user(String id) => AppUser(
      id: id,
      fullName: 'Test User',
      email: '$id@example.com',
      role: UserRole.resident,
      membershipStatus: MembershipStatus.approved,
      communityId: 'community-demo',
    );
    var current = user('user-resident');
    final controller = PermissionsController(
      repository: slow,
      community: const LocalCommunityContext(seed: draftTestSeed),
      gates: const LocalGateRepository(seed: draftTestSeed),
      currentUser: () => current,
    );
    addTearDown(controller.dispose);
    await pumpEventQueue();
    current = user('user-2');
    unawaited(controller.load());
    await pumpEventQueue();
    expect(slow.answers, hasLength(2));
    slow.answers[1].complete([]);
    await pumpEventQueue();
    slow.answers[0].complete([sampleView()]);
    await pumpEventQueue();
    expect(controller.all, isEmpty);
    expect(controller.isLoading, isFalse);
  });
}
