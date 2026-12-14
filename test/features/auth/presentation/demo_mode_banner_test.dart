import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/router.dart';

import '../../../helpers/pump_app.dart';

void main() {
  const label = 'Demo Mode';

  testWidgets('S-01 shows the Demo Mode label as text (AC-14.18)', (
    tester,
  ) async {
    await pumpPortaApp(tester, signedIn: false);
    expect(find.text(label), findsOneWidget);
  });

  testWidgets('the sign-up screen shows it too', (tester) async {
    await pumpPortaApp(
      tester,
      signedIn: false,
      initialLocation: AppRoutes.signUpPath,
    );
    expect(find.text(label), findsOneWidget);
  });

  testWidgets('S-02 shows the Demo Mode label', (tester) async {
    await pumpPortaApp(tester);
    expect(find.text(label), findsOneWidget);
  });

  testWidgets('it has a screen-reader label', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPortaApp(tester, signedIn: false);
    expect(
      find.bySemanticsLabel(RegExp('^Demo Mode\\. This is a demonstration')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('it is absent when the build has no local backend', (
    tester,
  ) async {
    await pumpPortaApp(tester, signedIn: false, isDemoMode: false);
    expect(find.text(label), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pumpPortaApp(tester, isDemoMode: false);
    expect(find.text(label), findsNothing);
  });

  testWidgets('it is shown in Hebrew', (tester) async {
    await pumpPortaApp(tester, signedIn: false, locale: const Locale('he'));
    expect(find.text('מצב הדגמה'), findsOneWidget);
  });
}
