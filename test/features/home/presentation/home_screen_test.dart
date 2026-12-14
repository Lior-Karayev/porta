import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_app.dart';

void main() {
  testWidgets('the app starts on Home with the empty state', (tester) async {
    await pumpPortaApp(tester);
    expect(find.text('My permissions'), findsOneWidget);
    expect(find.text('No permissions yet'), findsOneWidget);
    expect(find.text('New permission'), findsOneWidget);
    expect(find.text('Describe in words (AI)'), findsOneWidget);
    expect(find.byTooltip('Sign out'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('Home renders right to left in Hebrew', (tester) async {
    await pumpPortaApp(tester, locale: const Locale('he'));
    final context = tester.element(find.byType(Scaffold).first);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(find.text('עדיין אין הרשאות'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home is left to right in English', (tester) async {
    await pumpPortaApp(tester);
    final context = tester.element(find.byType(Scaffold).first);
    expect(Directionality.of(context), TextDirection.ltr);
  });

  testWidgets('does not overflow on a narrow phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpPortaApp(tester, locale: const Locale('he'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign out returns to the sign-in screen', (tester) async {
    final deps = await pumpPortaApp(tester);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(deps.session.isSignedIn, isFalse);
    expect(find.text('My permissions'), findsNothing);
  });
}
