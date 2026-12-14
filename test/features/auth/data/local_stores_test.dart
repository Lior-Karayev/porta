import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/data/local/local_session_store.dart';
import 'package:porta/features/auth/data/local/local_string_storage.dart';
import 'package:porta/features/auth/data/local/local_user_store.dart';
import 'package:porta/features/auth/data/local/password_hasher.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LocalSessionStore', () {
    test('saves and reads exactly the user id and the time', () async {
      final storage = InMemoryStringStorage();
      final store = LocalSessionStore(storage);
      final at = DateTime.utc(2026, 12, 15, 10, 30);
      await store.write(userId: 'u1', lastAuthenticatedAt: at);
      final read = await store.read();
      expect(read!.userId, 'u1');
      expect(read.lastAuthenticatedAt, at);
      expect(storage.values.values.single, isNot(contains('role')));
    });

    test('clear removes it', () async {
      final store = LocalSessionStore(InMemoryStringStorage());
      await store.write(userId: 'u1', lastAuthenticatedAt: DateTime.utc(2026));
      await store.clear();
      expect(await store.read(), isNull);
    });
  });

  group('LocalUserStore', () {
    const user = StoredUser(
      user: AppUser(
        id: 'u1',
        fullName: 'Noa',
        email: 'noa@example.com',
        role: UserRole.resident,
        membershipStatus: MembershipStatus.approved,
        communityId: 'c1',
      ),
      password: SaltedHash(salt: 's', hash: 'h'),
    );

    test('round-trips users', () async {
      final store = LocalUserStore(InMemoryStringStorage());
      expect(await store.readAll(), isEmpty);
      await store.writeAll([user]);
      final read = (await store.readAll()).single;
      expect(read.user, user.user);
      expect(read.password.salt, 's');
      expect(read.password.hash, 'h');
    });

    test('corrupt data throws FormatException', () async {
      for (final junk in [
        '{}',
        '[1]',
        '[{"id":"u"}]',
        '[{"id":"u","fullName":"n","email":"e","role":"god",'
            '"membershipStatus":"approved","passwordSalt":"s",'
            '"passwordHash":"h"}]',
        'not json',
      ]) {
        final storage = InMemoryStringStorage({
          LocalUserStore.storageKey: junk,
        });
        await expectLater(
          LocalUserStore(storage).readAll(),
          throwsFormatException,
          reason: junk,
        );
      }
    });
  });

  group('SharedPreferencesStringStorage', () {
    test('saves, reads and removes strings', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SharedPreferencesStringStorage(
        await SharedPreferences.getInstance(),
      );
      expect(await storage.read('k'), isNull);
      await storage.write('k', 'v');
      expect(await storage.read('k'), 'v');
      await storage.remove('k');
      expect(await storage.read('k'), isNull);
    });
  });
}
