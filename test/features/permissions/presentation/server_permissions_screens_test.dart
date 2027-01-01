// S-02, S-03 and S-04 as a Supabase build shows them (P-F02.2 §10): the saved
// copy without a connection, and only what the server supports.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/app.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/core/l10n/l10n.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/community/domain/community_context.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:porta/features/community/domain/gate_repository.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:porta/features/permissions/data/local/permission_cache.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_feature_set.dart';
import 'package:porta/features/permissions/presentation/create_permission_controller.dart';
import 'package:porta/features/permissions/presentation/create_permission_screen.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';
import 'package:porta/features/permissions/presentation/permission_details_controller.dart';
import 'package:porta/features/permissions/presentation/permissions_controller.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_server_permissions.dart';
import '../../../helpers/pump_app.dart';

/// Fails until [online] is set.
class _FlakyCommunity implements CommunityContext {
  bool online = false;

  @override
  Future<CommunityInfo> current() async {
    if (!online) throw const CommunityUnavailableFailure();
    return const LocalCommunityContext(seed: draftTestSeed).current();
  }
}

/// Refuses every change, and is out of reach right after it.
class _RefusesThenOffline extends FakeServerPermissions {
  _RefusesThenOffline() : super([sampleView()]);

  Never _refuse() {
    failWith = const PermissionUnavailableFailure();
    throw const PermissionInvalidTransitionFailure();
  }

  @override
  Future<PermissionView> setNotifyOnEntry(String id, bool notify) async =>
      _refuse();

  @override
  Future<PermissionView> cancelPermission(String permissionId) async =>
      _refuse();
}

/// The active gates, which the test can change.
class _ChangingGates implements GateRepository {
  List<Gate> gates = draftTestSeed.gates;

  @override
  Future<List<Gate>> listActiveGates({required String communityId}) async =>
      gates;
}

/// Saves the entry notification when [answer] is completed.
class _SlowSwitch extends FakeServerPermissions {
  _SlowSwitch() : super([sampleView()]);

  final answer = Completer<void>();

  @override
  Future<PermissionView> setNotifyOnEntry(
    String permissionId,
    bool notify,
  ) async {
    await answer.future;
    return super.setNotifyOnEntry(permissionId, notify);
  }
}

/// An approved resident of the demo community.
AppUser _resident(String id) => AppUser(
  id: id,
  fullName: 'Test User',
  email: '$id@example.com',
  role: UserRole.resident,
  membershipStatus: MembershipStatus.approved,
  communityId: 'community-demo',
);

