import 'package:material_ui/material_ui.dart' show TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/domain/app_user.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_device.dart';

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

    test('lets a signed-out user open the sign-up page', () {
      expect(
        redirectForSession(isSignedIn: false, location: AppRoutes.signUpPath),
        isNull,
      );
    });

    test('sends a signed-in user from /sign-up to /home', () {
      expect(
        redirectForSession(isSignedIn: true, location: AppRoutes.signUpPath),
        AppRoutes.homePath,
      );
    });

    test('sends a signed-out user from the admin page to /sign-in', () {
      expect(
        redirectForSession(isSignedIn: false, location: AppRoutes.adminPath),
        AppRoutes.signInPath,
      );
    });

    test('refuses the admin page to a resident (AC-14.9)', () {
      expect(
        redirectForSession(
          isSignedIn: true,
          role: UserRole.resident,
          location: AppRoutes.adminPath,
        ),
        AppRoutes.homePath,
      );
    });

    test('refuses the admin page when the role is unknown', () {
      expect(
        redirectForSession(isSignedIn: true, location: AppRoutes.adminPath),
        AppRoutes.homePath,
      );
    });

    test('lets an administrator open the admin page', () {
      expect(
        redirectForSession(
          isSignedIn: true,
          role: UserRole.admin,
          location: AppRoutes.adminPath,
        ),
        isNull,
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

    testWidgets('a signed-out user cannot open a deep link (AC-14.8)', (
      tester,
    ) async {
      for (final path in [
        AppRoutes.homePath,
        AppRoutes.settingsPath,
        AppRoutes.newPermissionPath,
        AppRoutes.adminPath,
      ]) {
        await pumpPortaApp(tester, signedIn: false, initialLocation: path);
        expect(find.text('Sign in'), findsWidgets, reason: path);
        expect(find.byType(TextField), findsNWidgets(2), reason: path);
      }
    });

    testWidgets('signing in moves the user to Home', (tester) async {
      final deps = await pumpPortaApp(tester, signedIn: false);
      await deps.authRepository.signIn(
        email: residentEmail,
        password: demoPassword,
      );
      await tester.pumpAndSettle();
      expect(find.text('My permissions'), findsWidgets);
    });

    testWidgets('signing out moves the user to /sign-in', (tester) async {
      final deps = await pumpPortaApp(tester);
      await deps.session.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsWidgets);
    });

    testWidgets('a resident who opens the admin route stays on Home '
        '(AC-14.9)', (tester) async {
      await pumpPortaApp(tester, initialLocation: AppRoutes.adminPath);
      expect(find.text('Community admin'), findsNothing);
      expect(find.text('My permissions'), findsWidgets);
    });

    testWidgets('an administrator can open the admin route', (tester) async {
      final device = TestDevice();
      final earlier = device.openApp();
      await earlier.signIn(email: adminEmail, password: demoPassword);
      await pumpPortaApp(
        tester,
        device: device,
        signedIn: false, // restored from the saved session
        initialLocation: AppRoutes.adminPath,
      );
      expect(find.text('Community admin'), findsWidgets);
    });
  });
}
