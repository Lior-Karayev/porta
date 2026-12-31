// P-F05.3 AC-06.74 and AC-06.75: Home asks once, and leads back after a "no".
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/features/activity/data/device_push_registration.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';

import '../../../helpers/accessibility.dart';
import '../../../helpers/fake_push.dart';
import '../../../helpers/fake_server_permissions.dart';
import '../../../helpers/pump_app.dart';

const _explanation = Key('entry-push-explanation');
const _tip = Key('entry-push-tip');
const _action = Key('entry-push-tip-action');
const _off = 'Entry notifications are off on this phone';
const _blocked = 'Notifications are blocked on this phone';

void main() {
  late FakePhonePush phone;
  late DevicePushRegistration push;

  setUp(() => phone = FakePhonePush()..allowed = false);

  /// Starts the app on Home. [answered] is what the resident chose on this
  /// phone in an earlier run, and [hidden] whether they hid the tip then.
  Future<void> open(
    WidgetTester tester, {
    bool? answered,
    bool hidden = false,
    bool withPermissions = true,
    bool withPush = true,
    Locale locale = const Locale('en'),
  }) async {
    final deps = await buildDependencies(
      signedIn: true,
      permissionRepository: FakeServerPermissions([
        if (withPermissions) sampleView(),
      ]),
      entryPushConsent: !withPush
          ? null
          : (storage, currentUser) {
              if (answered != null) {
                storage.setBool('porta.push.choice.user-resident', answered);
              }
              if (hidden) {
                storage.setBool('porta.push.tip-hidden.user-resident', true);
              }
              push = DevicePushRegistration(
                phone: phone,
                registry: FakeDeviceRegistry(() => currentUser()?.id),
                storage: storage,
                currentUser: currentUser,
                hooks: PreSignOutHooks(),
              );
              addTearDown(push.dispose);
              return push;
            },
    );
    await pumpAppWith(tester, deps, locale: locale);
  }

  Future<void> tap(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  testWidgets('AC-06.75 the question shows above existing permissions; "Not '
      'now" is not followed by the tip at once', (tester) async {
    await open(tester);
    expect(find.byKey(_explanation), findsOneWidget);
    expect(find.text('Noa'), findsOneWidget);
    await tap(tester, const Key('entry-push-not-now'));
    expect(find.byKey(_explanation), findsNothing);
    expect(find.byKey(_tip), findsNothing);
    expect(phone.asked, 0);
  });

  testWidgets('AC-06.75 an answer on another screen removes the question', (
    tester,
  ) async {
    await open(tester);
    await push.allow();
    await tester.pumpAndSettle();
    expect(find.byKey(_explanation), findsNothing);
    expect(find.byKey(_tip), findsNothing);
  });

  testWidgets('AC-06.75 without permissions Home asks nothing', (tester) async {
    await open(tester, withPermissions: false);
    expect(find.byKey(_explanation), findsNothing);
  });

  testWidgets('AC-06.74 after "Not now", the next start shows the tip, and '
      '"Turn on" asks and registers', (tester) async {
    await open(tester, answered: false);
    expect(find.text(_off), findsOneWidget);
    await tap(tester, _action);
    expect(phone.asked, 1);
    expect(phone.registered, isTrue);
    expect(find.byKey(_tip), findsNothing);
  });

  testWidgets('AC-06.74 blocked by Android: the tip leads to the settings', (
    tester,
  ) async {
    phone.answersYes = false;
    await open(tester, answered: false);
    await tap(tester, _action);
    expect(find.text(_blocked), findsOneWidget);
    await tap(tester, _action);
    expect(phone.settingsOpened, 1);
  });

  testWidgets('AC-06.74 "Don\'t show again" hides the tip, also after an '
      'answer and at the next start', (tester) async {
    await open(tester, answered: false);
    await tap(tester, const Key('entry-push-tip-hide'));
    expect(find.byKey(_tip), findsNothing);
    expect(await push.reminder(), isNull);

    await tester.pumpWidget(const SizedBox());
    await open(tester, answered: false, hidden: true);
    expect(find.byKey(_tip), findsNothing);
  });

  testWidgets('AC-06.50 no push here: Home is unchanged', (tester) async {
    phone.supported = false;
    await open(tester, answered: false);
    expect(find.byKey(_tip), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester, withPush: false);
    expect(find.byKey(_explanation), findsNothing);
  });

  testWidgets('the tip is in Hebrew too, fits large text and is '
      'accessible', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, answered: false, locale: const Locale('he'));
    expect(find.text('התראות על כניסות כבויות בטלפון הזה'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectMeetsAccessibilityGuidelines(tester);
  });
}
