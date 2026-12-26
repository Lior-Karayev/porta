import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/features/activity/domain/notification_settings.dart';
import 'package:porta/features/activity/domain/notification_settings_failure.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:porta/features/activity/domain/access_event_repository.dart';
import 'package:porta/features/activity/domain/activity_rules.dart';
import 'package:porta/features/permissions/domain/permission.dart';
import 'package:porta/features/permissions/domain/permission_view.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/pump_app.dart';

/// Fails the first [failures] reads as if offline, then returns [events].
class FlakyEvents implements AccessEventRepository {
  FlakyEvents({required this.failures, this.events = const []});

  int failures;
  final List<AccessEvent> events;

  @override
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  }) async {
    if (failures > 0) {
      failures--;
      throw const AccessEventsUnavailableFailure();
    }
    return filterAccessEvents(
      events,
      permissionId: permissionId,
      result: result,
    );
  }
}

/// A row of the history whose title is [title], for example "Noa · Main".
Finder row(String title) =>
    find.descendant(of: find.byType(ListTile), matching: find.text(title));

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A switch whose value cannot be read (offline).
class _UnreadableSettings implements NotificationSettings {
  @override
  Future<bool> allEntriesOn() async =>
      throw const NotificationSettingsUnavailableFailure();

  @override
  Future<void> setAllEntries(bool on) async =>
      throw const NotificationSettingsUnavailableFailure();
}

