// P-F05.3: one phone, one account, and no pushes for somebody who left.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/device_push_registration.dart';
import 'package:porta/features/activity/domain/device_registry.dart';
import 'package:porta/features/activity/domain/entry_push_consent.dart';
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

/// Reads what the phone has stored, but can save nothing more.
class _FullStorage implements SharedPreferences {
  _FullStorage(this._stored);

  final SharedPreferences _stored;

  @override
  bool? getBool(String key) => _stored.getBool(key);

  @override
  String? getString(String key) => _stored.getString(key);

  @override
  Future<bool> setBool(String key, bool value) async => false;

  @override
  Future<bool> setString(String key, String value) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakePhonePush phone;
  late FakeDeviceRegistry server;
  late PreSignOutHooks hooks;
  late SharedPreferences storage;
  late DevicePushRegistration push;
  // Long, so that only the tests about it see a repeat.
  var retryAfter = const Duration(minutes: 1);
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
      firstRetry: retryAfter,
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
    retryAfter = const Duration(minutes: 1);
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

    test('PR314-C1 the answer belongs to the resident, not to the '
        'phone', () async {
      await push.allow();
      await signOut();
      await switchTo(_user('b'));
      expect(phone.registered, isFalse);
      expect(await push.shouldExplain(), isTrue);
      await push.notNow();
      await signOut();
      await switchTo(_user('a'));
      expect(await push.shouldExplain(), isFalse);
      expect(server.owners, {'phone-1': 'a'});
    });

    test('AC-06.74 the tip on Home: from the next start on, for each resident, '
        'until it is hidden', () async {
      expect(await push.reminder(), isNull);
      await push.notNow();
      expect(await push.reminder(), isNull);
      start();
      expect(await push.reminder(), EntryPushOnPhone.off);
      await switchTo(_user('b'));
      expect(await push.reminder(), isNull);
      await switchTo(_user('a'));
      await push.hideReminder();
      start();
      expect(await push.reminder(), isNull);
      expect(await push.onThisPhone(), EntryPushOnPhone.off);
    });

    test('AC-06.73 what S-12 says about this phone', () async {
      Future<void> says(EntryPushOnPhone expected) async =>
          expect(await push.onThisPhone(), expected);
      await says(EntryPushOnPhone.off);
      await push.notNow();
      await says(EntryPushOnPhone.off);
      phone.answersYes = false;
      await push.allow();
      await says(EntryPushOnPhone.blocked);
      phone.allowed = true;
      await says(EntryPushOnPhone.on);
      phone.supported = false;
      await says(EntryPushOnPhone.unavailable);
      phone
        ..supported = true
        ..allowedFails = StateError('x');
      await says(EntryPushOnPhone.unavailable);
      await switchTo(_user('a', MembershipStatus.pending));
      await says(EntryPushOnPhone.unavailable);
    });

    test('PR314-F6 an answer that cannot be saved registers nothing, and is '
        'asked again', () async {
      storage = _FullStorage(storage);
      start();
      await push.allow();
      expect(phone.registered, isFalse);
      expect(await push.shouldExplain(), isTrue);
    });

    test('PR314-C1 "Allow" is the way back after "Not now"', () async {
      await push.notNow();
      expect(phone.registered, isFalse);
      await push.allow();
      expect(server.owners, {'phone-1': 'a'});
    });

    test('notifications that are blocked later in Android end the '
        'registration, and a new yes starts it again', () async {
      await push.allow();
      phone.allowed = false;
      await push.sync();
      expect(phone.registered, isFalse);
      expect(server.owners, isEmpty);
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
      // B agreed on this phone at an earlier time.
      await storage.setBool('porta.push.choice.b', true);
    });

    test('an approved resident who did not agree here gets nothing, and the '
        'phone leaves', () async {
      await storage.remove('porta.push.choice.b');
      server.failWith = null;
      await switchTo(_user('b'));
      expect(phone.registered, isFalse);
      expect(await push.shouldExplain(), isTrue);
    });

    for (final (name, fail) in <(String, void Function())>[
      (
        'whether the phone can receive pushes',
        () {
          phone.supportedFails = StateError('x');
        },
      ),
      (
        'whether Android allows them',
        () {
          phone.allowedFails = StateError('x');
        },
      ),
      ('the registration', () => phone.registerFails = StateError('x')),
      (
        'the first question to answer in time',
        () {
          phone.supportedGate = Completer();
        },
      ),
      (
        'the second question to answer in time',
        () {
          phone.allowedGate = Completer();
        },
      ),
    ]) {
      test('PR314-C3 a failure of $name: the phone leaves', () async {
        server.failWith = null;
        fail();
        await switchTo(_user('b'));
        // Longer than the time limit of a call.
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(phone.registered, isFalse);
      });
    }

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

