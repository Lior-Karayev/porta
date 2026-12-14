import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/router.dart';

import '../../../helpers/pump_app.dart';
import '../../../helpers/test_device.dart';

void main() {
  testWidgets('Settings shows who is signed in and a Sign out action', (
    tester,
  ) async {
    await pumpPortaApp(tester, initialLocation: AppRoutes.settingsPath);
    expect(find.text('Signed in as Dana Demo'), findsOneWidget);
    expect(find.text(residentEmail), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('Sign out removes the session and shows S-01; Back does not '
      'return to a protected screen (AC-14.7)', (tester) async {
    final device = TestDevice();
    final deps = await pumpPortaApp(
      tester,
      device: device,
      initialLocation: AppRoutes.settingsPath,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(deps.session.isSignedIn, isFalse);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(device.sessionStorage.values, isEmpty);

    // Android Back button: nothing protected is left behind the sign-in.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('My permissions'), findsNothing);
    expect(find.text('Signed in as Dana Demo'), findsNothing);
  });

  testWidgets('after Sign out the saved session is gone on the next start', (
    tester,
  ) async {
    final device = TestDevice();
    await pumpPortaApp(
      tester,
      device: device,
      initialLocation: AppRoutes.settingsPath,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());

    await pumpPortaApp(tester, signedIn: false, device: device);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('Settings works in Hebrew', (tester) async {
    await pumpPortaApp(
      tester,
      locale: const Locale('he'),
      initialLocation: AppRoutes.settingsPath,
    );
    expect(find.text('התנתקות'), findsOneWidget);
    expect(find.text('מחוברים בתור Dana Demo'), findsOneWidget);
  });
}