void main() {
  late FakeClock clock;

  setUp(() => clock = FakeClock());

  /// Builds the app with P-F05 and two permissions: Noa (active now) and
  /// Dan (cancelled).
  Future<(AppDependencies, PermissionView, PermissionView)> withGuests({
    NotificationSettings? notificationSettings,
  }) async {
    final deps = await buildDependencies(
      signedIn: true,
      withActivity: true,
      notificationSettings: notificationSettings,
      clock: clock,
    );
    final permissions = deps.permissionRepository!;
    final noa = await permissions.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: 'Noa',
        gateId: 'gate-main',
        validFrom: clock.now().subtract(const Duration(hours: 1)),
        validUntil: clock.now().add(const Duration(hours: 3)),
      ),
      clientRequestId: 'request-noa',
    );
    final created = await permissions.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: 'Dan',
        gateId: 'gate-main',
        validFrom: clock.now().add(const Duration(hours: 1)),
        validUntil: clock.now().add(const Duration(hours: 5)),
      ),
      clientRequestId: 'request-dan',
    );
    final dan = await permissions.cancelPermission(created.id);
    return (deps, noa, dan);
  }

  testWidgets('AC-06.3 with no events, Activity explains what will appear', (
    tester,
  ) async {
    await pumpPortaApp(
      tester,
      withActivity: true,
      clock: clock,
      initialLocation: '/activity',
    );
    expect(
      find.text(
        'No entries yet. Activity appears here after your guests use their '
        'invitations.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('AC-06.1 a granted entry is at the top with time, guest, gate '
      'and "Granted"', (tester) async {
    final (deps, noa, dan) = await withGuests();
    final recorder = deps.demoAccessEventRecorder!;
    await recorder.recordEntryAttempt(dan);
    clock.advance(const Duration(minutes: 1));
    await recorder.recordEntryAttempt(noa);
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    final noaTop = tester.getTopLeft(row('Noa · Main')).dy;
    final danTop = tester.getTopLeft(row('Dan · Main')).dy;
    expect(noaTop, lessThan(danTop));
    // 09:01 UTC is 11:01 in Asia/Jerusalem.
    expect(find.textContaining('11:01 · Granted'), findsOneWidget);
  });

  testWidgets('AC-06.5 a request on a cancelled permission is one Denied row '
      'with the reason', (tester) async {
    final (deps, _, dan) = await withGuests();
    await deps.demoAccessEventRecorder!.recordEntryAttempt(dan);
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    expect(row('Dan · Main'), findsOneWidget);
    expect(find.textContaining('Denied: permission cancelled'), findsOneWidget);
  });

  testWidgets('AC-06.8 a burst is shown as one row with its attempts', (
    tester,
  ) async {
    final (deps, noa, _) = await withGuests();
    await deps.demoAccessEventRecorder!.recordRateLimitBurst(noa);
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    expect(row('Noa · Main'), findsOneWidget);
    expect(
      find.textContaining('Denied: too many attempts · 30 attempts'),
      findsOneWidget,
    );
  });

  testWidgets('AC-06.4 and AC-06.15 filters by result and permission; '
      'nothing matching offers "Clear filters"', (tester) async {
    final (deps, noa, dan) = await withGuests();
    final recorder = deps.demoAccessEventRecorder!;
    await recorder.recordEntryAttempt(noa);
    await recorder.recordEntryAttempt(dan);
    await pumpAppWith(tester, deps, initialLocation: '/activity');
    expect(row('Noa · Main'), findsOneWidget);
    expect(row('Dan · Main'), findsOneWidget);

    await tapOn(tester, find.byKey(const Key('activity-result-denied')));
    expect(row('Dan · Main'), findsOneWidget);
    expect(row('Noa · Main'), findsNothing);

    // Noa's permission and "Denied": nothing matches.
    await tapOn(tester, find.byKey(const Key('activity-permission-filter')));
    await tester.tap(find.text('Noa · Main').last);
    await tester.pumpAndSettle();
    expect(find.text('No activity matches these filters.'), findsOneWidget);

    await tapOn(tester, find.byKey(const Key('activity-clear-filters')));
    expect(row('Noa · Main'), findsOneWidget);
    expect(row('Dan · Main'), findsOneWidget);
  });

  testWidgets('AC-06.14 a failed load shows an error with Retry and no old '
      'list; Retry loads the history', (tester) async {
    final flaky = FlakyEvents(
      failures: 1,
      events: [
        AccessEvent(
          id: 'event-1',
          kind: AccessEventKind.receipt,
          occurredAt: clock.now(),
          channel: AccessChannel.web,
          result: AccessResult.granted,
          permissionId: 'permission-1',
          requestedGateId: 'gate-main',
          guestNameSnapshot: 'Noa',
        ),
      ],
    );
    await pumpPortaApp(
      tester,
      clock: clock,
      accessEventRepository: flaky,
      initialLocation: '/activity',
    );

    expect(find.text('Activity could not be loaded.'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);

    await tapOn(tester, find.byKey(const Key('activity-retry')));
    expect(find.text('Activity could not be loaded.'), findsNothing);
    expect(row('Noa · Main'), findsOneWidget);
    expect(find.textContaining('· Granted'), findsOneWidget);
  });

  testWidgets('AC-06.24, AC-06.63 a row shows the gate name that came with the '
      'event, and never a gate ID', (tester) async {
    AccessEvent event(String id, String guest, String gate, String? name) =>
        AccessEvent(
          id: id,
          kind: AccessEventKind.receipt,
          occurredAt: clock.now(),
          channel: AccessChannel.web,
          result: AccessResult.denied,
          reason: AccessReason.gateNotAllowed,
          requestedGateId: gate,
          requestedGateName: name,
          guestNameSnapshot: guest,
        );
    final deps = await buildDependencies(
      signedIn: true,
      withActivity: true,
      clock: clock,
      accessEventRepository: FlakyEvents(
        failures: 0,
        events: [
          event('1', 'Noa', 'gate-closed', 'Old gate'),
          event('2', 'Dan', 'gate-crafted', null),
          event('3', 'Gil', 'gate-main', null),
        ],
      ),
    );
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    expect(row('Noa · Old gate'), findsOneWidget);
    expect(row('Dan'), findsOneWidget);
    expect(row('Gil · Main'), findsOneWidget);
    expect(find.textContaining('gate-'), findsNothing);
  });

  testWidgets('tapping an entry opens its permission (S-04)', (tester) async {
    final (deps, noa, _) = await withGuests();
    await deps.demoAccessEventRecorder!.recordEntryAttempt(noa);
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    await tapOn(tester, row('Noa · Main'));
    expect(find.text('Permission'), findsOneWidget);
  });

  testWidgets('demo: "Simulate entry" records a granted entry and shows the '
      'demo notification (FR-29)', (tester) async {
    final (deps, noa, _) = await withGuests();
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    await tapOn(tester, find.byKey(const Key('activity-simulate')));
    await tapOn(tester, find.byKey(Key('simulate-permission-${noa.id}')));
    await tester.tap(find.byKey(const Key('simulate-entry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('Demo notification: Noa entered via Main'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(row('Noa · Main'), findsOneWidget);
  });

  testWidgets('AC-06.11 with entry notifications off, the entry is recorded '
      'but no notification is shown', (tester) async {
    final (deps, noa, _) = await withGuests();
    await deps.notificationSettings!.setAllEntries(false);
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    await tapOn(tester, find.byKey(const Key('activity-simulate')));
    await tapOn(tester, find.byKey(Key('simulate-permission-${noa.id}')));
    await tapOn(tester, find.byKey(const Key('simulate-entry')));

    expect(find.textContaining('Demo notification'), findsNothing);
    expect(row('Noa · Main'), findsOneWidget);
  });

  testWidgets('demo: when the switch cannot be read, the entry is recorded and '
      'listed without a demo message (P-F05.4 §11)', (tester) async {
    final (deps, noa, _) = await withGuests(
      notificationSettings: _UnreadableSettings(),
    );
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    await tapOn(tester, find.byKey(const Key('activity-simulate')));
    await tapOn(tester, find.byKey(Key('simulate-permission-${noa.id}')));
    await tapOn(tester, find.byKey(const Key('simulate-entry')));

    expect(find.byType(SnackBar), findsNothing);
    expect(row('Noa · Main'), findsOneWidget);
  });

  testWidgets('S-12: the switch turns all entry notifications off and on', (
    tester,
  ) async {
    final deps = await pumpPortaApp(
      tester,
      withActivity: true,
      clock: clock,
      initialLocation: '/settings',
    );
    final settings = deps.notificationSettings!;
    expect(find.text('Entry notifications'), findsOneWidget);
    expect(await settings.allEntriesOn(), isTrue);

    await tapOn(tester, find.byKey(const Key('entry-notifications-switch')));
    expect(await settings.allEntriesOn(), isFalse);

    await tapOn(tester, find.byKey(const Key('entry-notifications-switch')));
    expect(await settings.allEntriesOn(), isTrue);
  });

  testWidgets('Activity works in Hebrew', (tester) async {
    await pumpPortaApp(
      tester,
      withActivity: true,
      clock: clock,
      locale: const Locale('he'),
      initialLocation: '/activity',
    );
    expect(
      find.text(
        'עדיין אין כניסות. הפעילות תופיע כאן אחרי שהאורחים ישתמשו בהזמנות שלהם.',
      ),
      findsOneWidget,
    );
  });
}
