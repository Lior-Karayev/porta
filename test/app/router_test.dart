import 'package:material_ui/material_ui.dart' show TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/domain/app_user.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_device.dart';

void main() {
  group('redirectForSession: an unverified session (QA136-04)', () {
    test('an approved administrator whose copy the server has not confirmed '
        'cannot open the admin page', () {
      expect(
        redirectForSession(
          isSignedIn: true,
          location: AppRoutes.adminPath,
          role: UserRole.admin,
          membershipStatus: MembershipStatus.approved,
          isVerified: false,
        ),
        AppRoutes.homePath,
      );
    });

    test('once verified the same administrator may open it', () {
      expect(
        redirectForSession(
          isSignedIn: true,
          location: AppRoutes.adminPath,
          role: UserRole.admin,
          membershipStatus: MembershipStatus.approved,
        ),
        isNull,
      );
    });

    test(
      'other pages stay open while unverified (offline never signs out)',
      () {
        expect(
          redirectForSession(
            isSignedIn: true,
            location: AppRoutes.homePath,
            role: UserRole.resident,
            membershipStatus: MembershipStatus.approved,
            isVerified: false,
          ),
          isNull,
        );
      },
    );
  });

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

    test('while a reset link has taken over S-01, a signed-out user is held '
        'on /sign-in, also from the sign-up page', () {
      expect(
        redirectForSession(
          isSignedIn: false,
          location: AppRoutes.signUpPath,
          recoveryActive: true,
        ),
        AppRoutes.signInPath,
      );
      expect(
        redirectForSession(
          isSignedIn: false,
          location: AppRoutes.signInPath,
          recoveryActive: true,
        ),
        isNull,
      );
      // Without a link the sign-up page stays reachable.
      expect(
        redirectForSession(isSignedIn: false, location: AppRoutes.signUpPath),
        isNull,
      );
    });

    test('a signed-in user is never held by the recovery flag', () {
      expect(
        redirectForSession(
          isSignedIn: true,
          location: AppRoutes.signInPath,
          recoveryActive: true,
          membershipStatus: MembershipStatus.approved,
        ),
        AppRoutes.homePath,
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

    test('lets an approved administrator open the admin page', () {
      expect(
        redirectForSession(
          isSignedIn: true,
          role: UserRole.admin,
          membershipStatus: MembershipStatus.approved,
          location: AppRoutes.adminPath,
        ),
        isNull,
      );
    });

    test('the role grants nothing unless the status is approved: an '
        'administrator who is not approved is refused the admin page', () {
      for (final status in [
        MembershipStatus.none,
        MembershipStatus.pending,
        MembershipStatus.rejected,
        MembershipStatus.removed,
        null,
      ]) {
        final target = status == MembershipStatus.none
            ? AppRoutes.noCommunityPath
            : AppRoutes.homePath;
        expect(
          redirectForSession(
            isSignedIn: true,
            role: UserRole.admin,
            membershipStatus: status,
            location: AppRoutes.adminPath,
          ),
          target,
          reason: '$status',
        );
      }
    });

    test('a signed-in user with status none is sent to the landing state '
        'from every page (AC-14.40)', () {
      for (final path in [
        AppRoutes.homePath,
        AppRoutes.activityPath,
        AppRoutes.settingsPath,
        AppRoutes.newPermissionPath,
        AppRoutes.adminPath,
        AppRoutes.signInPath,
        AppRoutes.signUpPath,
      ]) {
        expect(
          redirectForSession(
            isSignedIn: true,
            role: UserRole.resident,
            membershipStatus: MembershipStatus.none,
            location: path,
          ),
          AppRoutes.noCommunityPath,
          reason: path,
        );
      }
      expect(
        redirectForSession(
          isSignedIn: true,
          role: UserRole.resident,
          membershipStatus: MembershipStatus.none,
          location: AppRoutes.noCommunityPath,
        ),
        isNull,
      );
    });

    test('nobody else may stay on the landing state, and a signed-out user '
        'is sent to /sign-in from it', () {
      for (final status in [
        MembershipStatus.pending,
        MembershipStatus.approved,
        MembershipStatus.rejected,
        MembershipStatus.removed,
        null,
      ]) {
        expect(
          redirectForSession(
            isSignedIn: true,
            membershipStatus: status,
            location: AppRoutes.noCommunityPath,
          ),
          AppRoutes.homePath,
          reason: '$status',
        );
      }
      expect(
        redirectForSession(
          isSignedIn: false,
          location: AppRoutes.noCommunityPath,
        ),
        AppRoutes.signInPath,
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

  group('redirectForSession with P-F01.3 (AC-10.6, AC-10.14)', () {
    String? redirect(MembershipStatus status, String location) =>
        redirectForSession(
          isSignedIn: true,
          location: location,
          role: UserRole.resident,
          membershipStatus: status,
          withMembership: true,
        );

    for (final status in MembershipStatus.values.where(
      (status) => status != MembershipStatus.approved,
    )) {
      test('${status.name} is held on the landing page', () {
        for (final path in [
          AppRoutes.homePath,
          AppRoutes.adminPath,
          AppRoutes.activityPath,
          AppRoutes.signInPath,
        ]) {
          expect(redirect(status, path), AppRoutes.noCommunityPath);
        }
        expect(redirect(status, AppRoutes.noCommunityPath), isNull);
      });
    }

    test('an approved member is moved off the landing page', () {
      expect(
        redirect(MembershipStatus.approved, AppRoutes.noCommunityPath),
        AppRoutes.homePath,
      );
    });
  });
}
