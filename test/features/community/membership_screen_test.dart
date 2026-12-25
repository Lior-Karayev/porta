import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/community/domain/membership_failure.dart';
import 'package:porta/features/community/domain/membership_repository.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_membership_repository.dart';
import '../../helpers/pump_app.dart';

const _resident = FakeBackendAuthRepository.residentEmail;
const _admin = FakeBackendAuthRepository.adminEmail;

void main() {
  late FakeBackendAuthRepository auth;
  late FakeMembershipRepository membership;

  setUp(() {
    auth = FakeBackendAuthRepository()..latency = null;
    membership = FakeMembershipRepository();
  });

  Future<AppDependencies> open(
    WidgetTester tester, {
    String email = _resident,
    MembershipStatus status = MembershipStatus.approved,
    String initialLocation = AppRoutes.homePath,
    Locale locale = const Locale('en'),
  }) async {
    auth.setMembership(email, status: status);
    await auth.signIn(
      email: email,
      password: FakeBackendAuthRepository.password,
    );
    return pumpPortaApp(
      tester,
      signedIn: false,
      authRepository: auth,
      membershipRepository: membership,
      initialLocation: initialLocation,
      locale: locale,
    );
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> join(WidgetTester tester, String code) async {
    await tester.enterText(key('membership-code'), code);
    await tap(tester, 'membership-join');
  }

  void serverSays(MembershipStatus status, {String email = _resident}) =>
      auth.setMembership(email, status: status);

  group('S-01 without a community', () {
    Future<void> openNone(WidgetTester tester) =>
        open(tester, status: MembershipStatus.none);

    testWidgets('a right code leads to Pending (AC-10.7)', (tester) async {
      membership.onJoined = () => serverSays(MembershipStatus.pending);
      await openNone(tester);

      await join(tester, ' demojoin001 ');

      expect(membership.calls, ['join:DEMOJOIN001']);
      expect(key('membership-title-pending'), findsOneWidget);
    });

    testWidgets('an empty code is not sent', (tester) async {
      await openNone(tester);

      await join(tester, '   ');

      expect(find.text('Enter the code'), findsOneWidget);
      expect(membership.calls, isEmpty);
    });

    testWidgets('a wrong code is reported and the user stays (AC-10.3)', (
      tester,
    ) async {
      membership.outcome = JoinOutcome.codeNotFound;
      await openNone(tester);

      await join(tester, 'NOPE');

      expect(find.text('Community code not found'), findsOneWidget);
      expect(key('membership-title-none'), findsOneWidget);
    });

    for (final (name, failure, message) in [
      (
        'the rate limit (AC-10.9)',
        const JoinBlockedFailure(),
        'Too many attempts. Try again later.',
      ),
      (
        'no connection',
        const CommunityUnavailableFailure(),
        "Can't reach the server",
      ),
    ]) {
      testWidgets('$name is reported and the code stays', (tester) async {
        membership.joinError = failure;
        await openNone(tester);

        await join(tester, 'DEMOJOIN001');

        expect(find.text(message), findsOneWidget);
        expect(find.text('DEMOJOIN001'), findsOneWidget);
        expect(key('membership-title-none'), findsOneWidget);
      });
    }

    testWidgets('a removed user is shown the Removed state (AC-10.13)', (
      tester,
    ) async {
      membership.joinError = const MembershipRemovedFailure();
      await openNone(tester);
      serverSays(MembershipStatus.removed);

      await join(tester, 'DEMOJOIN001');

      expect(key('membership-title-removed'), findsOneWidget);
    });

    testWidgets('a second tap while joining sends nothing', (tester) async {
      membership.hold = Completer<void>();
      await openNone(tester);
      await tester.enterText(key('membership-code'), 'DEMOJOIN001');

      await tester.tap(key('membership-join'));
      await tester.pump();
      await tester.tap(key('membership-join'), warnIfMissed: false);
      membership.hold!.complete();
      await tester.pumpAndSettle();

      expect(membership.calls, ['join:DEMOJOIN001']);
    });

    testWidgets('joined, but the session cannot be read again', (tester) async {
      membership.onJoined = () =>
          auth.refreshError = const AuthUnavailableFailure();
      await openNone(tester);

      await join(tester, 'DEMOJOIN001');

      expect(find.text("Can't reach the server"), findsOneWidget);
    });

    testWidgets('sign out leads to sign-in', (tester) async {
      final dependencies = await open(tester, status: MembershipStatus.none);

      await tap(tester, 'membership-sign-out');

      expect(dependencies.session.isSignedIn, isFalse);
      expect(key('membership-title-none'), findsNothing);
    });

    testWidgets('a held user cannot open another page', (tester) async {
      await open(
        tester,
        status: MembershipStatus.pending,
        initialLocation: AppRoutes.settingsPath,
      );

      expect(key('membership-title-pending'), findsOneWidget);
    });
  });

  group('S-01 while Pending', () {
    Future<void> openPending(WidgetTester tester) =>
        open(tester, status: MembershipStatus.pending);

    testWidgets('check again follows the decision (AC-10.20)', (tester) async {
      await openPending(tester);
      serverSays(MembershipStatus.approved);

      await tap(tester, 'membership-check-again');

      expect(key('membership-title-pending'), findsNothing);
    });

    testWidgets('a rejection shows the Rejected state with the code field '
        '(AC-10.5)', (tester) async {
      await openPending(tester);
      serverSays(MembershipStatus.rejected);

      await tap(tester, 'membership-check-again');

      expect(key('membership-title-rejected'), findsOneWidget);
      expect(find.text('Enter another code'), findsOneWidget);
      expect(key('membership-code'), findsOneWidget);
    });

    testWidgets('check again offline says so and keeps the state', (
      tester,
    ) async {
      await openPending(tester);
      auth.refreshError = const AuthUnavailableFailure();

      await tap(tester, 'membership-check-again');

      expect(find.text("Can't reach the server"), findsOneWidget);
      expect(key('membership-title-pending'), findsOneWidget);
    });

    testWidgets('cancel asks first (AC-10.11)', (tester) async {
      await openPending(tester);

      await tap(tester, 'membership-cancel');
      await tap(tester, 'membership-dialog-back');

      expect(membership.calls, isEmpty);
      expect(key('membership-title-pending'), findsOneWidget);
    });

    testWidgets('a confirmed cancel returns to the code entry', (tester) async {
      membership.onCancelled = () => serverSays(MembershipStatus.none);
      await openPending(tester);

      await tap(tester, 'membership-cancel');
      await tap(tester, 'membership-dialog-confirm');

      expect(membership.calls, ['cancel']);
      expect(key('membership-title-none'), findsOneWidget);
    });

    testWidgets('a cancel that lost the race shows the decision (AC-10.17)', (
      tester,
    ) async {
      membership.cancelError = const MembershipNotPendingFailure();
      await openPending(tester);
      serverSays(MembershipStatus.approved);

      await tap(tester, 'membership-cancel');
      await tap(tester, 'membership-dialog-confirm');

      expect(key('membership-title-pending'), findsNothing);
    });

    testWidgets('a cancel offline keeps the request', (tester) async {
      membership.cancelError = const CommunityUnavailableFailure();
      await openPending(tester);

      await tap(tester, 'membership-cancel');
      await tap(tester, 'membership-dialog-confirm');

      expect(find.text("Can't reach the server"), findsOneWidget);
      expect(key('membership-title-pending'), findsOneWidget);
    });

    testWidgets('returning to the app reads the session again', (tester) async {
      await openPending(tester);
      serverSays(MembershipStatus.approved);

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();

      expect(key('membership-title-pending'), findsNothing);
    });
  });

  testWidgets('a removed user sees the message and sign out only', (
    tester,
  ) async {
    await open(tester, status: MembershipStatus.removed);

    expect(find.text('Ask your community administrator.'), findsOneWidget);
    expect(key('membership-code'), findsNothing);
    expect(key('membership-join'), findsNothing);
    expect(key('membership-sign-out'), findsOneWidget);
  });

  testWidgets('the pending screen is right to left in Hebrew', (tester) async {
    await open(
      tester,
      status: MembershipStatus.pending,
      locale: const Locale('he'),
    );

    expect(
      Directionality.of(tester.element(key('membership-title-pending'))),
      TextDirection.rtl,
    );
  });

  group('S-08 community admin', () {
    Future<AppDependencies> openAdmin(
      WidgetTester tester, {
      Locale locale = const Locale('en'),
    }) => open(
      tester,
      email: _admin,
      initialLocation: AppRoutes.adminPath,
      locale: locale,
    );

    testWidgets('lists requests with the community time (AC-10.14)', (
      tester,
    ) async {
      membership.pending = [pendingMember('u-1', fullName: 'Noa Levi')];

      await openAdmin(tester);

      expect(find.text('Noa Levi'), findsOneWidget);
      expect(find.text('u-1@example.com'), findsOneWidget);
      // 09:30 UTC is 11:30 in Jerusalem in December.
      expect(find.text('Requested 01/12/2026 11:30'), findsOneWidget);
    });

    testWidgets('an empty list says so', (tester) async {
      await openAdmin(tester);

      expect(find.text('No pending requests'), findsOneWidget);
    });

    testWidgets('approve asks with the name and community, then removes '
        'the request (AC-10.15)', (tester) async {
      membership.pending = [pendingMember('u-1', fullName: 'Noa Levi')];
      await openAdmin(tester);

      await tap(tester, 'admin-approve-u-1');
      expect(
        find.text('Approve Noa Levi as a resident of Demo community?'),
        findsOneWidget,
      );
      await tap(tester, 'membership-dialog-confirm');

      expect(membership.calls, ['list', 'decide:u-1:approve']);
      expect(key('admin-request-u-1'), findsNothing);
      expect(find.text('No pending requests'), findsOneWidget);
    });

    testWidgets('approve without a community name still asks', (tester) async {
      membership
        ..name = null
        ..pending = [pendingMember('u-1', fullName: 'Noa Levi')];
      await openAdmin(tester);

      await tap(tester, 'admin-approve-u-1');

      expect(find.text('Approve Noa Levi as a resident?'), findsOneWidget);
    });

    testWidgets('reject removes only that request (AC-10.15)', (tester) async {
      membership.pending = [pendingMember('u-1'), pendingMember('u-2')];
      await openAdmin(tester);

      await tap(tester, 'admin-reject-u-1');
      await tap(tester, 'membership-dialog-confirm');

      expect(membership.calls.last, 'decide:u-1:reject');
      expect(key('admin-request-u-1'), findsNothing);
      expect(key('admin-request-u-2'), findsOneWidget);
    });

    testWidgets('leaving the dialog decides nothing', (tester) async {
      membership.pending = [pendingMember('u-1')];
      await openAdmin(tester);

      await tap(tester, 'admin-reject-u-1');
      await tap(tester, 'membership-dialog-back');

      expect(membership.calls, ['list']);
      expect(key('admin-request-u-1'), findsOneWidget);
    });

    testWidgets('a request another admin handled is reported and the list is '
        'read again (AC-10.17)', (tester) async {
      membership.pending = [pendingMember('u-1')];
      await openAdmin(tester);
      membership
        ..decideError = const MembershipNotPendingFailure()
        ..pending = [];

      await tap(tester, 'admin-approve-u-1');
      await tap(tester, 'membership-dialog-confirm');

      expect(find.text('This request was already handled.'), findsOneWidget);
      expect(key('admin-request-u-1'), findsNothing);
    });

    testWidgets('a decision offline keeps the request', (tester) async {
      membership
        ..pending = [pendingMember('u-1')]
        ..decideError = const CommunityUnavailableFailure();
      await openAdmin(tester);

      await tap(tester, 'admin-reject-u-1');
      await tap(tester, 'membership-dialog-confirm');

      expect(find.text("Can't reach the server"), findsOneWidget);
      expect(key('admin-request-u-1'), findsOneWidget);
    });

    testWidgets('a list that cannot be read offers retry', (tester) async {
      membership.listError = const CommunityUnavailableFailure();
      await openAdmin(tester);
      expect(find.text("Can't reach the server"), findsOneWidget);
      membership
        ..listError = null
        ..pending = [pendingMember('u-1')];

      await tap(tester, 'admin-try-again');

      expect(key('admin-request-u-1'), findsOneWidget);
      expect(find.text("Can't reach the server"), findsNothing);
    });

    testWidgets('an admin who lost the role leaves the page', (tester) async {
      membership.listError = const MembershipNotAllowedFailure();
      // What the server says once the page reads the session again.
      await open(tester, email: _admin);
      auth.setMembership(
        _admin,
        status: MembershipStatus.approved,
        role: UserRole.resident,
      );

      await tester.tap(find.byIcon(Icons.settings_outlined).last);
      await tester.pumpAndSettle();
      await tap(tester, 'settings-community-admin');

      expect(find.text('Community admin'), findsNothing);
    });

    testWidgets('a resident cannot open the page', (tester) async {
      await open(tester, initialLocation: AppRoutes.adminPath);

      expect(find.text('Community admin'), findsNothing);
      expect(membership.calls, isEmpty);
    });
  });

  group('the settings entry', () {
    for (final (email, matcher) in [
      (_admin, findsOneWidget),
      (_resident, findsNothing),
    ]) {
      testWidgets('for $email', (tester) async {
        await open(
          tester,
          email: email,
          initialLocation: AppRoutes.settingsPath,
        );

        expect(key('settings-community-admin'), matcher);
      });
    }

    testWidgets('is absent in a build without P-F01.3', (tester) async {
      await auth.signIn(
        email: _admin,
        password: FakeBackendAuthRepository.password,
      );

      await pumpPortaApp(
        tester,
        signedIn: false,
        authRepository: auth,
        initialLocation: AppRoutes.settingsPath,
      );

      expect(key('settings-community-admin'), findsNothing);
    });
  });
}
