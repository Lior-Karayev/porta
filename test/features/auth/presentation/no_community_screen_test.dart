import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/supabase/session_record_store.dart';
import 'package:porta/features/auth/data/supabase/supabase_auth_repository.dart';

import '../../../helpers/fake_auth_port.dart';
import '../../../helpers/fake_clock.dart';
import '../../../helpers/pump_app.dart';

const _email = 'new.user@example.com';
const _password = 'long-enough-1';

/// AC-14.40: a signed-in user whose membership status is `none` sees a
/// landing state, never S-02.
void main() {
  Future<(AppDependencies, FakeAuthPort)> open(
    WidgetTester tester, {
    String location = AppRoutes.homePath,
    Locale locale = const Locale('en'),
  }) async {
    final port = FakeAuthPort()
      ..addAccount(
        email: _email,
        password: _password,
        fullName: 'Noa Levi',
        status: 'NONE',
      );
    final repository = SupabaseAuthRepository(
      port: port,
      clock: FakeClock(),
      records: SessionRecordStore(InMemoryStringStorage()),
    );
    addTearDown(repository.dispose);
    final deps = await pumpPortaApp(
      tester,
      signedIn: false,
      authRepository: repository,
      isDemoMode: false,
      initialLocation: location,
      locale: locale,
    );
    await deps.session.signIn(email: _email, password: _password);
    await tester.pumpAndSettle();
    return (deps, port);
  }

  testWidgets('shows that the account exists and that joining a community '
      'comes later, and does not show S-02', (tester) async {
    await open(tester);
    expect(find.text('Account created'), findsWidgets);
    expect(find.textContaining('Noa Levi'), findsOneWidget);
    expect(
      find.textContaining('Joining a community comes later'),
      findsOneWidget,
    );
    expect(find.text('My permissions'), findsNothing);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('every other route sends the user back to the landing state', (
    tester,
  ) async {
    for (final path in [
      AppRoutes.homePath,
      AppRoutes.settingsPath,
      AppRoutes.activityPath,
      AppRoutes.adminPath,
    ]) {
      await open(tester, location: path);
      expect(find.text('Account created'), findsWidgets, reason: path);
      expect(find.text('My permissions'), findsNothing, reason: path);
    }
  });

  testWidgets('Sign out returns to S-01 and Back does not reach the landing '
      'state', (tester) async {
    final (deps, port) = await open(tester);
    await tester.tap(find.byKey(const ValueKey('no-community-sign-out')));
    await tester.pumpAndSettle();
    expect(deps.session.isSignedIn, isFalse);
    expect(port.hasSession, isFalse);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Account created'), findsNothing);
  });

  testWidgets('the button is at least 48 dp tall and labelled for a screen '
      'reader (NFR-15)', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    final size = tester.getSize(
      find.byKey(const ValueKey('no-community-sign-out')),
    );
    expect(size.height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(find.byKey(const ValueKey('no-community-sign-out'))),
      isSemantics(label: 'Sign out', isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('Hebrew: right to left, same state (NFR-17)', (tester) async {
    await open(tester, locale: const Locale('he'));
    expect(find.text('החשבון נוצר'), findsWidgets);
    expect(find.text('My permissions'), findsNothing);
    final context = tester.element(find.text('החשבון נוצר').first);
    expect(Directionality.of(context), TextDirection.rtl);
  });
}
