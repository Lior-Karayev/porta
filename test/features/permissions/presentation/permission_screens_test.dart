import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/permissions/data/local/local_permission_repository.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:porta/features/permissions/domain/permission_repository.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/pump_app.dart';

/// A repository whose lifecycle actions fail as if offline (AC-03.2).
class OfflineActions implements PermissionRepository {
  OfflineActions(this._inner);

  final PermissionRepository _inner;

  @override
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  }) => _inner.createOneTimePermission(
    input: input,
    clientRequestId: clientRequestId,
  );

  @override
  Future<PermissionView> createRecurringPermission({
    required NewRecurringPermission input,
    required String clientRequestId,
  }) => _inner.createRecurringPermission(
    input: input,
    clientRequestId: clientRequestId,
  );

  @override
  Future<PermissionView> setNotifyOnEntry(String permissionId, bool notify) =>
      Future.error(const PermissionUnavailableFailure());

  @override
  Future<List<PermissionView>> listMyPermissions() =>
      _inner.listMyPermissions();

  @override
  Future<PermissionView> getPermission(String permissionId) =>
      _inner.getPermission(permissionId);

  @override
  Future<PermissionView> suspendPermission(String permissionId) =>
      Future.error(const PermissionUnavailableFailure());

  @override
  Future<PermissionView> resumePermission(String permissionId) =>
      Future.error(const PermissionUnavailableFailure());

  @override
  Future<PermissionView> cancelPermission(String permissionId) =>
      Future.error(const PermissionUnavailableFailure());
}