  group('PR314 late answers and repeats', () {
    /// Longer than the time limit of a call.
    Future<void> limit() =>
        Future<void>.delayed(const Duration(milliseconds: 80));

    test('C4 a registration that ends after its time limit, when nobody is '
        'signed in, is undone', () async {
      phone.registerGate = Completer();
      await push.allow();
      await signOut();
      phone.registerGate!.complete();
      await pumpEventQueue();
      expect(phone.registered, isFalse);
      // Nothing is left behind for the next start either.
      start();
      await push.sync();
      expect(phone.registered, isFalse);
    });

    test('C4 a registration that ends late for the same resident is '
        'completed', () async {
      phone.registerGate = Completer();
      await push.allow();
      expect(server.owners, isEmpty);
      phone.registerGate!.complete();
      await pumpEventQueue();
      expect(server.owners, {'phone-1': 'a'});
      expect(phone.registrations, 2);
    });

    test('S4 leaving that ends late does not switch off the next '
        'resident', () async {
      await push.allow();
      await storage.setBool('porta.push.choice.b', true);
      phone.unregisterGate = Completer();
      await signOut();
      await limit();
      await switchTo(_user('b'));
      phone.unregisterGate!.complete();
      await pumpEventQueue();
      expect(server.owners, {'phone-1': 'b'});
      expect(phone.registered, isTrue);
    });

    test('C5 what failed is repeated on a timer, without any signal', () async {
      retryAfter = const Duration(milliseconds: 20);
      start();
      await push.allow();
      phone.unregisterFails = StateError('x');
      await signOut();
      expect(phone.registered, isTrue);
      phone.unregisterFails = null;
      await limit();
      expect(phone.registered, isFalse);
    });

    test('S2 a connection that returns during a run is not missed', () async {
      await push.allow();
      server.failWith = _offline;
      server.gate = Completer();
      phone.changeId('phone-2');
      await pumpEventQueue();
      server.failWith = null;
      push.onReachable();
      server.gate!.complete();
      await pumpEventQueue();
      expect(server.owners, containsPair('phone-2', 'a'));
    });

    test('C6 nothing happens before the first sync, when the session may not '
        'be restored', () async {
      await push.allow();
      push.dispose();
      user = null;
      start();
      phone.changeId('phone-2');
      push.onReachable();
      await pumpEventQueue();
      expect(phone.registered, isTrue);
      await switchTo(_user('a'));
      expect(server.owners, {'phone-2': 'a'});
    });

    test('C7 an ID that is reported before a failure causes one more run at '
        'most', () async {
      phone
        ..reportsBeforeFailure = true
        ..registerFails = StateError('x');
      await push.allow();
      await pumpEventQueue();
      expect(phone.registrations, lessThanOrEqualTo(2));
    });

    test('C10 a refusal of somebody the app thinks is approved is '
        'repeated', () async {
      server.failWith = const DeviceNotAllowedFailure();
      await push.allow();
      expect(phone.registered, isFalse);
      server.failWith = null;
      push.onReachable();
      await pumpEventQueue();
      expect(server.owners, {'phone-1': 'a'});
    });

    test('F10 signing out while the server stores the phone leaves no '
        'row', () async {
      server.gate = Completer();
      final allowing = push.allow();
      await pumpEventQueue();
      final leaving = signOut();
      await pumpEventQueue();
      server.gate!.complete();
      await (allowing, leaving).wait;
      await pumpEventQueue();
      expect(server.owners, isEmpty);
      expect(phone.registered, isFalse);
    });

    test('PR322-F1 a server that does not answer in time does not keep the row '
        'from being deleted', () async {
      await push.allow();
      expect(server.owners, {'phone-1': 'a'});
      server.gate = Completer();
      unawaited(push.sync());
      await pumpEventQueue();
      await hooks.runAll(timeout: DevicePushRegistration.storeWait * 2);
      expect(server.owners, isEmpty);
    });

    test('F10 signing out deletes the row of a new ID whose answer was '
        'lost', () async {
      await push.allow();
      phone.id = 'phone-2';
      server.answerLost = true;
      await push.sync();
      expect(server.owners, containsPair('phone-2', 'a'));
      server.answerLost = false;
      await signOut();
      expect(server.owners, isEmpty);
    });

    test('F10 a leave from before the latest registration does not end '
        'it', () async {
      await push.allow();
      await storage.setBool('porta.push.choice.b', true);
      final slow = phone.unregisterGate = Completer();
      await signOut();
      await limit();
      await switchTo(_user('b'));
      expect(server.owners, {'phone-1': 'b'});
      phone.unregisterGate = null;
      final leaving = signOut();
      await pumpEventQueue();
      expect(phone.leaves, 1);
      slow.complete();
      await leaving;
      await pumpEventQueue();
      expect(phone.leaves, 2);
      expect(phone.registered, isFalse);
      expect(storage.getString('porta.push.registration'), isNull);
    });

    test('F7 without room for the mark the phone is not registered', () async {
      await push.allow();
      await signOut();
      phone.registrations = 0;
      storage = _FullStorage(storage);
      start();
      await switchTo(_user('a'));
      await push.sync();
      expect(phone.registrations, 0);
      expect(phone.registered, isFalse);
    });

    testWidgets('F7 the pause doubles up to 15 minutes', (tester) async {
      retryAfter = const Duration(minutes: 5);
      server.failWith = _offline;
      start();
      await push.allow();
      for (final minutes in [5, 10, 15, 15]) {
        final before = server.registrations;
        await tester.pump(Duration(minutes: minutes, seconds: -1));
        expect(server.registrations, before, reason: 'before $minutes');
        await tester.pump(const Duration(seconds: 1));
        expect(server.registrations, before + 1, reason: 'after $minutes');
      }
      push.dispose();
    });

    test('after dispose nothing is repeated', () async {
      retryAfter = const Duration(milliseconds: 10);
      server.failWith = _offline;
      start();
      await push.allow();
      push.dispose();
      final before = server.registrations;
      await limit();
      await push.sync();
      expect(server.registrations, before);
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
    await storage.setBool('porta.push.choice.b', true);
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
