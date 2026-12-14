import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show FilledButton, SizedBox, TextField;
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/data/local/local_session_store.dart';

import '../../../helpers/pump_app.dart';
import '../../../helpers/test_device.dart';

void main() {
  testWidgets('the app reopened over the same storage lands on Home without '
      'signing in (AC-14.6)', (tester) async {
    final device = TestDevice();
    await pumpPortaApp(tester, signedIn: false, device: device);
    await tester.enterText(find.byType(TextField).at(0), residentEmail);
    await tester.enterText(find.byType(TextField).at(1), demoPassword);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('My permissions'), findsOneWidget);

    // "Close" the app: drop the widget tree, the repository and the
    // controller. Only the device storage remains.
    await tester.pumpWidget(const SizedBox());

    // "Reopen": a new repository, a new controller and a new app instance.
    await pumpPortaApp(
      tester,
      signedIn: false,
      device: device,
      initialLocation: AppRoutes.signInPath,
    );
    expect(find.text('My permissions'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a signed-up user is still signed in after a restart', (
    tester,
  ) async {
    final device = TestDevice();
    await pumpPortaApp(
      tester,
      signedIn: false,
      device: device,
      initialLocation: AppRoutes.signUpPath,
    );
    await tester.enterText(find.byType(TextField).at(0), 'Noa Levi');
    await tester.enterText(find.byType(TextField).at(1), 'noa@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'long-enough-1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());

    await pumpPortaApp(tester, signedIn: false, device: device);
    expect(find.text('My permissions'), findsOneWidget);
  });

  testWidgets('an expired session (30 days and a second) shows S-01 '
      '(AC-14.16)', (tester) async {
    final device = TestDevice();
    await device.openApp().signIn(email: residentEmail, password: demoPassword);
    device.clock.advance(const Duration(days: 30, seconds: 1));
    await pumpPortaApp(tester, signedIn: false, device: device);
    expect(find.text('My permissions'), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('at 29 days the session is still valid', (tester) async {
    final device = TestDevice();
    await device.openApp().signIn(email: residentEmail, password: demoPassword);
    device.clock.advance(const Duration(days: 29));
    await pumpPortaApp(tester, signedIn: false, device: device);
    expect(find.text('My permissions'), findsOneWidget);
  });

  testWidgets('unreadable saved session: S-01, no crash (AC-14.12)', (
    tester,
  ) async {
    final device = TestDevice();
    device.sessionStorage.values[LocalSessionStore.storageKey] = '\u0000{{{';
    await pumpPortaApp(tester, signedIn: false, device: device);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a session whose user no longer exists: S-01 (AC-14.14)', (
    tester,
  ) async {
    final device = TestDevice();
    device.sessionStorage.values[LocalSessionStore.storageKey] = jsonEncode({
      'userId': 'deleted-user',
      'lastAuthenticatedAt': device.clock.now().toIso8601String(),
    });
    await pumpPortaApp(tester, signedIn: false, device: device);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('session data edited to claim ADMIN does not open the admin '
      'route (AC-14.14, AC-14.9)', (tester) async {
    final device = TestDevice();
    await device.openApp().signIn(email: residentEmail, password: demoPassword);
    device.sessionStorage.values[LocalSessionStore.storageKey] = jsonEncode({
      'userId': 'user-resident',
      'lastAuthenticatedAt': device.clock.now().toIso8601String(),
      'role': 'admin',
    });
    await pumpPortaApp(
      tester,
      signedIn: false,
      device: device,
      initialLocation: AppRoutes.adminPath,
    );
    expect(find.text('Community admin'), findsNothing);
    expect(find.text('My permissions'), findsWidgets);
  });
}
