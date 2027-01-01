import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/permissions/data/local/permission_cache.dart';
import 'package:porta/features/permissions/data/permission_view_json.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_server_permissions.dart';

AppUser _user(
  String id, {
  String? communityId = 'community-demo',
  MembershipStatus status = MembershipStatus.approved,
}) => AppUser(
  id: id,
  fullName: 'Test User',
  email: '$id@example.com',
  role: UserRole.resident,
  membershipStatus: status,
  communityId: communityId,
);

void main() {
  const ownKey = 'porta.permissionCache.user-resident';
  late SharedPreferences storage;
  late FakeClock clock;
  AppUser? user;
  late PermissionCache cache;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = await SharedPreferences.getInstance();
    await storage.clear();
    clock = FakeClock();
    user = _user('user-resident');
    cache = PermissionCache(
      storage: storage,
      clock: clock,
      currentUser: () => user,
    );
  });

  Future<void> save() => cache.save(
    views: [sampleView()],
    timeZone: 'Asia/Jerusalem',
    gateNames: const {'gate-main': 'Main'},
  );

  test('the copy comes back as it was saved', () async {
    await save();
    final copy = (await cache.read())!;
    expect(copy.savedAt, clock.now());
    expect(copy.timeZone, 'Asia/Jerusalem');
    expect(copy.gateNames, {'gate-main': 'Main'});
    expect(
      permissionViewToJson(copy.views.single),
      permissionViewToJson(sampleView()),
    );
  });

  test('one newer permission is replaced, and the time of the copy stays '
      '(AC-04.5)', () async {
    final other = sampleView(id: 'perm-2', guestName: 'Dan');
    await cache.save(
      views: [sampleView(), other],
      timeZone: 'Asia/Jerusalem',
      gateNames: const {'gate-main': 'Main'},
    );
    final savedAt = clock.now();
    clock.advance(const Duration(minutes: 5));
    await cache.replace(sampleView(guestName: 'Changed'));
    final copy = (await cache.read())!;
    final names = [for (final view in copy.views) view.permission.guestName];
    expect(names, ['Changed', 'Dan']);
    expect(copy.savedAt, savedAt);
    expect(copy.timeZone, 'Asia/Jerusalem');
    expect(copy.gateNames, {'gate-main': 'Main'});
  });

  test('replace adds nothing: no copy, an unknown permission, or one of '
      'somebody else', () async {
    await cache.replace(sampleView());
    expect(storage.getKeys(), isEmpty);
    await save();
    final before = storage.getString(ownKey);
    await cache.replace(sampleView(id: 'perm-2'));
    await cache.replace(sampleView(residentId: 'user-2'));
    await cache.replace(sampleView(communityId: 'community-2'));
    expect(storage.getString(ownKey), before);
  });

  test('another user never gets it, and it is deleted when they sign in '
      '(AC-01.36)', () async {
    await save();
    user = _user('user-2');
    expect(await cache.read(), isNull);
    cache.onSessionChanged();
    await pumpEventQueue();
    expect(storage.containsKey(ownKey), isFalse);
  });

  test('an answer that arrives after another user signed in is not saved '
      '(AC-01.36)', () async {
    user = _user('user-2');
    await save();
    expect(storage.getKeys(), isEmpty);
  });

  test('a copy of an earlier community is deleted, not shown', () async {
    await save();
    user = _user('user-resident', communityId: 'community-2');
    expect(await cache.read(), isNull);
    expect(storage.containsKey(ownKey), isFalse);
  });

  test('it is deleted as soon as the app or the server knows of a move to '
      'another community', () async {
    await save();
    user = _user('user-resident', communityId: 'community-2');
    cache.onSessionChanged();
    await pumpEventQueue();
    expect(storage.containsKey(ownKey), isFalse);

    user = _user('user-resident');
    await save();
    await cache.save(
      views: [sampleView(communityId: 'community-2')],
      timeZone: null,
      gateNames: const {},
    );
    expect(storage.containsKey(ownKey), isFalse);
  });

  test('it is deleted at sign-out and when the membership ends', () async {
    await save();
    await cache.forget('user-resident');
    expect(storage.containsKey(ownKey), isFalse);

    await save();
    user = _user('user-resident', status: MembershipStatus.removed);
    cache.onSessionChanged();
    await pumpEventQueue();
    expect(storage.containsKey(ownKey), isFalse);
  });

  test('a session that says the same again deletes nothing, also before the '
      'saved session is restored', () async {
    await save();
    user = null;
    final starting = PermissionCache(
      storage: storage,
      clock: clock,
      currentUser: () => user,
    );
    starting.onSessionChanged();
    await pumpEventQueue();
    expect(storage.containsKey(ownKey), isTrue);

    user = _user('user-resident');
    await starting.keepOnlyCurrent();
    expect(await starting.read(), isNotNull);
    user = null;
    await starting.keepOnlyCurrent();
    expect(storage.containsKey(ownKey), isFalse);
  });

  test('a copy older than 30 days is deleted', () async {
    await save();
    clock.advance(const Duration(days: 30));
    expect(await cache.read(), isNotNull);
    clock.advance(const Duration(seconds: 1));
    expect(await cache.read(), isNull);
    expect(storage.containsKey(ownKey), isFalse);
  });

  for (final damaged in [
    'not json',
    '[]',
    '{"v":2}',
    '{"v":1,"communityId":"community-demo","savedAt":"2026-12-15T09:00:00Z",'
        '"timeZone":null,"gateNames":{},"permissions":[{"id":"x"}]}',
  ]) {
    test('a damaged copy is no copy: $damaged', () async {
      await storage.setString(ownKey, damaged);
      expect(await cache.read(), isNull);
      expect(storage.containsKey(ownKey), isFalse);
    });
  }
}
