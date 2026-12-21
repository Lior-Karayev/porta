// The app-wide offline banner (NFR-14, #155): it appears when the server
// cannot be reached, shows the last time it was, never blocks anything, and
// goes away when the connection returns.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/router.dart';
import 'package:porta/core/connectivity/connectivity_monitor.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/pump_app.dart';

class _Net {
  bool online = true;
  Future<bool> probe() async => online;
}

Future<void> _wait(WidgetTester tester, int seconds) async {
  // Whole seconds, so the 30 s interval and the 5 s retry both fire.
  for (var i = 0; i < seconds; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  late _Net net;
  late FakeClock clock;
  late ConnectivityMonitor monitor;

  setUp(() {
    net = _Net();
    clock = FakeClock(DateTime(2026, 12, 22, 14, 32));
    monitor = ConnectivityMonitor(probe: net.probe, clock: clock);
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    bool signedIn = true,
    Locale locale = const Locale('en'),
    String initialLocation = AppRoutes.homePath,
  }) async {
    await pumpPortaApp(
      tester,
      signedIn: signedIn,
      connectivity: monitor,
      isDemoMode: false,
      locale: locale,
      initialLocation: initialLocation,
    );
  }

  testWidgets('online: no banner', (tester) async {
    await pumpApp(tester);
    expect(find.textContaining('Offline'), findsNothing);
    expect(find.text('My permissions'), findsOneWidget);
  });

  testWidgets('going offline shows "Offline: last updated hh:mm" with the last '
      'time the server answered, and coming back online hides it', (
    tester,
  ) async {
    await pumpApp(tester);
    net.online = false;
    clock.advance(const Duration(minutes: 20));
    await _wait(tester, 40);

    expect(find.text('Offline: last updated 14:32'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);

    net.online = true;
    await _wait(tester, 6);
    expect(find.textContaining('Offline'), findsNothing);
  });

  testWidgets('the banner never blocks: cached reads stay on screen and '
      'navigation still works', (tester) async {
    await pumpApp(tester);
    net.online = false;
    await _wait(tester, 40);
    expect(find.textContaining('Offline'), findsOneWidget);

    // The home content is still there, and the tabs still respond.
    expect(find.text('My permissions'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline'), findsOneWidget);
    expect(find.text('Settings'), findsWidgets);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('My permissions'), findsOneWidget);
  });

  testWidgets('typed text survives the banner appearing and disappearing '
      '(entered data is kept)', (tester) async {
    await pumpApp(tester, signedIn: false, initialLocation: '/sign-in');
    await tester.enterText(find.byType(TextField).at(0), 'dana@example.com');

    net.online = false;
    await _wait(tester, 40);
    expect(find.textContaining('Offline'), findsOneWidget);
    expect(find.text('dana@example.com'), findsOneWidget);

    net.online = true;
    await _wait(tester, 6);
    expect(find.textContaining('Offline'), findsNothing);
    expect(find.text('dana@example.com'), findsOneWidget);
  });

  testWidgets('the banner is above sign-in too (S-01 is not exempt)', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: false, initialLocation: '/sign-in');
    net.online = false;
    await _wait(tester, 40);
    expect(find.textContaining('Offline'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('starting offline: the banner says only "Offline"', (
    tester,
  ) async {
    net.online = false;
    await pumpApp(tester);
    await _wait(tester, 10);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.textContaining('last updated'), findsNothing);
  });

  testWidgets('Hebrew, right to left: text, icon on the start side, no '
      'overflow', (tester) async {
    await pumpApp(tester, locale: const Locale('he'));
    net.online = false;
    await _wait(tester, 40);

    expect(find.text('לא מקוון: עודכן לאחרונה ב-14:32'), findsOneWidget);
    final icon = tester.getTopRight(find.byIcon(Icons.cloud_off_outlined));
    final text = tester.getTopRight(find.textContaining('לא מקוון'));
    expect(icon.dx, greaterThan(text.dx), reason: 'icon first in RTL');
    expect(tester.takeException(), isNull);
  });

  testWidgets('200% font: no overflow, the banner grows', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    net.online = false;
    await _wait(tester, 40);
    expect(find.textContaining('Offline'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('it is announced to screen readers and is not colour alone', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    net.online = false;
    await _wait(tester, 40);

    // One live-region node carries the whole sentence, so a screen reader
    // announces it when it appears.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.liveRegion == true &&
            w.properties.label == 'Offline: last updated 14:32',
      ),
      findsOneWidget,
    );
    // Icon plus words carry the meaning.
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    handle.dispose();
  });

  testWidgets('with no monitor (Demo Mode) there is never a banner', (
    tester,
  ) async {
    await pumpPortaApp(tester, signedIn: true);
    await _wait(tester, 60);
    expect(find.textContaining('Offline'), findsNothing);
  });
}
