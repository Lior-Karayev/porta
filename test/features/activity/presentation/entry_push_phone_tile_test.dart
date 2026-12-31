// P-F05.3 AC-06.73 and P-F05.4 AC-06.59: this phone's own row on S-12.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porta/app/router.dart';
import 'package:porta/features/activity/data/device_push_registration.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';

import '../../../helpers/accessibility.dart';
import '../../../helpers/fake_push.dart';
import '../../../helpers/pump_app.dart';

const _row = Key('entry-push-phone');
const _action = Key('entry-push-phone-action');
const _off = 'Entry notifications are off on this phone';
const _blocked = 'Notifications are blocked on this phone';

void main() {
  late FakePhonePush phone;
  late FakeDeviceRegistry server;

  setUp(() => phone = FakePhonePush());

  Future<void> open(
    WidgetTester tester, {
    bool withPush = true,
    Locale locale = const Locale('en'),
  }) async {
    final deps = await buildDependencies(
      signedIn: true,
      withActivity: true,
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
    await pumpAppWith(
      tester,
      deps,
      locale: locale,
      initialLocation: AppRoutes.settingsPath,
    );
  }

  Future<void> tapAction(WidgetTester tester) async {
    await tester.tap(find.byKey(_action));
    await tester.pumpAndSettle();
  }

  testWidgets('AC-06.73 "Turn on" asks and registers, then the row '
      'goes', (tester) async {
    await open(tester);
    expect(find.text(_off), findsOneWidget);
    await tapAction(tester);
    expect(phone.asked, 1);
    expect(server.owners, {'phone-1': 'user-resident'});
    expect(find.byKey(_row), findsNothing);
  });

  testWidgets('AC-06.59 blocked by Android: it says so, opens the settings, '
      'and goes after returning with notifications allowed', (tester) async {
    phone
      ..allowed = false
      ..answersYes = false;
    await open(tester);
    await tapAction(tester);
    expect(find.text(_blocked), findsOneWidget);
    expect(phone.registered, isFalse);

    await tapAction(tester);
    expect(phone.settingsOpened, 1);
    expect(find.text(_blocked), findsOneWidget);

    phone.allowed = true;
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
    expect(find.byKey(_row), findsNothing);
  });

  testWidgets('a build or a phone without push shows no row '
      '(AC-06.50)', (tester) async {
    phone.supported = false;
    await open(tester);
    expect(find.byKey(_row), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester, withPush: false);
    expect(find.byKey(_row), findsNothing);
    expect(find.byKey(const Key('entry-notifications-switch')), findsOneWidget);
  });

  testWidgets('the row is in Hebrew too and is accessible', (tester) async {
    await open(tester, locale: const Locale('he'));
    expect(find.text('התראות על כניסות כבויות בטלפון הזה'), findsOneWidget);
    await expectMeetsAccessibilityGuidelines(tester);
  });
}