void main() {
  late FakeClock clock;
  late FakeServerPermissions server;

  setUp(() {
    clock = FakeClock();
    server = FakeServerPermissions([sampleView()]);
  });

  Future<AppDependencies> build({
    PermissionFeatureSet features = PermissionFeatureSet.oneTimeOnly,
  }) => buildDependencies(
    signedIn: true,
    clock: clock,
    permissionRepository: server,
    permissionFeatures: features,
    withInvitations: true,
    savedPermissions: (storage, currentUser) => PermissionCache(
      storage: storage,
      clock: clock,
      currentUser: currentUser,
    ),
  );

  const mark = Key('activity-saved-mark');
  const retry = Key('activity-retry');
  const updating = Key('permissions-updating');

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

  testWidgets('PR289-F2 while the first answer is loading, the saved list '
      'shows its age and does not say "Offline"', (tester) async {
    final slow = SlowServer();
    server = slow;
    final deps = await build();
    await deps.savedPermissions!.save(
      views: [sampleView()],
      timeZone: 'Asia/Jerusalem',
      gateNames: const {'gate-main': 'Main'},
    );
    // Not pumpAppWith: a running progress bar never settles.
    addTearDown(deps.dispose);
    await tester.pumpWidget(
      PortaApp(dependencies: deps, locale: const Locale('en')),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Noa'), findsOneWidget);
    expect(
      find.text('Updating. Last updated: Tue 15/12 11:00'),
      findsOneWidget,
    );
    expect(find.byKey(mark), findsNothing);
    for (final answer in slow.answers) {
      answer.complete([sampleView()]);
    }
    await tester.pumpAndSettle();
    expect(find.byKey(updating), findsNothing);
    expect(find.byKey(mark), findsNothing);
  });

  testWidgets('PR289-F2 once the server could not be reached the list says '
      '"Offline", also while Retry is running', (tester) async {
    final slow = SlowServer();
    server = slow;
    final deps = await build();
    await deps.savedPermissions!.save(
      views: [sampleView()],
      timeZone: 'Asia/Jerusalem',
      gateNames: const {'gate-main': 'Main'},
    );
    addTearDown(deps.dispose);
    await tester.pumpWidget(
      PortaApp(dependencies: deps, locale: const Locale('en')),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    for (final answer in slow.answers) {
      answer.completeError(const PermissionUnavailableFailure());
    }
    await tester.pumpAndSettle();
    expect(find.text('Offline: last updated 11:00'), findsOneWidget);

    await tester.tap(find.byKey(retry));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byKey(mark), findsOneWidget);
    expect(find.byKey(updating), findsNothing);
    slow.answers.last.complete([sampleView()]);
    await tester.pumpAndSettle();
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

  testWidgets('after a refusal S-04 no longer shows the saved permission', (
    tester,
  ) async {
    final deps = await build();
    await pumpAppWith(tester, deps);
    server.failWith = const PermissionUnavailableFailure();
    await tester.tap(find.text('Noa'));
    await tester.pumpAndSettle();
    server.failWith = const PermissionNotAllowedFailure();
    await tester.tap(find.byKey(retry));
    await tester.pumpAndSettle();
    expect(find.text('Noa'), findsNothing);
    expect(await deps.savedPermissions!.read(), isNull);
    // Neither does Home.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Noa'), findsNothing);
  });

  group('P-F02.3 suspend, resume and cancel on S-04', () {
    const suspend = Key('action-suspend');
    const resume = Key('action-resume');
    const cancel = Key('action-cancel');
    const actionRetry = Key('action-retry');
    const unknown =
        "We couldn't confirm the change. Check your connection and try again.";
    const lost = PermissionUnavailableFailure(maybeStored: true);

    Future<AppDependencies> open(WidgetTester tester) async {
      final deps = await build();
      await pumpAppWith(tester, deps);
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      return deps;
    }

    Future<void> tap(WidgetTester tester, Key key) async {
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    testWidgets('AC-03.1 the Supabase build offers the actions beside '
        'sharing, and the list and the saved copy follow', (tester) async {
      final deps = await open(tester);
      expect(find.byKey(mark), findsNothing);
      expect(find.byKey(const Key('action-share-invitation')), findsOneWidget);
      expect(find.byKey(cancel), findsOneWidget);
      await tap(tester, suspend);
      expect(find.text('Suspended'), findsWidgets);
      expect(find.byKey(resume), findsOneWidget);
      final copy = await deps.savedPermissions!.read();
      expect(copy!.views.single.status, PermissionStatus.suspended);
      await tap(tester, resume);
      expect(find.text('Active'), findsWidgets);
      expect(find.byKey(suspend), findsOneWidget);
    });

    testWidgets('AC-03.2 without a connection it says so and offers '
        'Retry', (tester) async {
      await open(tester);
      server.actionFailWith = const PermissionUnavailableFailure();
      await tap(tester, suspend);
      expect(find.text('Not suspended: no connection.'), findsOneWidget);
      expect(find.text('Active'), findsWidgets);
      server.actionFailWith = null;
      await tap(tester, actionRetry);
      expect(find.text('Suspended'), findsWidgets);
      expect(find.byKey(actionRetry), findsNothing);
    });

    testWidgets('AC-03.14 a lost answer: the action was stored', (
      tester,
    ) async {
      await open(tester);
      server
        ..actionFailWith = lost
        ..actionIsStored = true;
      await tap(tester, suspend);
      expect(find.text('Suspended'), findsWidgets);
      expect(find.textContaining('Not suspended'), findsNothing);
      expect(find.byKey(actionRetry), findsNothing);
    });

    testWidgets('AC-03.14 a lost answer: the action was not stored', (
      tester,
    ) async {
      await open(tester);
      server.actionFailWith = lost;
      await tap(tester, suspend);
      expect(find.text('Not suspended. Try again.'), findsOneWidget);
      expect(find.text('Active'), findsWidgets);
      expect(find.byKey(actionRetry), findsOneWidget);
    });

    testWidgets('AC-03.14 a lost answer and no new read: the result is '
        'unknown until Retry has read the state', (tester) async {
      final deps = await open(tester);
      await deps.savedPermissions!.clear();
      server
        ..actionFailWith = lost
        ..offlineAfterAction = true;
      await tap(tester, suspend);
      expect(find.text(unknown), findsOneWidget);
      expect(find.byKey(suspend), findsNothing);
      expect(find.byKey(cancel), findsNothing);
      expect(find.byKey(actionRetry), findsNothing);

      server.failWith = null;
      await tap(tester, const Key('permission-retry'));
      expect(server.lifecycleCalls, 1, reason: 'Retry only reads');
      expect(find.text(unknown), findsNothing);
      expect(find.text('Not suspended. Try again.'), findsOneWidget);
      expect(find.byKey(suspend), findsOneWidget);
    });

    testWidgets('AC-03.14 the unknown result is said beside the saved copy '
        'too', (tester) async {
      await open(tester);
      server
        ..actionFailWith = lost
        ..actionIsStored = true
        ..offlineAfterAction = true;
      await tap(tester, suspend);
      expect(find.text(unknown), findsOneWidget);
      expect(find.byKey(mark), findsOneWidget);
      expect(find.byKey(resume), findsNothing);

      server.failWith = null;
      await tap(tester, retry);
      expect(find.text(unknown), findsNothing);
      expect(find.text('Suspended'), findsWidgets);
    });

    testWidgets('AC-03.15 cancelled on another device: the action is not '
        'possible and the new state is shown', (tester) async {
      await open(tester);
      server
        ..store('perm-1', PermissionStoredStatus.cancelled)
        ..actionFailWith = const PermissionInvalidTransitionFailure();
      await tap(tester, suspend);
      expect(
        find.text(
          'This action is no longer possible. The permission was refreshed.',
        ),
        findsOneWidget,
      );
      expect(find.text('Cancelled'), findsWidgets);
      expect(find.byKey(cancel), findsNothing);
    });

    testWidgets('AC-03.17 "not allowed" as the answer to an action empties '
        'the list and deletes the saved copy, also offline after it', (
      tester,
    ) async {
      final deps = await open(tester);
      server
        ..actionFailWith = const PermissionNotAllowedFailure()
        ..offlineAfterAction = true;
      await tap(tester, suspend);
      expect(find.text('Noa'), findsNothing);
      expect(find.byKey(suspend), findsNothing);
      expect(await deps.savedPermissions!.read(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Noa'), findsNothing);
    });

    testWidgets('PR312-F8 after "not found" the details are gone and the list '
        'is read again', (tester) async {
      await open(tester);
      server
        ..views = []
        ..actionFailWith = const PermissionNotFoundFailure()
        ..actionIsStored = false;
      await tap(tester, suspend);
      expect(find.text('Noa'), findsNothing);
      expect(find.byKey(suspend), findsNothing);
      server.actionFailWith = null;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Noa'), findsNothing);
    });

    testWidgets('AC-04.5 a cancelled state that S-04 only read is in the saved '
        'list, with the time of the copy unchanged', (tester) async {
      final deps = await build();
      await pumpAppWith(tester, deps);
      final savedAt = (await deps.savedPermissions!.read())!.savedAt;
      server.store('perm-1', PermissionStoredStatus.cancelled);
      clock.advance(const Duration(minutes: 5));
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled'), findsWidgets);
      final copy = (await deps.savedPermissions!.read())!;
      expect(copy.views.single.status, PermissionStatus.cancelled);
      expect(copy.savedAt, savedAt);
    });
  });

  group('AC-06.72 the entry notification on S-04', () {
    const toggle = Key('notifyOnEntry');
    const notChanged = 'Not changed: no connection.';

    bool isOn(WidgetTester tester) =>
        tester.widget<SwitchListTile>(find.byKey(toggle)).value;

    Future<void> openAndTap(WidgetTester tester) async {
      await pumpAppWith(tester, await build());
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      expect(isOn(tester), isTrue);
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
    }

    testWidgets('is saved on the server', (tester) async {
      await openAndTap(tester);
      expect(isOn(tester), isFalse);
      expect(server.views.single.permission.notifyOnEntry, isFalse);
      expect(find.text(notChanged), findsNothing);
    });

    testWidgets('a change that was not stored shows the stored value and '
        'says so', (tester) async {
      server.notifyFailWith = const PermissionUnavailableFailure();
      await openAndTap(tester);
      expect(isOn(tester), isTrue);
      expect(find.text(notChanged), findsOneWidget);
    });

    testWidgets('a change whose answer was lost shows what the server has', (
      tester,
    ) async {
      server
        ..notifyFailWith = const PermissionUnavailableFailure()
        ..notifyIsStored = true;
      await openAndTap(tester);
      expect(isOn(tester), isFalse);
      expect(find.text(notChanged), findsNothing);
    });

    testWidgets('without a connection there is no switch, only the saved copy '
        'and Retry', (tester) async {
      await pumpAppWith(tester, await build());
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      server.failWith = const PermissionUnavailableFailure();
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
      expect(find.byKey(toggle), findsNothing);
      expect(find.text(notChanged), findsNothing);
      expect(find.byKey(mark), findsOneWidget);

      server.failWith = null;
      await tester.tap(find.byKey(retry));
      await tester.pumpAndSettle();
      expect(isOn(tester), isTrue);
    });

    testWidgets('PR312-F1 a refused change is said with the saved copy '
        'too', (tester) async {
      server = _RefusesThenOffline();
      await openAndTap(tester);
      expect(find.byKey(mark), findsOneWidget);
      expect(find.byKey(toggle), findsNothing);
      const refused =
          'Not changed: the permission has changed in the meantime.';
      expect(find.text(refused), findsOneWidget);

      server.failWith = null;
      await tester.tap(find.byKey(retry));
      await tester.pumpAndSettle();
      expect(find.text(refused), findsNothing);
      expect(isOn(tester), isTrue);
    });

    testWidgets('PR312-F5 the lifecycle buttons are disabled while the switch '
        'saves', (tester) async {
      final slow = _SlowSwitch();
      server = slow;
      await pumpAppWith(
        tester,
        await build(features: PermissionFeatureSet.all),
      );
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      bool enabled() =>
          tester
              .widget<ButtonStyleButton>(
                find.descendant(
                  of: find.byKey(const Key('action-cancel')),
                  matching: find.bySubtype<ButtonStyleButton>(),
                  matchRoot: true,
                ),
              )
              .onPressed !=
          null;
      expect(enabled(), isTrue);
      await tester.tap(find.byKey(toggle));
      await tester.pump();
      expect(enabled(), isFalse);
      slow.answer.complete();
      await tester.pumpAndSettle();
      expect(enabled(), isTrue);
    });

    testWidgets('PR301-F2 without a connection and without a saved copy there '
        'is no switch either, and Retry reads again', (tester) async {
      final deps = await build();
      await pumpAppWith(tester, deps);
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      await deps.savedPermissions!.clear();
      server
        ..failWith = const PermissionUnavailableFailure()
        ..views = [sampleView(guestName: 'Noa')];
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
      expect(find.text('Noa'), findsOneWidget);
      expect(find.byKey(toggle), findsNothing);
      expect(find.byKey(const Key('action-share-invitation')), findsNothing);
      expect(find.text(notChanged), findsNothing);

      // PR305-F5: a Retry that fails again changes nothing.
      await tester.tap(find.byKey(const Key('permission-retry')));
      await tester.pumpAndSettle();
      expect(find.text('Noa'), findsOneWidget);
      expect(find.byKey(toggle), findsNothing);

      server.failWith = null;
      await tester.tap(find.byKey(const Key('permission-retry')));
      await tester.pumpAndSettle();
      expect(isOn(tester), isTrue);
      expect(find.byKey(const Key('permission-retry')), findsNothing);
    });

    testWidgets('PR305-F5 without a new answer the lifecycle buttons are '
        'hidden too', (tester) async {
      const cancel = Key('action-cancel');
      final deps = await build(features: PermissionFeatureSet.all);
      await pumpAppWith(tester, deps);
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      expect(find.byKey(cancel), findsOneWidget);
      await deps.savedPermissions!.clear();
      server.failWith = const PermissionUnavailableFailure();
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('permission-retry')), findsOneWidget);
      expect(find.byKey(cancel), findsNothing);
      expect(find.byKey(const Key('action-suspend')), findsNothing);
    });

    testWidgets('after a refusal the permission is no longer shown', (
      tester,
    ) async {
      await pumpAppWith(tester, await build());
      await tester.tap(find.text('Noa'));
      await tester.pumpAndSettle();
      server.failWith = const PermissionNotFoundFailure();
      await tester.tap(find.byKey(toggle));
      await tester.pumpAndSettle();
      expect(find.text('Noa'), findsNothing);
      expect(find.byKey(toggle), findsNothing);
    });
  });

  group('PR301-F7 the entry notification in the S-04 controller', () {
    late List<PermissionView> reported;

    Future<PermissionDetailsController> open() async {
      reported = [];
      final controller = PermissionDetailsController(
        repository: server,
        permissionId: 'perm-1',
        onChanged: reported.add,
      );
      await pumpEventQueue();
      // The first read is reported too; the tests look at what comes after it.
      reported.clear();
      return controller;
    }

    test('a second tap while saving sends nothing', () async {
      final controller = await open();
      addTearDown(controller.dispose);
      final first = controller.setNotifyOnEntry(false);
      expect(controller.isSavingNotify, isTrue);
      await controller.setNotifyOnEntry(true);
      await first;
      expect(server.notifyCalls, [false]);
      expect(controller.view!.permission.notifyOnEntry, isFalse);
    });

    test('closing the screen while saving is safe', () async {
      server.notifyFailWith = const PermissionUnavailableFailure();
      final controller = await open();
      final saving = controller.setNotifyOnEntry(false);
      controller.dispose();
      await saving;
      expect(reported, isEmpty);
    });

    test('PR301-F4 a permission cancelled in the meantime is read again and '
        'the list is told', () async {
      final controller = await open();
      addTearDown(controller.dispose);
      server
        ..notifyFailWith = const PermissionInvalidTransitionFailure()
        ..views = [sampleView(guestName: 'Changed')];
      await controller.setNotifyOnEntry(false);
      expect(controller.failure, isA<PermissionInvalidTransitionFailure>());
      expect(controller.notifyFailed, isFalse);
      expect(reported.single.permission.guestName, 'Changed');
    });

    test('PR305-F1 "refreshed" is not said when the read after a refusal got '
        'no answer', () async {
      server = _RefusesThenOffline();
      final controller = await open();
      addTearDown(controller.dispose);
      for (final change in [
        () => controller.setNotifyOnEntry(false),
        () => controller.run(PermissionAction.cancel),
      ]) {
        server.failWith = null;
        await controller.load();
        reported.clear();
        await change();
        expect(controller.failure, isA<PermissionUnavailableFailure>());
        expect(controller.failedAction, isNull);
        expect(controller.isCurrent, isFalse);
        expect(controller.changeRefused, isTrue);
        expect(reported, isEmpty);
      }
      server.failWith = null;
      await controller.load();
      expect(controller.changeRefused, isFalse);
    });

    test('PR312-F4 an action clears "Not changed"', () async {
      final controller = await open();
      addTearDown(controller.dispose);
      server.notifyFailWith = const PermissionUnavailableFailure();
      await controller.setNotifyOnEntry(false);
      expect(controller.notifyFailed, isTrue);
      expect(await controller.run(PermissionAction.cancel), isTrue);
      expect(controller.notifyFailed, isFalse);
    });

    test('PR305-F3 no lifecycle action starts while the switch is '
        'saving', () async {
      final controller = await open();
      addTearDown(controller.dispose);
      final saving = controller.setNotifyOnEntry(false);
      expect(await controller.run(PermissionAction.cancel), isFalse);
      await saving;
      expect(server.lifecycleCalls, 0);
    });

    test('PR305-F3 a confirmed action makes the details current', () async {
      final controller = await open();
      addTearDown(controller.dispose);
      server.failWith = const PermissionUnavailableFailure();
      await controller.load();
      expect(controller.isCurrent, isFalse);
      server.failWith = null;
      expect(await controller.run(PermissionAction.cancel), isTrue);
      expect(controller.isCurrent, isTrue);
    });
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

  testWidgets('S-03 survives that the chosen gate disappears', (tester) async {
    final gates = _ChangingGates();
    server = RefusingServer();
    final controller = CreatePermissionController(
      repository: server,
      gates: gates,
      community: const LocalCommunityContext(seed: draftTestSeed),
      clock: clock,
      recurringAvailable: false,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: CreatePermissionScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Main'), findsOneWidget);
    controller
      ..setGuestName('Noa')
      ..setStartDate(DateTime(2026, 12, 15))
      ..setStartTime(12, 0)
      ..setEndDate(DateTime(2026, 12, 15))
      ..setEndTime(14, 0);
    gates.gates = const [];
    await controller.save();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Main'), findsNothing);
  });

  group('S-03 controller', () {
    CreatePermissionController open({
      CommunityContext? community,
      GateRepository gates = const LocalGateRepository(seed: draftTestSeed),
    }) {
      final controller = CreatePermissionController(
        repository: server,
        gates: gates,
        community:
            community ?? const LocalCommunityContext(seed: draftTestSeed),
        clock: clock,
        recurringAvailable: false,
      );
      addTearDown(controller.dispose);
      return controller;
    }

    /// Fills a form that the app accepts: today from 12:00 to 14:00.
    void fill(CreatePermissionController controller) => controller
      ..setGuestName('Noa')
      ..setStartDate(DateTime(2026, 12, 15))
      ..setStartTime(12, 0)
      ..setEndDate(DateTime(2026, 12, 15))
      ..setEndTime(14, 0);

    test('a refusal that names no field is still shown (Q-F022-1)', () async {
      final refusing = RefusingServer();
      server = refusing;
      final controller = open();
      await pumpEventQueue();
      fill(controller);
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

    test('a refusal clears a gate that is no longer active', () async {
      server = RefusingServer();
      final gates = _ChangingGates();
      final controller = open(gates: gates);
      await pumpEventQueue();
      fill(controller);
      gates.gates = const [];
      await controller.save();
      expect(controller.gateId, isNull);
      expect(controller.activeGates, isEmpty);
      expect(controller.failure?.code, 'permission-invalid');
    });

    test('an edit while the request is running makes the next save a new '
        'request', () async {
      final refusing = RefusingServer(const PermissionUnavailableFailure());
      server = refusing;
      final controller = open();
      await pumpEventQueue();
      fill(controller);
      final saving = controller.save();
      expect(controller.isSaving, isTrue);
      expect(await controller.save(), isNull, reason: 'a second tap');
      controller.setGuestName('Dan');
      await saving;
      await controller.save();
      expect(refusing.requestIds.toSet(), hasLength(2));
      // Without an edit, Retry repeats the same request (AC-01.5).
      await controller.save();
      expect(refusing.requestIds, hasLength(3));
      expect(refusing.requestIds[2], refusing.requestIds[1]);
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

  test('AC-03.16 a list load that began before a confirmed action does not '
      'bring the old state back', () async {
    final slow = SlowServer();
    final controller = PermissionsController(
      repository: slow,
      community: const LocalCommunityContext(seed: draftTestSeed),
      gates: const LocalGateRepository(seed: draftTestSeed),
    );
    addTearDown(controller.dispose);
    await pumpEventQueue();
    slow.answers[0].complete([sampleView()]);
    await pumpEventQueue();

    unawaited(controller.load());
    await pumpEventQueue();
    final cancelled = FakeServerPermissions([sampleView()])
      ..store('perm-1', PermissionStoredStatus.cancelled);
    controller.replace(cancelled.views.single);
    expect(controller.all.single.status, PermissionStatus.cancelled);
    await pumpEventQueue();
    expect(slow.answers, hasLength(3), reason: 'the load is started again');

    slow.answers[1].complete([sampleView()]);
    await pumpEventQueue();
    expect(controller.all.single.status, PermissionStatus.cancelled);
    slow.answers[2].complete(cancelled.views);
    await pumpEventQueue();
    expect(controller.all.single.status, PermissionStatus.cancelled);
    expect(controller.isLoading, isFalse);
  });

  test('AC-01.36 a slow answer for a user who signed out is dropped', () async {
    final slow = SlowServer();
    var current = _resident('user-resident');
    final controller = PermissionsController(
      repository: slow,
      community: const LocalCommunityContext(seed: draftTestSeed),
      gates: const LocalGateRepository(seed: draftTestSeed),
      currentUser: () => current,
    );
    addTearDown(controller.dispose);
    await pumpEventQueue();
    current = _resident('user-2');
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

  test('PR289-F2 a failure of an earlier user is not shown to the next '
      'one', () async {
    final slow = SlowServer();
    var current = _resident('user-resident');
    final controller = PermissionsController(
      repository: slow,
      community: const LocalCommunityContext(seed: draftTestSeed),
      gates: const LocalGateRepository(seed: draftTestSeed),
      currentUser: () => current,
    );
    addTearDown(controller.dispose);
    await pumpEventQueue();
    slow.answers[0].completeError(const PermissionUnavailableFailure());
    await pumpEventQueue();
    expect(controller.failure, isNotNull);

    current = _resident('user-2');
    unawaited(controller.load());
    await pumpEventQueue();
    expect(controller.isLoading, isTrue);
    expect(controller.failure, isNull);
    slow.answers[1].complete([]);
    await pumpEventQueue();
    expect(controller.isLoading, isFalse);
  });
}
