import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/core/config/app_config.dart';

import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/test_device.dart';

Future<void> _enter(
  WidgetTester tester, {
  String? email,
  String? password,
}) async {
  if (email != null) {
    await tester.enterText(find.byType(TextField).at(0), email);
  }
  if (password != null) {
    await tester.enterText(find.byType(TextField).at(1), password);
  }
}

Future<void> _tapSignIn(WidgetTester tester) async {
  await tester.tap(find.byType(FilledButton));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the email and password fields and the sign-in button', (
    tester,
  ) async {
    await pumpPortaApp(tester, signedIn: false);
    expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.text('New here? Create an account'), findsOneWidget);
  });

  testWidgets('the email and password fields are left to right', (
    tester,
  ) async {
    await pumpPortaApp(tester, signedIn: false, locale: const Locale('he'));
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.textDirection, TextDirection.ltr);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a seeded resident signs in and lands on Home (AC-14.5)', (
    tester,
  ) async {
    final deps = await pumpPortaApp(tester, signedIn: false);
    await _enter(tester, email: residentEmail, password: demoPassword);
    await _tapSignIn(tester);

    expect(deps.session.isSignedIn, isTrue);
    expect(find.text('My permissions'), findsOneWidget);
    expect(find.text('No permissions yet'), findsOneWidget);
  });

  testWidgets('wrong password: generic message, stays on S-01 (AC-14.2)', (
    tester,
  ) async {
    final deps = await pumpPortaApp(tester, signedIn: false);
    await _enter(tester, email: residentEmail, password: 'wrong-password');
    await _tapSignIn(tester);

    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    expect(deps.session.isSignedIn, isFalse);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('unknown email shows the same message as a wrong password', (
    tester,
  ) async {
    await pumpPortaApp(tester, signedIn: false);
    await _enter(tester, email: 'nobody@example.com', password: demoPassword);
    await _tapSignIn(tester);
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty fields: inline errors and no request (AC-14.10)', (
    tester,
  ) async {
    final spy = SpyAuthRepository(TestDevice().openApp());
    await pumpPortaApp(tester, signedIn: false, authRepository: spy);
    await _tapSignIn(tester);

    expect(find.text('This field is required.'), findsNWidgets(2));
    expect(spy.signInCalls, 0);

    await _enter(tester, email: residentEmail);
    await _tapSignIn(tester);
    expect(find.text('This field is required.'), findsOneWidget);
    expect(spy.signInCalls, 0);

    await _enter(tester, email: '   ', password: demoPassword);
    await _tapSignIn(tester);
    expect(find.text('This field is required.'), findsOneWidget);
    expect(spy.signInCalls, 0);
  });

  testWidgets('while a request runs the button is disabled: one request '
      '(AC-14.11)', (tester) async {
    final backend = FakeBackendAuthRepository();
    final deps = await pumpPortaApp(
      tester,
      signedIn: false,
      authRepository: backend,
    );
    await _enter(
      tester,
      email: FakeBackendAuthRepository.residentEmail,
      password: FakeBackendAuthRepository.password,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pump(); // request in flight (the fake takes 10 ms)

    expect(deps.session.isBusy, isTrue);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(backend.signInCalls, 1);
    expect(deps.session.isSignedIn, isTrue);
  });

  testWidgets('a storage failure shows a message and does not crash', (
    tester,
  ) async {
    final device = TestDevice();
    device.userStorage.values['porta.users.v1'] = '{broken';
    await pumpPortaApp(tester, signedIn: false, device: device);
    await _enter(tester, email: residentEmail, password: demoPassword);
    await _tapSignIn(tester);
    expect(
      find.text('Sign-in is not available right now. Please try again.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the error is shown in Hebrew too', (tester) async {
    await pumpPortaApp(tester, signedIn: false, locale: const Locale('he'));
    await _enter(tester, email: residentEmail, password: 'wrong-password');
    await _tapSignIn(tester);
    expect(find.text('האימייל או הסיסמה שגויים.'), findsOneWidget);
  });

  testWidgets('"Create an account" opens the sign-up screen and back', (
    tester,
  ) async {
    await pumpPortaApp(tester, signedIn: false);
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Full name'), findsOneWidget);
    await tester.tap(find.text('Already have an account? Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('New here? Create an account'), findsOneWidget);
  });

  group('debug sign-in shortcut (development build only)', () {
    testWidgets('is hidden by default', (tester) async {
      await pumpPortaApp(tester, signedIn: false);
      expect(
        find.text('Continue without signing in (debug only)'),
        findsNothing,
      );
      expect(find.textContaining('porta-demo'), findsNothing);
    });

    testWidgets('signs in the demo resident through the real repository', (
      tester,
    ) async {
      final deps = await pumpPortaApp(
        tester,
        signedIn: false,
        config: const AppConfig(debugShortcutsEnabled: true),
        debugCredentials: (email: residentEmail, password: demoPassword),
      );
      await tester.ensureVisible(
        find.text('Continue without signing in (debug only)'),
      );
      await tester.tap(find.text('Continue without signing in (debug only)'));
      await tester.pumpAndSettle();
      expect(deps.session.session!.userId, 'user-resident');
      expect(find.text('No permissions yet'), findsOneWidget);
    });
  });
}
