// NFR-15 / NFR-17 automated accessibility checks for S-01 to S-06 and S-12
// (task N-6, #154), through the shared helper in `test/helpers/`.
//
// Each screen owner adds their own screens to the same pattern (see the
// header of `accessibility.dart`). TalkBack, focus order and "status never by
// colour alone" stay manual checks (NFR verification plan, section 4.6).
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/permissions/domain/permission.dart';

import '../helpers/accessibility.dart';
import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_clock.dart';
import '../helpers/fake_membership_repository.dart';
import '../helpers/pump_app.dart';

void main() {
  final clock = FakeClock(DateTime(2026, 12, 22, 9));

  /// Builds the app with P-F02, P-F03 and P-F05 and one saved permission, and
  /// opens [pathFor] (given the permission's id).
  Future<void> openWithPermission(
    WidgetTester tester,
    Locale locale,
    String Function(String id) pathFor,
  ) async {
    final deps = await buildDependencies(
      signedIn: true,
      withInvitations: true,
      withActivity: true,
      clock: clock,
    );
    final start = clock.now().add(const Duration(hours: 1));
    final view = await deps.permissionRepository!.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: 'Noa',
        gateId: 'gate-main',
        validFrom: start,
        validUntil: start.add(const Duration(hours: 4)),
      ),
      clientRequestId: 'request-noa',
    );
    await pumpAppWith(
      tester,
      deps,
      locale: locale,
      initialLocation: pathFor(view.id),
    );
  }

  // P-F01.3 runs with a backend, so these screens use the backend fakes.
  Future<void> openAsMember(
    WidgetTester tester,
    Locale locale, {
    required String email,
    MembershipStatus status = MembershipStatus.approved,
    String initialLocation = AppRoutes.homePath,
  }) async {
    final auth = FakeBackendAuthRepository()
      ..latency = null
      ..setMembership(email, status: status);
    await auth.signIn(
      email: email,
      password: FakeBackendAuthRepository.password,
    );
    await pumpPortaApp(
      tester,
      signedIn: false,
      authRepository: auth,
      membershipRepository: FakeMembershipRepository()
        ..pending = [pendingMember('applicant')],
      locale: locale,
      initialLocation: initialLocation,
    );
  }

  // S-01: the four states without an approved membership (P-F01.3).
  for (final (status, actions) in [
    (MembershipStatus.none, ['membership-join']),
    (MembershipStatus.pending, ['membership-check-again', 'membership-cancel']),
    (MembershipStatus.rejected, ['membership-join']),
    (MembershipStatus.removed, <String>[]),
  ]) {
    registerScreenAccessibilityTests(
      'S-01 membership ${status.name}',
      pump: (tester, locale) => openAsMember(
        tester,
        locale,
        email: FakeBackendAuthRepository.residentEmail,
        status: status,
      ),
      actions: [
        for (final action in [...actions, 'membership-sign-out'])
          find.byKey(ValueKey(action)),
      ],
    );
  }

  // S-08: the administrator's pending requests (P-F01.3).
  registerScreenAccessibilityTests(
    'S-08 pending requests',
    pump: (tester, locale) => openAsMember(
      tester,
      locale,
      email: FakeBackendAuthRepository.adminEmail,
      initialLocation: AppRoutes.adminPath,
    ),
    actions: [
      find.byKey(const ValueKey('admin-approve-applicant')),
      find.byKey(const ValueKey('admin-reject-applicant')),
    ],
  );

  // S-01: sign in and sign up (sub-states of the same screen).
  registerScreenAccessibilityTests(
    'S-01 sign in',
    pump: (tester, locale) => pumpPortaApp(
      tester,
      signedIn: false,
      locale: locale,
      initialLocation: '/sign-in',
    ),
    actions: [find.byType(FilledButton)],
  );
  registerScreenAccessibilityTests(
    'S-01 sign up',
    pump: (tester, locale) => pumpPortaApp(
      tester,
      signedIn: false,
      locale: locale,
      initialLocation: '/sign-up',
    ),
    actions: [find.byType(FilledButton)],
  );

  // S-02: Home.
  registerScreenAccessibilityTests(
    'S-02 home',
    pump: (tester, locale) => pumpPortaApp(
      tester,
      withPermissions: true,
      locale: locale,
      clock: clock,
    ),
    // The "new permission" button (PMQ-07).
    actions: [find.byType(FloatingActionButton)],
  );

  // The cause of the S-02 Hebrew report of #172 (1.23:1 for "My drafts"): the
  // guideline said it measured the pale button, so the geometry is checked
  // directly. The heading's glyphs never reach the floating button, in either
  // direction of writing, so the dark-on-light heading is not covered (PMQ-01).
  for (final locale in accessibilityLocales) {
    testWidgets('S-02 [${locale.languageCode}] the floating button does not '
        'cover the heading text', (tester) async {
      await pumpPortaApp(
        tester,
        withPermissions: true,
        locale: locale,
        clock: clock,
      );
      final heading = find.text(
        locale.languageCode == 'he' ? 'הטיוטות שלי' : 'My drafts',
      );
      final paragraph = tester.renderObject<RenderParagraph>(heading);
      final origin = paragraph.localToGlobal(Offset.zero);
      final button = tester.getRect(find.byType(FloatingActionButton));
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(
          baseOffset: 0,
          extentOffset: paragraph.text.toPlainText().length,
        ),
      );
      expect(boxes, isNotEmpty);
      for (final box in boxes) {
        expect(
          box.toRect().shift(origin).overlaps(button),
          isFalse,
          reason: 'the heading text must not sit under the floating button',
        );
      }
    });
  }

  // S-03: create a permission.
  registerScreenAccessibilityTests(
    'S-03 create permission',
    pump: (tester, locale) => pumpPortaApp(
      tester,
      withPermissions: true,
      locale: locale,
      clock: clock,
      initialLocation: '/permissions/new',
    ),
    actions: [find.byKey(const Key('savePermission'))],
  );

  // S-04: permission details.
  registerScreenAccessibilityTests(
    'S-04 permission details',
    pump: (tester, locale) =>
        openWithPermission(tester, locale, (id) => '/permission/$id'),
    actions: [find.byKey(const Key('action-cancel'))],
  );

  // S-05: share invitation.
  registerScreenAccessibilityTests(
    'S-05 share invitation',
    pump: (tester, locale) =>
        openWithPermission(tester, locale, (id) => '/permission/$id/share'),
    actions: [find.byKey(const Key('share-invitation'))],
  );

  // S-06: activity.
  registerScreenAccessibilityTests(
    'S-06 activity',
    pump: (tester, locale) => pumpPortaApp(
      tester,
      withActivity: true,
      locale: locale,
      clock: clock,
      initialLocation: '/activity',
    ),
    // The permission filter, the screen's first control (PMQ-07).
    actions: [find.byKey(const Key('activity-permission-filter'))],
  );

  // S-12: settings (with sign-out).
  registerScreenAccessibilityTests(
    'S-12 settings',
    pump: (tester, locale) => pumpPortaApp(
      tester,
      withActivity: true,
      locale: locale,
      clock: clock,
      initialLocation: '/settings',
    ),
    // Sign out, found by its icon so the finder is the same in both
    // languages (PMQ-07).
    actions: [find.byIcon(Icons.logout)],
  );
}
