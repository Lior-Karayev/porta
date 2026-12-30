// P-F05.3: one phone, one account, and no pushes for somebody who left.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/device_push_registration.dart';
import 'package:porta/features/activity/domain/device_registry.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_push.dart';

const _offline = DeviceRegistryUnavailableFailure();

AppUser _user(
  String id, [
  MembershipStatus status = MembershipStatus.approved,
]) => AppUser(
  id: id,
  fullName: 'Test User',
  email: '$id@example.com',
  role: UserRole.resident,
  membershipStatus: status,
  communityId: 'community-1',
);

void main() {
  late FakePhonePush phone;
  late FakeDeviceRegistry server;
  late PreSignOutHooks hooks;
  late SharedPreferences storage;
  late DevicePushRegistration push;
  AppUser? user;

  /// Starts the app: a new object over what the phone has stored.
  DevicePushRegistration start() {
    hooks = PreSignOutHooks();
    final created = DevicePushRegistration(
      phone: phone,
      registry: server,
      storage: storage,
      currentUser: () => user,
      hooks: hooks,
      timeout: const Duration(milliseconds: 50),
    );
    addTearDown(created.dispose);
    return push = created;
  }

  Future<void> switchTo(AppUser? next) async {
    user = next;
    push.onSessionChanged();
    await pumpEventQueue();
  }

  /// A normal sign-out: the hooks run while the session still exists.
  Future<void> signOut() async {
    await hooks.runAll(timeout: const Duration(seconds: 1));
    await switchTo(null);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await SharedPreferences.getInstance();
    user = _user('a');
    phone = FakePhonePush();
    server = FakeDeviceRegistry(() => user?.id);
    start();
  });

  group('asking (rule 6)', () {
    test('AC-06.47 nothing is registered before the resident agrees, also '
        'where Android allows it by itself', () async {
      await push.sync();
      expect(phone.registered, isFalse);
      expect(server.registrations, 0);
      expect(await push.shouldExplain(), isTrue);
    });

    test('"Allow" opens the question of Android and registers', () async {
      phone.allowed = false;
      await push.allow();
      expect(phone.asked, 1);
      expect(server.owners, {'phone-1': 'a'});
      expect(await push.shouldExplain(), isFalse);
    });

    test('AC-06.47 after a refusal nothing is registered or asked again; a '
        'later yes in the settings is found', () async {
      phone.answersYes = false;
      await push.allow();
      expect(phone.registered, isFalse);
      start();
      expect(await push.shouldExplain(), isFalse);
      await push.sync();
      expect(phone.asked, 1);

      phone.allowed = true;
      await push.sync();
      expect(server.owners, {'phone-1': 'a'});
    });

    test('"Not now" is remembered', () async {
      await push.notNow();
      start();
      await push.sync();
      expect(await push.shouldExplain(), isFalse);
      expect(phone.registered, isFalse);
    });

    test('no explanation for somebody who is not approved, or on a phone '
        'without push (AC-06.50)', () async {
      user = _user('a', MembershipStatus.pending);
      expect(await push.shouldExplain(), isFalse);
      user = _user('a');
      phone.supported = false;
      expect(await push.shouldExplain(), isFalse);
      await push.allow();
      expect(phone.registered, isFalse);
    });
  });

  group('AC-06.13 one row for the phone', () {
    setUp(() => push.allow());

    test('every app start registers again and changes nothing', () async {
      final before = server.registrations;
      start();
      await push.sync();
      expect(server.registrations, before + 1);
      expect(server.owners, {'phone-1': 'a'});
    });

    test('a new ID replaces the old one', () async {
      phone.changeId('phone-2');
      await pumpEventQueue();
      expect(server.owners, {'phone-2': 'a'});
    });

    test('a new ID that cannot be sent yet is sent when the server is back, '
        'and the old row goes', () async {
      server.failWith = _offline;
      phone.changeId('phone-2');
      await pumpEventQueue();
      expect(phone.registered, isTrue, reason: 'still the phone of A');
      server.failWith = null;
      push.onReachable();
      await pumpEventQueue();
      expect(server.owners, {'phone-2': 'a'});
    });

    test('sign-out deletes the row and leaves the push service', () async {
      await signOut();
      expect(server.owners, isEmpty);
      expect(phone.registered, isFalse);
    });

    test('an ID that changes while the registration runs is not '
        'missed', () async {
      server.gate = Completer();
      final running = push.sync();
      await pumpEventQueue();
      phone.changeId('phone-2');
      await pumpEventQueue();
      server.gate!.complete();
      await running;
      expect(server.owners, {'phone-2': 'a'});
    });

    test('a registration that keeps failing does not start itself '
        'again', () async {
      server.failWith = _offline;
      final before = server.registrations;
      await push.sync();
      await pumpEventQueue();
      expect(server.registrations, before + 1);
    });

    test('a new ID while signed out registers nothing', () async {
      await signOut();
      final before = server.registrations;
      phone.changeId('phone-2');
      await pumpEventQueue();
      expect(server.registrations, before);
    });

    test('nothing is repeated when nothing is left to do', () async {
      final before = server.registrations;
      push
        ..onReachable()
        ..onSessionChanged();
      await pumpEventQueue();
      expect(server.registrations, before);
    });
  });

  group('AC-06.45 leaving without a session', () {
    setUp(() => push.allow());

    test('sign-out without a connection: the push service is left at the next '
        'connection, and nothing registers before the next sign-in', () async {
      server.failWith = _offline;
      phone.unregisterFails = StateError('offline');
      await signOut();
      expect(phone.registered, isTrue);
      final before = server.registrations;

      phone.unregisterFails = null;
      push.onReachable();
      await pumpEventQueue();
      expect(phone.registered, isFalse);
      expect(server.registrations, before);
    });

    test('the app was closed in between', () async {
      phone.unregisterFails = StateError('offline');
      await signOut();
      phone.unregisterFails = null;
      start();
      await push.sync();
      expect(phone.registered, isFalse);
    });

    test('the server ended the session, so no hook ran', () async {
      await switchTo(null);
      expect(phone.registered, isFalse);
    });

    test('a push service that does not answer is asked again', () async {
      phone.unregisterFails = TimeoutException('slow');
      await switchTo(null);
      phone.unregisterFails = null;
      await push.sync();
      expect(phone.registered, isFalse);
    });
  });

  group('AC-06.44 the next person on the phone', () {
    setUp(() async {
      await push.allow();
      // A leaves without a connection: the row and the registration stay.
      server.failWith = _offline;
      phone.unregisterFails = StateError('offline');
      await signOut();
      expect(server.owners, {'phone-1': 'a'});
      expect(phone.registered, isTrue);
      phone.unregisterFails = null;
    });

    test('an approved resident takes the phone over', () async {
      server.failWith = null;
      await switchTo(_user('b'));
      expect(server.owners, {'phone-1': 'b'});
      expect(phone.registered, isTrue);
    });

    test('R286-1 the server does not answer: the phone leaves the push '
        'service, and is registered when the server is back', () async {
      await switchTo(_user('b'));
      expect(server.owners, {'phone-1': 'a'});
      expect(phone.registered, isFalse);

      server.failWith = null;
      push.onReachable();
      await pumpEventQueue();
      expect(server.owners, {'phone-1': 'b'});
      expect(phone.registered, isTrue);
    });

    test('R286-1 the same after an earlier clean end, because the phone keeps '
        'its ID', () async {
      await push.sync();
      expect(phone.registered, isFalse);
      await switchTo(_user('b'));
      expect(server.owners, {'phone-1': 'a'});
      expect(phone.registered, isFalse);
    });

    test('R286-2 somebody who is not approved: the phone leaves, and is '
        'registered once they are approved', () async {
      server.failWith = null;
      await switchTo(_user('b', MembershipStatus.pending));
      expect(phone.registered, isFalse);
      expect(server.owners, {'phone-1': 'a'});

      await switchTo(_user('b'));
      expect(server.owners, {'phone-1': 'b'});
    });

    test('R286-2 the server refuses although the app thinks they are '
        'approved', () async {
      server.failWith = const DeviceNotAllowedFailure();
      await switchTo(_user('b'));
      expect(phone.registered, isFalse);
    });

    test('notifications are blocked in Android: the phone leaves', () async {
      phone.allowed = false;
      await switchTo(_user('b'));
      expect(phone.registered, isFalse);
    });
  });

  test('signing out while the registration runs ends with nothing '
      'registered', () async {
    server.gate = Completer();
    final allowing = push.allow();
    await pumpEventQueue();
    await switchTo(null);
    server.gate!.complete();
    await allowing;
    expect(phone.registered, isFalse);
  });

  test('somebody else signs in while the registration runs', () async {
    server.gate = Completer();
    final allowing = push.allow();
    await pumpEventQueue();
    await switchTo(_user('b'));
    server.gate!.complete();
    await allowing;
    expect(server.owners, {'phone-1': 'b'});
  });

  test('a damaged mark counts as registered for nobody', () async {
    await push.allow();
    for (final key in storage.getKeys()) {
      if (storage.get(key) is String) await storage.setString(key, 'x');
    }
    server.failWith = _offline;
    start();
    await push.sync();
    expect(phone.registered, isFalse);
  });

  test('a removed resident no longer receives anything', () async {
    await push.allow();
    await switchTo(_user('a', MembershipStatus.removed));
    expect(phone.registered, isFalse);
  });
}
