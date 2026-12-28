// "Recent activity" on S-04, online and offline (P-F05.5 slice 2, #64).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/activity/data/local/activity_cache.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:porta/features/activity/presentation/recent_activity_section.dart';
import 'package:porta/features/permissions/data/local/permission_cache.dart';
import 'package:porta/features/permissions/domain/permission_failure.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_server_permissions.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/switchable_activity_server.dart';

void main() {
  late FakeClock clock;
  late SwitchableServer server;
  late FakeServerPermissions permissions;

  AccessEvent event(
    int number, {
    String permissionId = 'perm-1',
    AccessResult result = AccessResult.granted,
    AccessReason? reason,
    int? attempts,
  }) => AccessEvent(
    id: '$number',
    kind: attempts == null
        ? AccessEventKind.receipt
        : AccessEventKind.rateLimitSummary,
    occurredAt: DateTime.utc(2026, 12, 15, 8, number),
    channel: AccessChannel.web,
    result: result,
    reason: reason,
    attemptCount: attempts,
    permissionId: permissionId,
    requestedGateId: 'gate-main',
    requestedGateName: 'Main',
    guestNameSnapshot: permissionId == 'perm-1' ? 'Noa' : 'Dan',
  );

  setUp(() {
    clock = FakeClock();
    server = SwitchableServer();
    permissions = FakeServerPermissions([
      sampleView(),
      sampleView(id: 'perm-2', guestName: 'Dan'),
    ]);
  });

  /// The app over the fake servers; with [loadedBefore] both saved copies
  /// exist, as after an earlier visit to S-02 and S-06.
  Future<AppDependencies> app({bool loadedBefore = false}) async {
    SharedPreferences.setMockInitialValues({});
    final deps = await buildDependencies(
      signedIn: true,
      clock: clock,
      permissionRepository: permissions,
      accessEventRepository: server,
      activityCache: ActivityCache(
        storage: await SharedPreferences.getInstance(),
        clock: clock,
      ),
      savedPermissions: (storage, currentUser) => PermissionCache(
        storage: storage,
        clock: clock,
        currentUser: currentUser,
      ),
    );
    await deps.savedPermissions!.save(
      views: permissions.views,
      timeZone: 'Asia/Jerusalem',
      gateNames: const {'gate-main': 'Main'},
    );
    if (loadedBefore) await deps.activityHistory!.load();
    return deps;
  }

  const details = '/permission/perm-1';
  final section = find.byType(RecentActivitySection);
  Finder inSection(Finder finder) =>
      find.descendant(of: section, matching: finder);
  final mark = inSection(find.byKey(const Key('activity-saved-mark')));

  /// A tall phone, so that the whole of S-04 is built.
  void tallScreen(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1200, 4000)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('AC-06.36 the newest five of seven events show, and "View all '
      'activity" opens S-06 filtered to this permission; Back returns', (
    tester,
  ) async {
    tallScreen(tester);
    server.events = [
      event(9, permissionId: 'perm-2'),
      for (var i = 7; i >= 1; i--) event(i),
    ];
    await pumpAppWith(tester, await app(), initialLocation: details);

    for (final id in ['7', '6', '5', '4', '3']) {
      expect(find.byKey(Key('recent-event-$id')), findsOneWidget);
    }
    for (final id in ['9', '2', '1']) {
      expect(find.byKey(Key('recent-event-$id')), findsNothing);
    }
    // The community's time, and not the guest's name again.
    expect(inSection(find.textContaining('10:07')), findsOneWidget);
    expect(inSection(find.textContaining('Noa')), findsNothing);
    expect(mark, findsNothing);

    await tap(tester, find.byKey(const Key('recent-activity-all')));
    expect(find.byKey(const Key('activity-event-1')), findsOneWidget);
    expect(find.byKey(const Key('activity-event-9')), findsNothing);
    expect(
      tester
          .widget<DropdownButton<String?>>(
            find.byKey(const Key('activity-permission-filter')),
          )
          .value,
      'perm-1',
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(section, findsOneWidget);
  });

  testWidgets('"View all activity" works also when S-04 was opened from S-06, '
      'which keeps its own filter', (tester) async {
    tallScreen(tester);
    server.events = [event(2, permissionId: 'perm-2'), event(1)];
    await pumpAppWith(tester, await app(), initialLocation: '/activity');
    await tap(tester, find.byKey(const Key('activity-event-1')));
    await tap(tester, find.byKey(const Key('recent-activity-all')));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('activity-event-1')), findsOneWidget);
    expect(find.byKey(const Key('activity-event-2')), findsNothing);

    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('activity-event-2')), findsOneWidget);
  });

  testWidgets('the result is text and an icon, with the attempts of a '
      'summary', (tester) async {
    tallScreen(tester);
    server.events = [
      event(
        2,
        result: AccessResult.denied,
        reason: AccessReason.rateLimited,
        attempts: 30,
      ),
      event(1),
    ];
    await pumpAppWith(tester, await app(), initialLocation: details);
    expect(find.text('Denied: too many attempts · 30 attempts'), findsOne);
    expect(inSection(find.byIcon(Icons.block)), findsOneWidget);
    expect(find.text('Granted'), findsOneWidget);
    expect(inSection(find.byIcon(Icons.check_circle_outline)), findsOneWidget);
  });

  testWidgets('AC-06.37 a permission without events says that there is no '
      'activity yet', (tester) async {
    tallScreen(tester);
    server.events = [event(9, permissionId: 'perm-2')];
    await pumpAppWith(tester, await app(), initialLocation: details);
    expect(find.text('No activity yet for this permission.'), findsOneWidget);
    expect(mark, findsNothing);
  });

  testWidgets('AC-06.37 when only the activity fails, the section has its own '
      'Retry and the rest of S-04 works', (tester) async {
    tallScreen(tester);
    server
      ..events = [event(1)]
      ..refusal = const AccessEventsNotAllowedFailure();
    await pumpAppWith(tester, await app(), initialLocation: details);
    expect(find.text('Activity could not be loaded.'), findsOneWidget);
    expect(find.text('Noa'), findsOneWidget);
    expect(find.byKey(const Key('notifyOnEntry')), findsOneWidget);

    server.refusal = null;
    await tap(tester, find.byKey(const Key('recent-activity-retry')));
    expect(find.byKey(const Key('recent-event-1')), findsOneWidget);
    expect(find.text('Activity could not be loaded.'), findsNothing);
  });

  testWidgets('AC-06.38, AC-06.39 without a connection the saved events show '
      'with their time; nothing is sent until Retry', (tester) async {
    tallScreen(tester);
    server.events = [event(9, permissionId: 'perm-2'), event(1)];
    final deps = await app(loadedBefore: true);
    server.offline = true;
    permissions.failWith = const PermissionUnavailableFailure();
    clock.advance(const Duration(minutes: 90));
    await pumpAppWith(tester, deps, initialLocation: details);

    expect(mark, findsOneWidget);
    expect(inSection(find.text('Offline: last updated 11:00')), findsOne);
    expect(find.byKey(const Key('recent-event-1')), findsOneWidget);
    expect(find.byKey(const Key('recent-event-9')), findsNothing);

    // "View all" offline: the same saved rows, filtered and marked.
    await tap(tester, find.byKey(const Key('recent-activity-all')));
    expect(find.byKey(const Key('activity-event-1')), findsOneWidget);
    expect(find.byKey(const Key('activity-event-9')), findsNothing);
    expect(find.byKey(const Key('activity-saved-mark')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Back online, nothing was kept to be sent later.
    final calls = server.calls;
    server
      ..offline = false
      ..events = [event(2), event(1)];
    await tester.pump(const Duration(minutes: 5));
    expect(server.calls, calls);
    await tap(tester, inSection(find.byKey(const Key('activity-retry'))));
    expect(find.byKey(const Key('recent-event-2')), findsOneWidget);
    expect(mark, findsNothing);
  });

  testWidgets('AC-06.38 a saved copy without this permission says that nothing '
      'is saved, not that nobody entered', (tester) async {
    tallScreen(tester);
    server.events = [event(9, permissionId: 'perm-2')];
    final deps = await app(loadedBefore: true);
    server.offline = true;
    await pumpAppWith(tester, deps, initialLocation: details);
    expect(mark, findsOneWidget);
    expect(
      find.text('No activity of this permission is saved on this phone.'),
      findsOneWidget,
    );
    expect(find.text('No activity yet for this permission.'), findsNothing);
  });

  testWidgets('AC-06.38 without any saved copy: the error, that nothing is '
      'saved, and Retry', (tester) async {
    tallScreen(tester);
    final deps = await app();
    server.offline = true;
    await pumpAppWith(tester, deps, initialLocation: details);
    expect(find.text('Activity could not be loaded.'), findsOneWidget);
    expect(
      find.text('No activity of this permission is saved on this phone.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('recent-activity-retry')), findsOneWidget);
    expect(find.text('No activity yet for this permission.'), findsNothing);
    expect(mark, findsNothing);
  });

  testWidgets('scrolling S-04 does not load the section again', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 700)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    server.events = [for (var i = 7; i >= 1; i--) event(i)];
    await pumpAppWith(tester, await app(), initialLocation: details);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('recent-activity-all')),
      200,
      scrollable: scrollable,
    );
    final calls = server.calls;
    await tester.drag(scrollable, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.drag(scrollable, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(server.calls, calls);
  });

  testWidgets('a filter on a permission that is not listed is not shown as '
      '"All permissions"', (tester) async {
    server.events = [event(1)];
    await pumpAppWith(
      tester,
      await app(),
      initialLocation: '/activity?permissionId=perm-unknown',
    );
    expect(find.text('This permission'), findsOneWidget);
    expect(find.text('All permissions'), findsNothing);
    expect(find.text('No activity matches these filters.'), findsOneWidget);
  });

  testWidgets('the section works in Hebrew, right to left, and its heading is '
      'announced as one', (tester) async {
    tallScreen(tester);
    final semantics = tester.ensureSemantics();
    server.events = [event(1)];
    await pumpAppWith(
      tester,
      await app(),
      initialLocation: details,
      locale: const Locale('he'),
    );
    expect(
      tester.getSemantics(find.text('פעילות אחרונה')),
      isSemantics(isHeader: true),
    );
    expect(find.text('לכל הפעילות'), findsOneWidget);
    expect(find.text('אושר'), findsOneWidget);
    expect(Directionality.of(tester.element(section)), TextDirection.rtl);
    semantics.dispose();
  });
}