/// Scrolls the form until [finder] is built and visible. A ListView builds
/// only what is near the screen, so `ensureVisible` alone may not find it.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  late FakeClock clock;

  setUp(() => clock = FakeClock());

  /// A one-time permission starting in an hour, for four hours.
  NewOneTimePermission input(String name) {
    final start = clock.now().add(const Duration(hours: 1));
    return NewOneTimePermission(
      guestName: name,
      gateId: 'gate-main',
      validFrom: start,
      validUntil: start.add(const Duration(hours: 4)),
    );
  }

  Finder filter(String label) => find.descendant(
    of: find.byType(SegmentedButton<PermissionFilter>),
    matching: find.text(label),
  );

  testWidgets('Home with P-F02 and no permissions shows the empty state', (
    tester,
  ) async {
    await pumpPortaApp(tester, withPermissions: true, clock: clock);
    expect(find.text('No permissions yet'), findsOneWidget);
    expect(find.byType(SegmentedButton<PermissionFilter>), findsNothing);
  });

  testWidgets('AC-01.19 the list filters Active, Suspended and Ended', (
    tester,
  ) async {
    final deps = await buildDependencies(
      signedIn: true,
      withPermissions: true,
      clock: clock,
    );
    final repository = deps.permissionRepository!;
    await repository.createOneTimePermission(
      input: input('Noa'),
      clientRequestId: 'r1',
    );
    final dan = await repository.createOneTimePermission(
      input: input('Dan'),
      clientRequestId: 'r2',
    );
    await repository.suspendPermission(dan.id);
    final eli = await repository.createOneTimePermission(
      input: input('Eli'),
      clientRequestId: 'r3',
    );
    await repository.cancelPermission(eli.id);
    await pumpAppWith(tester, deps);

    // Active is the first filter and includes SCHEDULED.
    expect(find.text('Noa'), findsOneWidget);
    expect(find.text('Dan'), findsNothing);
    expect(find.text('Eli'), findsNothing);

    await tester.tap(filter('Suspended'));
    await tester.pumpAndSettle();
    expect(find.text('Dan'), findsOneWidget);
    expect(find.text('Noa'), findsNothing);

    await tester.tap(filter('Ended'));
    await tester.pumpAndSettle();
    expect(find.text('Eli'), findsOneWidget);
    expect(find.text('Dan'), findsNothing);
  });

  testWidgets('AC-01.3 an empty form shows required errors only after Save', (
    tester,
  ) async {
    await pumpPortaApp(
      tester,
      withPermissions: true,
      clock: clock,
      initialLocation: '/permissions/new',
    );
    expect(find.text('This field is required.'), findsNothing);
    // The only active gate is chosen for the resident (FD-02.03).
    expect(find.text('Main'), findsOneWidget);

    await reveal(tester, find.byKey(const Key('savePermission')));
    await tester.tap(find.byKey(const Key('savePermission')));
    await tester.pumpAndSettle();
    // Guest name, start and end.
    expect(find.text('This field is required.'), findsNWidgets(3));
    expect(find.text('New permission'), findsOneWidget);
  });

  testWidgets('AC-01.10 a limit outside 1–20 is shown at once', (tester) async {
    await pumpPortaApp(
      tester,
      withPermissions: true,
      clock: clock,
      initialLocation: '/permissions/new',
    );
    await tester.enterText(find.byKey(const Key('maxOpenings')), '21');
    await tester.pumpAndSettle();
    expect(find.text('Choose 1 to 20 openings.'), findsOneWidget);
  });

  group('S-04 details', () {
    Future<String> seedOne(WidgetTester tester, {bool offline = false}) async {
      final deps = await buildDependencies(
        signedIn: true,
        withPermissions: true,
        clock: clock,
      );
      final view = await deps.permissionRepository!.createOneTimePermission(
        input: input('Noa'),
        clientRequestId: 'r1',
      );
      final used = offline
          ? await buildDependencies(
              signedIn: true,
              clock: clock,
              permissionRepository: OfflineActions(
                deps.permissionRepository! as LocalPermissionRepository,
              ),
              draftRepository: deps.draftRepository,
            )
          : deps;
      if (offline) addTearDown(deps.dispose);
      await pumpAppWith(
        tester,
        used,
        initialLocation: '/permission/${view.id}',
      );
      return view.id;
    }

    testWidgets('shows the facts of a SCHEDULED permission', (tester) async {
      await seedOne(tester);
      expect(find.text('Noa'), findsOneWidget);
      expect(find.text('Scheduled'), findsWidgets);
      expect(find.text('2 of 2 openings left'), findsOneWidget);
      expect(find.byKey(const Key('action-suspend')), findsOneWidget);
      expect(find.byKey(const Key('action-cancel')), findsOneWidget);
      expect(find.byKey(const Key('action-resume')), findsNothing);
    });

    testWidgets('AC-03.1 suspend then resume', (tester) async {
      await seedOne(tester);
      await tester.tap(find.byKey(const Key('action-suspend')));
      await tester.pumpAndSettle();
      expect(find.text('Suspended'), findsWidgets);
      expect(find.byKey(const Key('action-resume')), findsOneWidget);

      await tester.tap(find.byKey(const Key('action-resume')));
      await tester.pumpAndSettle();
      expect(find.text('Scheduled'), findsWidgets);
    });

    testWidgets('AC-04.3 Keep in the cancel dialog changes nothing; '
        'confirming cancels', (tester) async {
      await seedOne(tester);
      await tester.tap(find.byKey(const Key('action-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Cancel this permission?'), findsOneWidget);
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(find.text('Scheduled'), findsWidgets);

      await tester.tap(find.byKey(const Key('action-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel permission'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cancelled'), findsWidgets);
      // A cancelled permission has no more actions (FR-11).
      expect(find.byKey(const Key('action-cancel')), findsNothing);
      expect(find.byKey(const Key('action-suspend')), findsNothing);
    });

    testWidgets('AC-03.2 a failed suspend says so and keeps the status', (
      tester,
    ) async {
      await seedOne(tester, offline: true);
      await tester.tap(find.byKey(const Key('action-suspend')));
      await tester.pumpAndSettle();
      expect(find.text('Not suspended: no connection.'), findsOneWidget);
      expect(find.text('Scheduled'), findsWidgets);
    });

    testWidgets('an unknown ID shows "not found"', (tester) async {
      await pumpPortaApp(
        tester,
        withPermissions: true,
        clock: clock,
        initialLocation: '/permission/nope',
      );
      expect(find.text('This permission no longer exists.'), findsOneWidget);
      expect(find.byKey(const Key('action-cancel')), findsNothing);
    });
  });

  group('recurring on S-03 (FR-07)', () {
    testWidgets('switching to recurring shows its fields and a limit of 20', (
      tester,
    ) async {
      await pumpPortaApp(
        tester,
        withPermissions: true,
        clock: clock,
        initialLocation: '/permissions/new',
      );
      await tester.tap(find.text('Recurring'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('firstDate')), findsOneWidget);
      expect(find.byKey(const Key('day-2')), findsOneWidget);
      expect(find.byKey(const Key('startDate')), findsNothing);
      await reveal(tester, find.byKey(const Key('maxOpenings')));
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('maxOpenings')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        '20',
      );

      await reveal(tester, find.byKey(const Key('savePermission')));
      await tester.tap(find.byKey(const Key('savePermission')));
      await tester.pumpAndSettle();
      // AC-02.3: no weekday → "choose a day".
      expect(find.text('Choose at least one day.'), findsOneWidget);
    });

    testWidgets('AC-02.3 an overnight window is explained at once', (
      tester,
    ) async {
      await pumpPortaApp(
        tester,
        withPermissions: true,
        clock: clock,
        initialLocation: '/permissions/new',
      );
      await tester.tap(find.text('Recurring'));
      await tester.pumpAndSettle();

      // Daily start: the picker opens at 11:00 (community time); keep it.
      await reveal(tester, find.byKey(const Key('dailyStart')));
      await tester.tap(find.byKey(const Key('dailyStart')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      // Daily end: also 11:00, so the window is empty or crosses midnight.
      await tester.tap(find.byKey(const Key('dailyEnd')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      // Dates: today for both.
      for (final key in ['firstDate', 'lastDate']) {
        await reveal(tester, find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      expect(
        find.textContaining('must start and end on the same day'),
        findsOneWidget,
      );
    });

    testWidgets('a recurring permission is created through the form', (
      tester,
    ) async {
      final deps = await pumpPortaApp(
        tester,
        withPermissions: true,
        clock: clock,
        initialLocation: '/permissions/new',
      );
      await tester.tap(find.text('Recurring'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('guestName')), 'Cleaner');
      for (final key in ['firstDate', 'lastDate']) {
        await reveal(tester, find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      // Tue 15 Dec 2026 is weekday 2.
      await reveal(tester, find.byKey(const Key('day-2')));
      await tester.tap(find.byKey(const Key('day-2')));
      await reveal(tester, find.byKey(const Key('dailyStart')));
      await tester.tap(find.byKey(const Key('dailyStart')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('endOfDay')));
      await tester.tap(find.byKey(const Key('endOfDay')));
      await reveal(tester, find.byKey(const Key('notifyOnEntry')));
      await tester.tap(find.byKey(const Key('notifyOnEntry')));
      await tester.pumpAndSettle();

      await reveal(tester, find.byKey(const Key('savePermission')));
      await tester.tap(find.byKey(const Key('savePermission')));
      await tester.pumpAndSettle();

      // S-04 opened with the schedule.
      expect(find.text('Cleaner'), findsOneWidget);
      expect(find.textContaining('11:00–24:00'), findsOneWidget);
      expect(find.text('20 of 20 openings left'), findsOneWidget);
      final saved = (await deps.permissionRepository!.listMyPermissions())
          .single
          .permission;
      expect(saved.schedule!.daysOfWeek, [DateTime.tuesday]);
      expect(saved.schedule!.endMinute, 24 * 60);
      expect(saved.notifyOnEntry, isFalse);
    });
  });

  testWidgets('the recurring form works right to left in Hebrew', (
    tester,
  ) async {
    await pumpPortaApp(
      tester,
      withPermissions: true,
      clock: clock,
      locale: const Locale('he'),
      initialLocation: '/permissions/new',
    );
    await tester.tap(find.text('חוזרת'));
    await tester.pumpAndSettle();
    // The week starts on Sunday in Hebrew.
    final chips = tester
        .widgetList<FilterChip>(find.byType(FilterChip))
        .map((chip) => chip.key)
        .toList();
    expect(chips.first, const Key('day-7'));
    await reveal(tester, find.byKey(const Key('savePermission')));
    await tester.tap(find.byKey(const Key('savePermission')));
    await tester.pumpAndSettle();
    expect(find.text('יש לבחור לפחות יום אחד.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('notify on entry on S-04 (AC-F02.2, AC-F02.3)', () {
    Future<AppDependencies> seed(
      WidgetTester tester, {
      bool cancel = false,
      bool offline = false,
    }) async {
      final deps = await buildDependencies(
        signedIn: true,
        withPermissions: true,
        clock: clock,
      );
      final repository = deps.permissionRepository!;
      final view = await repository.createOneTimePermission(
        input: input('Noa'),
        clientRequestId: 'r1',
      );
      if (cancel) await repository.cancelPermission(view.id);
      final used = offline
          ? await buildDependencies(
              signedIn: true,
              clock: clock,
              permissionRepository: OfflineActions(repository),
              draftRepository: deps.draftRepository,
            )
          : deps;
      if (offline) addTearDown(deps.dispose);
      await pumpAppWith(
        tester,
        used,
        initialLocation: '/permission/${view.id}',
      );
      return deps;
    }

    SwitchListTile toggle(WidgetTester tester) =>
        tester.widget(find.byKey(const Key('notifyOnEntry')));

    testWidgets('turning it off is saved', (tester) async {
      final deps = await seed(tester);
      expect(toggle(tester).value, isTrue);
      await tester.tap(find.byKey(const Key('notifyOnEntry')));
      await tester.pumpAndSettle();
      expect(toggle(tester).value, isFalse);
      final stored =
          (await deps.permissionRepository!.listMyPermissions()).single;
      expect(stored.permission.notifyOnEntry, isFalse);
    });

    testWidgets('hidden for a cancelled permission', (tester) async {
      await seed(tester, cancel: true);
      expect(find.byKey(const Key('notifyOnEntry')), findsNothing);
    });

    testWidgets('a failure keeps the stored value and says so', (tester) async {
      await seed(tester, offline: true);
      await tester.tap(find.byKey(const Key('notifyOnEntry')));
      await tester.pumpAndSettle();
      expect(toggle(tester).value, isTrue);
      expect(find.text('Not changed: no connection.'), findsOneWidget);
    });
  });
}
