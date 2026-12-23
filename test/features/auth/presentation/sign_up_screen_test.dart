import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';

import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/test_device.dart';

Future<void> _fill(
  WidgetTester tester, {
  String name = 'Noa Levi',
  String email = 'noa@example.com',
  String password = 'long-enough-1',
}) async {
  await tester.enterText(find.byType(TextField).at(0), name);
  await tester.enterText(find.byType(TextField).at(1), email);
  await tester.enterText(find.byType(TextField).at(2), password);
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(FilledButton));
  await tester.tap(find.byType(FilledButton));
  await tester.pumpAndSettle();
}

Future<SpyAuthRepository> _openSignUp(WidgetTester tester) async {
  final spy = SpyAuthRepository(TestDevice().openApp());
  await pumpPortaApp(
    tester,
    signedIn: false,
    authRepository: spy,
    initialLocation: AppRoutes.signUpPath,
  );
  return spy;
}

void main() {
  testWidgets('has name, email and password fields and no role or community '
      'input (AC-14.13)', (tester) async {
    await _openSignUp(tester);
    expect(find.byType(TextField), findsNWidgets(3));
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.textContaining('role', findRichText: true), findsNothing);
    expect(find.textContaining('code'), findsNothing);
    expect(find.byType(DropdownButton), findsNothing);
  });

  testWidgets('sign-up creates the account and lands on Home (AC-14.1)', (
    tester,
  ) async {
    final spy = await _openSignUp(tester);
    await _fill(tester);
    await _submit(tester);

    expect(spy.signUpCalls, 1);
    expect(find.text('My permissions'), findsOneWidget);
    final session = await spy.currentSession();
    expect(session!.role, UserRole.resident);
    expect(session.membershipStatus, MembershipStatus.approved);
  });

  testWidgets('the new account can sign in again after sign out', (
    tester,
  ) async {
    final deps = await pumpPortaApp(
      tester,
      signedIn: false,
      initialLocation: AppRoutes.signUpPath,
    );
    await _fill(tester);
    await _submit(tester);
    await deps.session.signOut();
    await tester.pumpAndSettle();
    expect(find.text('My permissions'), findsNothing);

    await tester.enterText(find.byType(TextField).at(0), 'NOA@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'long-enough-1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('My permissions'), findsOneWidget);
  });

  testWidgets('a short password: inline error and no request (AC-14.4)', (
    tester,
  ) async {
    final spy = await _openSignUp(tester);
    await _fill(tester, password: '1234567');
    await _submit(tester);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(spy.signUpCalls, 0);
  });

  testWidgets('an empty name: inline error and no request (AC-14.4)', (
    tester,
  ) async {
    final spy = await _openSignUp(tester);
    await _fill(tester, name: '   ');
    await _submit(tester);
    expect(
      find.text('Enter your full name (up to 80 characters).'),
      findsOneWidget,
    );
    expect(spy.signUpCalls, 0);
  });

  testWidgets('an invalid email: inline error and no request', (tester) async {
    final spy = await _openSignUp(tester);
    await _fill(tester, email: 'not-an-email');
    await _submit(tester);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(spy.signUpCalls, 0);
  });

  testWidgets('all fields empty shows all three errors', (tester) async {
    final spy = await _openSignUp(tester);
    await _submit(tester);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
      find.text('Enter your full name (up to 80 characters).'),
      findsOneWidget,
    );
    expect(spy.signUpCalls, 0);
  });

  testWidgets('a sign-up the server accepted without a session shows the '
      '"check your email" notice, not the unavailable error (#210)', (
    tester,
  ) async {
    final spy = await _openSignUp(tester);
    spy.signUpFailure = const SignUpPendingConfirmation();
    await _fill(tester);
    await _submit(tester);

    expect(
      find.text('Check your email to confirm your address, then sign in.'),
      findsOneWidget,
    );
    expect(find.textContaining('not available'), findsNothing);
    expect(find.textContaining('already has an account'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('My permissions'), findsNothing);

    // The button leads back to sign-in, which starts clean.
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(
      find.text('Check your email to confirm your address, then sign in.'),
      findsNothing,
    );
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('an existing email shows the "already has an account" message '
      '(AC-14.3)', (tester) async {
    final spy = await _openSignUp(tester);
    await _fill(tester, email: ' Resident@Porta.local ');
    await _submit(tester);
    expect(
      find.text('This email already has an account. Sign in instead.'),
      findsOneWidget,
    );
    expect(spy.signUpCalls, 1);
    expect(find.text('My permissions'), findsNothing);
  });

  testWidgets('a fixed error disappears when the user edits and retries', (
    tester,
  ) async {
    await _openSignUp(tester);
    await _fill(tester, password: 'short');
    await _submit(tester);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(2), 'long-enough-1');
    await _submit(tester);
    expect(find.text('Use at least 8 characters.'), findsNothing);
    expect(find.text('My permissions'), findsOneWidget);
  });

  testWidgets('works in Hebrew right to left without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpPortaApp(
      tester,
      signedIn: false,
      locale: const Locale('he'),
      initialLocation: AppRoutes.signUpPath,
    );
    final context = tester.element(find.byType(Scaffold).first);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(find.text('שם מלא'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
