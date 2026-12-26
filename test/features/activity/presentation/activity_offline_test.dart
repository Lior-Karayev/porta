import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/features/activity/data/activity_reader.dart';
import 'package:porta/features/activity/data/local/activity_cache.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:porta/features/activity/domain/access_event_repository.dart';
import 'package:porta/features/activity/domain/activity_rules.dart';
import 'package:porta/features/activity/presentation/activity_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/pump_app.dart';

/// A server that can be switched [offline]. It counts the calls.
class SwitchableServer implements AccessEventRepository {
  bool offline = false;
  int calls = 0;
  List<AccessEvent> events = const [];

  @override
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  }) async {
    calls++;
    if (offline) throw const AccessEventsUnavailableFailure();
    return filterAccessEvents(
      events,
      permissionId: permissionId,
      result: result,
    );
  }
}

/// Answers each call when the test completes it.
class ManualServer implements AccessEventRepository {
  final List<Completer<List<AccessEvent>>> answers = [];

  @override
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  }) {
    answers.add(Completer());
    return answers.last.future;
  }
}

void main() {
  late FakeClock clock;
  late SwitchableServer server;

  AccessEvent event(String id, String guest, AccessResult result) =>
      AccessEvent(
        id: id,
        kind: AccessEventKind.receipt,
        occurredAt: clock.now(),
        channel: AccessChannel.web,
        result: result,
        reason: result == AccessResult.denied ? AccessReason.suspended : null,
        requestedGateId: 'gate-closed',
        requestedGateName: 'Old gate',
        guestNameSnapshot: guest,
      );

  setUp(() {
    // 09:00 UTC is 11:00 in Asia/Jerusalem.
    clock = FakeClock();
    server = SwitchableServer()
      ..events = [
        event('2', 'Noa', AccessResult.granted),
        event('1', 'Dan', AccessResult.denied),
      ];
  });

  /// The app with [server] behind S-06 and an empty or filled saved copy.
  Future<AppDependencies> app({bool loadedBefore = true}) async {
    SharedPreferences.setMockInitialValues({});
    final cache = ActivityCache(
      storage: await SharedPreferences.getInstance(),
      clock: clock,
    );
    final deps = await buildDependencies(
      signedIn: true,
      clock: clock,
      accessEventRepository: server,
      activityCache: cache,
    );
    if (loadedBefore) await deps.activityHistory!.load();
    return deps;
  }

  final mark = find.byKey(const Key('activity-saved-mark'));

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('AC-06.28, AC-06.29, AC-06.69 offline, the saved rows show with '
      'their time and gate name; Retry replaces them', (tester) async {
    final deps = await app();
    server.offline = true;
    clock.advance(const Duration(minutes: 90));
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    expect(find.text('Offline: last updated 11:00'), findsOneWidget);
    expect(find.text('Noa · Old gate'), findsOneWidget);
    expect(find.text('Dan · Old gate'), findsOneWidget);

    server
      ..offline = false
      ..events = [event('3', 'Gil', AccessResult.granted)];
    await tap(tester, 'activity-retry');
    expect(mark, findsNothing);
    expect(find.text('Gil · Old gate'), findsOneWidget);
    expect(find.text('Noa · Old gate'), findsNothing);
  });

  testWidgets('a copy from an earlier day shows its date', (tester) async {
    final deps = await app();
    server.offline = true;
    clock.advance(const Duration(days: 1));
    await pumpAppWith(tester, deps, initialLocation: '/activity');
    expect(find.text('Offline: last updated 15/12 11:00'), findsOneWidget);
  });

  testWidgets('AC-06.30 offline without a copy: the error, not "No entries '
      'yet"', (tester) async {
    final deps = await app(loadedBefore: false);
    server.offline = true;
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    expect(find.text('Activity could not be loaded.'), findsOneWidget);
    expect(find.byKey(const Key('activity-retry')), findsOneWidget);
    expect(find.textContaining('No entries yet'), findsNothing);
    expect(mark, findsNothing);
  });

  testWidgets('AC-06.31, AC-06.39 the filters work on the saved rows, the mark '
      'stays, and nothing is changed or queued', (tester) async {
    server.events = [event('2', 'Noa', AccessResult.granted)];
    final deps = await app();
    server.offline = true;
    await pumpAppWith(tester, deps, initialLocation: '/activity');

    await tap(tester, 'activity-result-granted');
    expect(find.text('Noa · Old gate'), findsOneWidget);
    expect(mark, findsOneWidget);

    // Offline, the copy already tells that there is a history, so the server
    // is asked once per load (PR256-F4).
    final before = server.calls;
    await tap(tester, 'activity-result-denied');
    expect(server.calls, before + 1);
    expect(find.text('Noa · Old gate'), findsNothing);
    expect(mark, findsOneWidget);
    await tap(tester, 'activity-clear-filters');
    expect(find.text('Noa · Old gate'), findsOneWidget);

    // Back online, nothing is sent until the resident asks.
    final calls = server.calls;
    server.offline = false;
    await tester.pump(const Duration(minutes: 5));
    expect(server.calls, calls);
  });

  testWidgets('a saved empty history is marked too', (tester) async {
    server.events = const [];
    final deps = await app();
    server.offline = true;
    await pumpAppWith(tester, deps, initialLocation: '/activity');
    expect(mark, findsOneWidget);
    expect(find.textContaining('No entries yet'), findsOneWidget);
  });

  testWidgets('the mark works in Hebrew', (tester) async {
    final deps = await app();
    server.offline = true;
    await pumpAppWith(
      tester,
      deps,
      initialLocation: '/activity',
      locale: const Locale('he'),
    );
    expect(find.text('לא מקוון: עודכן לאחרונה ב-11:00'), findsOneWidget);
  });

  test(
    'a slow answer for old filters does not replace the newer one',
    () async {
      final slow = ManualServer();
      final controller = ActivityController(
        history: ActivityReader(
          events: slow,
          currentUser: () => null,
          clock: clock,
        ),
      );
      addTearDown(controller.dispose);
      final first = controller.load();
      final second = controller.selectResult(AccessResult.denied);
      slow.answers[1].complete([event('1', 'Dan', AccessResult.denied)]);
      await second;
      slow.answers[0].complete([event('2', 'Noa', AccessResult.granted)]);
      await first;

      expect(controller.visible.single.guestNameSnapshot, 'Dan');
      expect(controller.state, ActivityViewState.list);
    },
  );
}
