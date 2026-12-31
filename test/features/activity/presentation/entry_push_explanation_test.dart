// P-F05.3 rule 6 and AC-06.47: the explanation on S-05 after a save.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/features/activity/data/device_push_registration.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';
import 'package:porta/features/permissions/domain/permission.dart';

import '../../../helpers/accessibility.dart';
import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_push.dart';
import '../../../helpers/pump_app.dart';

const _card = Key('entry-push-explanation');
const _allow = Key('entry-push-allow');
const _notNow = Key('entry-push-not-now');

void main() {
  late FakePhonePush phone;
  late FakeDeviceRegistry server;

  setUp(() => phone = FakePhonePush()..allowed = false);

  /// Opens S-05 of a new permission, as after a save or from S-04.
  Future<void> open(
    WidgetTester tester, {
    bool afterCreate = true,
    bool withPush = true,
    Locale locale = const Locale('en'),
  }) async {
    final clock = FakeClock();
    final deps = await buildDependencies(
      signedIn: true,
      clock: clock,
      withInvitations: true,
      entryPushConsent: !withPush
          ? null
          : (storage, currentUser) {
              server = FakeDeviceRegistry(() => currentUser()?.id);
              final push = DevicePushRegistration(
                phone: phone,
                registry: server,
                storage: storage,
                currentUser: currentUser,
                hooks: PreSignOutHooks(),
              );
              addTearDown(push.dispose);
              return push;
            },
    );
    final start = clock.now().add(const Duration(hours: 1));
    final view = await deps.permissionRepository!.createOneTimePermission(
      input: NewOneTimePermission(
        guestName: 'Noa',
        gateId: 'gate-main',
        validFrom: start,
        validUntil: start.add(const Duration(hours: 4)),
      ),
      clientRequestId: '0123456789abcdef0123456789abcdef',
    );
    final query = afterCreate ? '?created=1' : '';
    await pumpAppWith(
      tester,
      deps,
      locale: locale,
      initialLocation: '/permission/${view.id}/share$query',
    );
    if (withPush && afterCreate) {
      await tester.scrollUntilVisible(
        find.byKey(_card),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }
  }

  testWidgets('"Allow" opens the question of Android and registers the '
      'phone', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(_allow));
    await tester.tap(find.byKey(_allow));
    await tester.pumpAndSettle();
    expect(phone.asked, 1);
    expect(server.owners, {'phone-1': 'user-resident'});
    expect(find.byKey(_card), findsNothing);
  });

  testWidgets('"Not now" registers nothing and hides the explanation', (
    tester,
  ) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(_notNow));
    await tester.tap(find.byKey(_notNow));
    await tester.pumpAndSettle();
    expect(phone.asked, 0);
    expect(phone.registered, isFalse);
    expect(find.byKey(_card), findsNothing);
  });

  testWidgets('a refusal in Android registers nothing, and S-05 goes on '
      'working', (tester) async {
    phone.answersYes = false;
    await open(tester);
    await tester.ensureVisible(find.byKey(_allow));
    await tester.tap(find.byKey(_allow));
    await tester.pumpAndSettle();
    expect(phone.registered, isFalse);
    expect(find.byKey(const Key('share-invitation')), findsOneWidget);
  });

  testWidgets('sharing from S-04 does not ask', (tester) async {
    await open(tester, afterCreate: false);
    expect(find.byKey(_card, skipOffstage: false), findsNothing);
  });

  testWidgets('a build or a phone without push does not ask '
      '(AC-06.50)', (tester) async {
    await open(tester, withPush: false);
    expect(find.byKey(_card, skipOffstage: false), findsNothing);
  });

  testWidgets('the explanation is in Hebrew too and is accessible', (
    tester,
  ) async {
    await open(tester, locale: const Locale('he'));
    expect(find.text('לדעת מתי האורחים מגיעים?'), findsOneWidget);
    await expectMeetsAccessibilityGuidelines(tester);
  });
}
