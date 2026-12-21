import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/auth_port.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';

import '../helpers/fake_auth_port.dart';
import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_clock.dart';
import '../helpers/pump_app.dart';

/// One way to compose the app: which `AuthRepository` is plugged into the
/// composition root, and which accounts exist in it.
class _Composition {
  const _Composition({
    required this.name,
    required this.build,
    required this.residentEmail,
    required this.adminEmail,
    required this.password,
    this.afterSignUp = 'My permissions',
  });

  final String name;
  final Future<AppDependencies> Function({bool signedIn}) build;
  final String residentEmail;
  final String adminEmail;
  final String password;

  /// The text on the screen a brand-new account lands on: S-02 for the demo
  /// and the fake backends (approved at once), the `none` landing state for
  /// the real adapter (AC-14.40).
  final String afterSignUp;
}

/// AC-14.20: the same S-01, S-02, S-12 and route-guard tests run against
/// every composition. Only the object passed to the composition root
/// differs; no screen or controller changes.
void main() {
  final compositions = [
    _Composition(
      name: 'LocalAuthRepository (demo)',
      build: ({signedIn = false}) => buildDependencies(signedIn: signedIn),
      residentEmail: residentEmail,
      adminEmail: adminEmail,
      password: demoPassword,
    ),
    _Composition(
      name: 'fake backend AuthRepository',
      build: ({signedIn = false}) async {
        final backend = FakeBackendAuthRepository();
        if (signedIn) {
          backend.latency = null; // a test body cannot wait for timers
          await backend.signIn(
            email: FakeBackendAuthRepository.residentEmail,
            password: FakeBackendAuthRepository.password,
          );
          backend.latency = const Duration(milliseconds: 10);
        }
        return buildDependencies(authRepository: backend, isDemoMode: false);
      },
      residentEmail: FakeBackendAuthRepository.residentEmail,
      adminEmail: FakeBackendAuthRepository.adminEmail,
      password: FakeBackendAuthRepository.password,
    ),
    // P-F01.2 (#82, AC-14.32): the real adapter over a fake server. The only
    // difference a screen test may see is the landing state of a new account.
    _Composition(
      name: 'SupabaseAuthRepository over a fake server',
      build: ({signedIn = false}) async {
        final port = FakeAuthPort()
          ..addAccount(
            email: 'sb.resident@example.com',
            password: 'supabase-pass-1',
            fullName: 'Supabase Resident',
            role: 'RESIDENT',
            communityId: 'c-1',
            status: 'APPROVED',
          )
          ..addAccount(
            email: 'sb.admin@example.com',
            password: 'supabase-pass-1',
            fullName: 'Supabase Admin',
            role: 'ADMIN',
            communityId: 'c-1',
            status: 'APPROVED',
          );
        final repository = SupabaseAuthRepository(
          port: port,
          clock: FakeClock(),
          records: SessionRecordStore(InMemoryStringStorage()),
        );
        if (signedIn) {
          await repository.signIn(
            email: 'sb.resident@example.com',
            password: 'supabase-pass-1',
          );
        }
        return buildDependencies(authRepository: repository, isDemoMode: false);
      },
      residentEmail: 'sb.resident@example.com',
      adminEmail: 'sb.admin@example.com',
      password: 'supabase-pass-1',
      afterSignUp: 'Account created',
    ),
  ];

  group('SupabaseAuthRepository: restart with no network (AC-14.41, '
      'QA136-10)', () {
    const email = 'offline.admin@example.com';
    const password = 'supabase-pass-1';

    Future<({FakeAuthPort port, SupabaseAuthRepository repository})>
    restart() async {
      final port = FakeAuthPort()
        ..addAccount(
          email: email,
          password: password,
          fullName: 'Offline Admin',
          role: 'ADMIN',
          communityId: 'c-1',
          status: 'APPROVED',
        );
      final storage = InMemoryStringStorage();
      final first = SupabaseAuthRepository(
        port: port,
        clock: FakeClock(),
        records: SessionRecordStore(storage),
      );
      await first.signIn(email: email, password: password);
      // Not awaited: closing a stream controller needs the real event loop,
      // which a widget test does not give; cancelling takes effect at once.
      unawaited(first.dispose());
      port.offline = true;
      final second = SupabaseAuthRepository(
        port: port,
        clock: FakeClock(),
        records: SessionRecordStore(storage),
      );
      return (port: port, repository: second);
    }

    testWidgets('the app opens signed in on S-02 with the display copy, '
        'and the admin page stays closed until the server confirms', (
      tester,
    ) async {
      final device = await restart();
      final deps = await buildDependencies(
        authRepository: device.repository,
        isDemoMode: false,
      );
      await pumpAppWith(tester, deps);
      // The user was not signed out and sees S-02, not the sign-in screen.
      expect(find.byType(TextField), findsNothing);
      expect(find.text('My permissions'), findsOneWidget);
      expect(deps.session.isVerified, isFalse);

      final context = tester.element(find.byType(Scaffold).first);
      GoRouter.of(context).go(AppRoutes.adminPath);
      await tester.pumpAndSettle();
      expect(find.text('Community admin'), findsNothing);

      // Back online: the SDK refreshes its token, the server confirms the
      // role, and the admin page opens.
      device.port
        ..offline = false
        ..emit(
          AuthPortEvent(
            AuthPortEventKind.tokenRefreshed,
            user: device.port.currentUser,
          ),
        );
      await tester.pump(); // delivers the event
      await device.repository.whenIdle();
      await tester.pump();
      expect(deps.session.isVerified, isTrue);
      GoRouter.of(context).go(AppRoutes.adminPath);
      await tester.pumpAndSettle();
      expect(find.text('Community admin'), findsWidgets);
      unawaited(device.repository.dispose());
    });
  });

  for (final c in compositions) {
    group('adapter swap: ${c.name}', () {
      Future<AppDependencies> open(
        WidgetTester tester, {
        bool signedIn = false,
        String location = AppRoutes.homePath,
      }) async {
        final deps = await c.build(signedIn: signedIn);
        await pumpAppWith(tester, deps, initialLocation: location);
        return deps;
      }

      Future<void> signInAs(WidgetTester tester, String email) async {
        await tester.enterText(find.byType(TextField).at(0), email);
        await tester.enterText(find.byType(TextField).at(1), c.password);
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
      }

      testWidgets('S-01: starts on sign-in; a resident signs in to S-02', (
        tester,
      ) async {
        await open(tester);
        expect(find.byType(TextField), findsNWidgets(2));
        await signInAs(tester, c.residentEmail);
        expect(find.text('My permissions'), findsOneWidget);
      });

      testWidgets('S-01: wrong password shows the generic message', (
        tester,
      ) async {
        await open(tester);
        await tester.enterText(find.byType(TextField).at(0), c.residentEmail);
        await tester.enterText(find.byType(TextField).at(1), 'wrong-password');
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(find.text('Email or password is incorrect.'), findsOneWidget);
        expect(find.text('My permissions'), findsNothing);
      });

      testWidgets('S-01: sign-up creates a resident who lands on the right '
          'screen', (tester) async {
        await open(tester);
        await tester.tap(find.text('New here? Create an account'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'Noa Levi');
        await tester.enterText(find.byType(TextField).at(1), 'noa@example.com');
        await tester.enterText(find.byType(TextField).at(2), 'long-enough-1');
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(find.text(c.afterSignUp), findsWidgets);
        if (c.afterSignUp != 'My permissions') {
          expect(find.text('My permissions'), findsNothing);
        }
      });

      testWidgets('S-01: sign-up with an existing email is refused', (
        tester,
      ) async {
        await open(tester);
        await tester.tap(find.text('New here? Create an account'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'Someone');
        await tester.enterText(find.byType(TextField).at(1), c.residentEmail);
        await tester.enterText(find.byType(TextField).at(2), 'long-enough-1');
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(
          find.text('This email already has an account. Sign in instead.'),
          findsOneWidget,
        );
      });

      testWidgets('S-12: sign out returns to S-01', (tester) async {
        await open(tester, signedIn: true, location: AppRoutes.settingsPath);
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNWidgets(2));
        expect(find.text('Sign out'), findsNothing);
      });

      testWidgets('route guard: signed out, a protected route shows S-01', (
        tester,
      ) async {
        await open(tester, location: AppRoutes.settingsPath);
        expect(find.byType(TextField), findsNWidgets(2));
      });

      testWidgets('route guard: a resident cannot open the admin route', (
        tester,
      ) async {
        await open(tester, signedIn: true, location: AppRoutes.adminPath);
        expect(find.text('Community admin'), findsNothing);
        expect(find.text('My permissions'), findsWidgets);
      });

      testWidgets('route guard: an administrator can open the admin route', (
        tester,
      ) async {
        await open(tester, location: AppRoutes.signInPath);
        await signInAs(tester, c.adminEmail);
        // Signed in as admin: the guard lets the admin page open.
        final context = tester.element(find.byType(Scaffold).first);
        GoRouter.of(context).go(AppRoutes.adminPath);
        await tester.pumpAndSettle();
        expect(find.text('Community admin'), findsWidgets);
      });
    });
  }
}
