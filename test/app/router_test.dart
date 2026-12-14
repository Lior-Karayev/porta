import 'package:flutter_test/flutter_test.dart';
import 'package:porta/app/router.dart';

import '../helpers/pump_app.dart';

void main() {
  group('redirectForSession', () {
    test('sends a signed-out user to /sign-in from any other page', () {
      for (final path in [
        AppRoutes.homePath,
        AppRoutes.activityPath,
        AppRoutes.settingsPath,
        AppRoutes.newPermissionPath,
        AppRoutes.describePermissionPath,
      ]) {
        expect(
          redirectForSession(isSignedIn: false, location: path),
          AppRoutes.signInPath,
          reason: path,
        );
      }
    });

    test('keeps a signed-out user on /sign-in', () {
      expect(
        redirectForSession(isSignedIn: false, location: AppRoutes.signInPath),
        isNull,
      );
    });

    test('sends a signed-in user from /sign-in to /home', () {
      expect(
        redirectForSession(isSignedIn: true, location: AppRoutes.signInPath),
        AppRoutes.homePath,
      );
    });

    test('lets a signed-in user stay on other pages', () {
      expect(
        redirectForSession(isSignedIn: true, location: AppRoutes.activityPath),
        isNull,
      );
    });
  });

  group('router in the app', () {
    testWidgets('signed-out start lands on the sign-in screen', (tester) async {
      await pumpPortaApp(tester, signedIn: false);
      expect(find.text('Sign in'), findsWidgets);
      expect(find.text('My permissions'), findsNothing);
    });

    testWidgets('a signed-out user cannot open a deep link', (tester) async {
      await pumpPortaApp(
        tester,
        signedIn: false,
        initialLocation: AppRoutes.settingsPath,
      );
      expect(find.text('Sign in'), findsWidgets);
    });

    testWidgets('signing in moves the user to Home', (tester) async {
      final deps = await pumpPortaApp(tester, signedIn: false);
      deps.session.markSignedIn();
      await tester.pumpAndSettle();
      expect(find.text('My permissions'), findsWidgets);
    });

    testWidgets('signing out moves the user to /sign-in', (tester) async {
      final deps = await pumpPortaApp(tester);
      deps.session.markSignedOut();
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsWidgets);
    });
  });
}
