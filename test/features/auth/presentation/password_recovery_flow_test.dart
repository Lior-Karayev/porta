// S-01 password-recovery sub-states (P-F01.2 slice 2, #83): AC-14.34 to
// AC-14.38 as widget tests, first over the fake backend repository, then once
// through the real Supabase adapter over the fake port.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/recovery_link.dart';

import '../../../helpers/fake_auth_port.dart';
import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_recovery_link_source.dart';
import '../../../helpers/pump_app.dart';

final _link = Uri.parse('il.ac.kinneret.porta://recovery-callback/?code=x');

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _pumpBackend(
  WidgetTester tester, {
  required FakeBackendAuthRepository auth,
  required FakeRecoveryLinkSource links,
  bool isDemoMode = false,
  Locale locale = const Locale('en'),
  String initialLocation = AppRoutes.signInPath,
}) async {
  addTearDown(links.close);
  await pumpPortaApp(
    tester,
    signedIn: false,
    authRepository: auth,
    isDemoMode: isDemoMode,
    recoveryLinks: links,
    locale: locale,
    initialLocation: initialLocation,
  );
}

void main() {
  late FakeBackendAuthRepository auth;
  late FakeRecoveryLinkSource links;

  setUp(() {
    auth = FakeBackendAuthRepository()..latency = null;
    links = FakeRecoveryLinkSource();
  });

  group('the Forgot password link', () {
    testWidgets('is on S-01 for a backend and opens the email form', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      expect(find.text('Forgot password?'), findsOneWidget);
      // Sign-in keeps its single filled button.
      expect(find.byType(FilledButton), findsOneWidget);

      await _tapText(tester, 'Forgot password?');

      expect(find.text('Reset password'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
      expect(find.text('Send reset link'), findsOneWidget);
    });

    testWidgets('is not offered in Demo Mode (no mail server there)', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links, isDemoMode: true);
      expect(find.text('Forgot password?'), findsNothing);
    });

    testWidgets('"Back to sign in" returns to the sign-in form', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      await _tapText(tester, 'Back to sign in');
      expect(find.text('Sign in'), findsWidgets);
      expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    });
  });

  group('requesting a reset (AC-14.34, AC-14.35)', () {
    testWidgets('shows the neutral confirmation naming the address', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      await tester.enterText(find.byType(TextField), 'resident@example.com');
      await _tapText(tester, 'Send reset link');

      expect(auth.resetRequests, ['resident@example.com']);
      expect(
        find.text(
          'If an account exists for resident@example.com, a reset link is '
          'on its way. Open it on this device.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an unknown address gets exactly the same confirmation', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      await tester.enterText(find.byType(TextField), 'nobody@example.com');
      await _tapText(tester, 'Send reset link');
      expect(
        find.textContaining('If an account exists for nobody@example.com'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.error_outline), findsNothing);
    });

    testWidgets('a malformed address shows an inline error and makes no '
        'request', (tester) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      await tester.enterText(find.byType(TextField), 'not-an-email');
      await _tapText(tester, 'Send reset link');

      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(auth.resetRequests, isEmpty);
    });

    testWidgets('a rate limit says try again later, never the server text', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      auth.nextResetError = const AuthRateLimitedFailure(
        detail: 'email rate limit exceeded',
      );
      await tester.enterText(find.byType(TextField), 'a@example.com');
      await _tapText(tester, 'Send reset link');

      expect(
        find.text('Too many attempts. Please try again later.'),
        findsOneWidget,
      );
      expect(find.textContaining('email rate limit'), findsNothing);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });

    testWidgets('a network failure is reported, not hidden behind the '
        'confirmation', (tester) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      auth.nextResetError = const AuthUnavailableFailure();
      await tester.enterText(find.byType(TextField), 'a@example.com');
      await _tapText(tester, 'Send reset link');
      expect(
        find.text('Sign-in is not available right now. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('reset link is on its way'), findsNothing);
    });

    testWidgets('"Use another address" returns to the email form', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      await tester.enterText(find.byType(TextField), 'a@example.com');
      await _tapText(tester, 'Send reset link');
      await _tapText(tester, 'Use another address');
      expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
    });
  });

  group('the reset link (AC-14.36, AC-14.37)', () {
    testWidgets('opens the new-password form on S-01, also from the sign-up '
        'page', (tester) async {
      await _pumpBackend(
        tester,
        auth: auth,
        links: links,
        initialLocation: AppRoutes.signUpPath,
      );
      expect(find.text('Create account'), findsWidgets);

      links.open(_link);
      await tester.pumpAndSettle();

      expect(find.text('Choose a new password'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'New password'), findsOneWidget);
    });

    testWidgets('a short password: inline error and no request (AC-14.38)', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      links.open(_link);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1234567');
      await _tapText(tester, 'Save password');

      expect(auth.savedPasswords, isEmpty);
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      expect(find.text('Choose a new password'), findsOneWidget);
    });

    testWidgets('a valid password is saved and S-01 says to sign in', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      links.open(_link);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'long-enough-1');
      await _tapText(tester, 'Save password');

      expect(auth.savedPasswords, ['long-enough-1']);
      expect(
        find.text('Your password was changed. Sign in with the new password.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    });

    testWidgets('a rate-limit answer on save says try again later', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      links.open(_link);
      await tester.pumpAndSettle();
      auth.nextSaveError = const AuthRateLimitedFailure();

      await tester.enterText(find.byType(TextField), 'long-enough-1');
      await _tapText(tester, 'Save password');

      expect(
        find.text('Too many attempts. Please try again later.'),
        findsOneWidget,
      );
      expect(find.text('Choose a new password'), findsOneWidget);
    });

    testWidgets('an expired or used link shows the link error with a way to '
        'ask again; no password changes', (tester) async {
      await _pumpBackend(tester, auth: auth, links: links);
      auth.nextLinkResult = const AuthRecoveryLinkFailure();
      links.open(_link);
      await tester.pumpAndSettle();

      expect(find.text('This link cannot be used'), findsOneWidget);
      expect(find.textContaining('expired'), findsOneWidget);
      expect(auth.savedPasswords, isEmpty);

      await _tapText(tester, 'Request a new link');
      expect(find.text('Reset password'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
    });

    testWidgets('a network failure on the link says so and still offers a new '
        'link', (tester) async {
      await _pumpBackend(tester, auth: auth, links: links);
      auth.nextLinkResult = const AuthUnavailableFailure();
      links.open(_link);
      await tester.pumpAndSettle();
      expect(
        find.text('Sign-in is not available right now. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Request a new link'), findsOneWidget);
    });

    testWidgets('leaving the new-password form drops the recovery session', (
      tester,
    ) async {
      await _pumpBackend(tester, auth: auth, links: links);
      links.open(_link);
      await tester.pumpAndSettle();

      await _tapText(tester, 'Back to sign in');

      expect(auth.cancelCalls, 1);
      expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    });

    testWidgets('a signed-in user is not moved by a link', (tester) async {
      final signedIn = FakeBackendAuthRepository()..latency = null;
      await signedIn.signIn(
        email: FakeBackendAuthRepository.residentEmail,
        password: FakeBackendAuthRepository.password,
      );
      addTearDown(links.close);
      await pumpPortaApp(
        tester,
        signedIn: false,
        authRepository: signedIn,
        isDemoMode: false,
        recoveryLinks: links,
      );
      signedIn.nextLinkResult = RecoveryLinkOutcome.ignored;
      links.open(_link);
      await tester.pumpAndSettle();

      expect(find.text('Choose a new password'), findsNothing);
      expect(find.text('My permissions'), findsOneWidget);
    });
  });

  group('layout rules (NFR-15, NFR-17)', () {
    testWidgets('Hebrew RTL: email and password stay left to right, with no '
        'overflow, in every recovery state', (tester) async {
      await _pumpBackend(
        tester,
        auth: auth,
        links: links,
        locale: const Locale('he'),
      );
      await _tapText(tester, 'שכחתם סיסמה?');
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.textDirection, TextDirection.ltr);
      }
      await tester.enterText(find.byType(TextField), 'a@example.com');
      await _tapText(tester, 'שליחת קישור לאיפוס');
      expect(find.textContaining('a@example.com'), findsOneWidget);

      links.open(_link);
      await tester.pumpAndSettle();
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.textDirection, TextDirection.ltr);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('200% font: no overflow on the recovery forms', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      expect(tester.takeException(), isNull);
      links.open(_link);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('every recovery button is at least 48 dp tall', (tester) async {
      await _pumpBackend(tester, auth: auth, links: links);
      await _tapText(tester, 'Forgot password?');
      for (final finder in [
        find.widgetWithText(FilledButton, 'Send reset link'),
        find.widgetWithText(TextButton, 'Back to sign in'),
      ]) {
        expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
      }
    });
  });

  group('through the Supabase adapter over the fake port', () {
    testWidgets('request, open the link, set a new password, then sign in '
        'with it (AC-14.34, AC-14.36)', (tester) async {
      final port = FakeAuthPort()
        ..addAccount(
          email: 'resident@demo.porta.test',
          password: 'old-password-1',
          fullName: 'Demo Resident',
          role: 'RESIDENT',
          communityId: '11111111-1111-4111-8111-111111111111',
          status: 'APPROVED',
        );
      final repository = SupabaseAuthRepository(
        port: port,
        clock: FakeClock(DateTime.utc(2026, 12, 22, 9)),
        records: SessionRecordStore(InMemoryStringStorage()),
      );
      addTearDown(repository.dispose);
      addTearDown(links.close);
      final deps = await pumpPortaApp(
        tester,
        signedIn: false,
        authRepository: repository,
        isDemoMode: false,
        recoveryLinks: links,
        initialLocation: AppRoutes.signInPath,
      );

      await _tapText(tester, 'Forgot password?');
      await tester.enterText(
        find.byType(TextField),
        'resident@demo.porta.test',
      );
      await _tapText(tester, 'Send reset link');
      expect(port.resetRequests, ['resident@demo.porta.test']);
      expect(find.textContaining('reset link is on its way'), findsOneWidget);

      links.open(port.linkFor('resident@demo.porta.test'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a new password'), findsOneWidget);
      expect(deps.session.isSignedIn, isFalse, reason: 'not a sign-in');

      await tester.enterText(find.byType(TextField), 'new-password-2');
      await _tapText(tester, 'Save password');
      expect(find.textContaining('Your password was changed'), findsOneWidget);
      expect(port.hasSession, isFalse);

      await tester.enterText(
        find.widgetWithText(TextField, 'Email'),
        'resident@demo.porta.test',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password'),
        'new-password-2',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(deps.session.isSignedIn, isTrue);
    });

    testWidgets('a link opened on another install shows the link error '
        '(AC-14.37)', (tester) async {
      final port = FakeAuthPort()
        ..addAccount(email: 'resident@demo.porta.test');
      final repository = SupabaseAuthRepository(
        port: port,
        clock: FakeClock(DateTime.utc(2026, 12, 22, 9)),
        records: SessionRecordStore(InMemoryStringStorage()),
      );
      addTearDown(repository.dispose);
      addTearDown(links.close);
      await pumpPortaApp(
        tester,
        signedIn: false,
        authRepository: repository,
        isDemoMode: false,
        recoveryLinks: links,
        initialLocation: AppRoutes.signInPath,
      );

      // This install never asked for a reset, so it has no code verifier.
      links.open(port.linkFor('resident@demo.porta.test'));
      await tester.pumpAndSettle();

      expect(find.text('This link cannot be used'), findsOneWidget);
      expect(find.text('Request a new link'), findsOneWidget);
      expect(port.accounts['resident@demo.porta.test']!.password, 'password-1');
    });
  });
}
