import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/activity/data/activity_cache_cleaner.dart';
import 'package:porta/features/activity/data/activity_reader.dart';
import 'package:porta/features/activity/data/local/activity_cache.dart';
import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:porta/features/activity/domain/access_event_repository.dart';
import 'package:porta/features/activity/domain/activity_rules.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_repository.dart';
import 'package:porta/features/auth/domain/pre_sign_out_hooks.dart';
import 'package:porta/features/auth/presentation/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/fake_clock.dart';

/// The server: answers with [events], or throws [failure]. While [gate] is
/// set, an answer waits for it.
class FakeServer implements AccessEventRepository {
  List<AccessEvent> events = const [];
  AccessEventFailure? failure;
  Completer<void>? gate;

  @override
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  }) async {
    await gate?.future;
    if (failure case final failure?) throw failure;
    return filterAccessEvents(
      events,
      permissionId: permissionId,
      result: result,
    );
  }
}

/// An [AuthRepository] whose session the test sets with [emit].
class FakeAuth implements AuthRepository {
  final _changes = StreamController<AuthSession?>.broadcast(sync: true);
  AuthSession? saved;

  void emit(AuthSession? session) => _changes.add(saved = session);

  @override
  Future<AuthSession?> currentSession() async => saved;

  @override
  Stream<AuthSession?> sessionChanges() => _changes.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppUser user(
  String id, {
  String? community = 'community-1',
  MembershipStatus status = MembershipStatus.approved,
}) => AppUser(
  id: id,
  fullName: id,
  email: '$id@example.com',
  role: UserRole.resident,
  membershipStatus: status,
  communityId: community,
);

void main() {
  late FakeClock clock;
  late SharedPreferences storage;
  late ActivityCache cache;

  const keyA = 'porta.activityCache.a';

  setUp(() async {
    clock = FakeClock();
    SharedPreferences.setMockInitialValues({'porta.other': 'kept'});
    storage = await SharedPreferences.getInstance();
    cache = ActivityCache(storage: storage, clock: clock);
  });

  /// Event number [n]; a higher number is newer.
  AccessEvent event(
    int n, {
    AccessResult result = AccessResult.granted,
    String permission = 'permission-1',
  }) => AccessEvent(
    id: 'event-${'$n'.padLeft(3, '0')}',
    kind: AccessEventKind.receipt,
    occurredAt: DateTime.utc(2026, 12, 1).add(Duration(minutes: n)),
    channel: AccessChannel.web,
    result: result,
    reason: result == AccessResult.denied ? AccessReason.suspended : null,
    permissionId: permission,
    requestedGateId: 'gate-1',
    requestedGateName: 'Old gate',
    guestNameSnapshot: 'Noa',
  );

  Future<void> save(String userId, List<AccessEvent> events) => cache.save(
    userId: userId,
    communityId: 'community-1',
    events: events,
    loadedAt: clock.now(),
  );

  Future<SavedActivity?> read(
    String userId, {
    String community = 'community-1',
  }) => cache.read(userId: userId, communityId: community);

  group('ActivityCache', () {
    test('returns what was saved, with the gate name (AC-06.69)', () async {
      final summary = AccessEvent(
        id: 'summary',
        kind: AccessEventKind.rateLimitSummary,
        occurredAt: DateTime.utc(2026, 12, 2),
        channel: AccessChannel.app,
        result: AccessResult.denied,
        reason: AccessReason.rateLimited,
        attemptCount: 30,
      );
      await save('a', [summary, event(1)]);
      final copy = (await read('a'))!;

      expect(copy.loadedAt, clock.now());
      expect(copy.events.first.attemptCount, 30);
      expect(copy.events.first.reason, AccessReason.rateLimited);
      expect(copy.events.last.requestedGateName, 'Old gate');
      expect(copy.events.last.guestNameSnapshot, 'Noa');
      expect(copy.events.last.occurredAt, event(1).occurredAt);
    });

    test('an empty history is a copy too', () async {
      await save('a', const []);
      expect((await read('a'))!.events, isEmpty);
    });

    test('keeps one copy per account', () async {
      await save('a', [event(1)]);
      await save('b', [event(2)]);
      expect((await read('a'))!.events.single.id, 'event-001');
      expect((await read('b'))!.events.single.id, 'event-002');
    });

    test('a copy of another community is deleted (AC-06.68)', () async {
      await save('a', [event(1)]);
      expect(await read('a', community: 'community-2'), isNull);
      expect(storage.containsKey(keyA), isFalse);
    });

    test('a copy lives 30 days (AC-06.34)', () async {
      await save('a', [event(1)]);
      clock.advance(const Duration(days: 30));
      expect(await read('a'), isNotNull);
      clock.advance(const Duration(seconds: 1));
      expect(await read('a'), isNull);
      expect(storage.containsKey(keyA), isFalse);
    });

    test('a copy from the far future is deleted', () async {
      await save('a', [event(1)]);
      clock.advance(const Duration(days: -31));
      expect(await read('a'), isNull);
    });

    test('a damaged copy is ignored and deleted (AC-06.34)', () async {
      await save('a', [event(1), event(2, result: AccessResult.denied)]);
      final good = storage.getString(keyA)!;

      String changed(void Function(Map<String, dynamic> record) change) {
        final record = jsonDecode(good) as Map<String, dynamic>;
        change(record);
        return jsonEncode(record);
      }

      Map<String, dynamic> denied(Map<String, dynamic> record) =>
          (record['events'] as List)[1] as Map<String, dynamic>;

      for (final text in [
        '',
        '{',
        '[]',
        'null',
        changed((r) => r['v'] = 2),
        changed((r) => r['loadedAt'] = 'yesterday'),
        changed((r) => r.remove('events')),
        changed((r) => denied(r)['kind'] = 'other'),
        changed((r) => denied(r)['reasonCode'] = 'NEW_REASON'),
        changed((r) => denied(r).remove('id')),
      ]) {
        await storage.setString(keyA, text);
        expect(await read('a'), isNull, reason: text);
        expect(storage.containsKey(keyA), isFalse, reason: text);
      }
      // A value of another type under the same key.
      await storage.setInt(keyA, 1);
      expect(await read('a'), isNull);
      expect(storage.containsKey(keyA), isFalse);
    });

    test('clearOthers keeps only the copy of the user', () async {
      await save('a', [event(1)]);
      await save('b', [event(2)]);
      await cache.clearOthers('b');
      expect(storage.getKeys(), {'porta.other', 'porta.activityCache.b'});
      await cache.clearOthers(null);
      expect(storage.getKeys(), {'porta.other'});
    });
  });

  group('ActivityReader', () {
    late FakeServer server;
    AppUser? signedIn;
    late ActivityReader reader;

    setUp(() {
      server = FakeServer();
      signedIn = user('a');
      reader = ActivityReader(
        events: server,
        currentUser: () => signedIn,
        clock: clock,
        cache: cache,
      );
    });

    test('offline, the saved rows come back with their load time '
        '(AC-06.28)', () async {
      server.events = [event(2), event(1)];
      final loadedAt = clock.now();
      final online = await reader.load();
      expect(online.savedAt, isNull);

      server.failure = const AccessEventsUnavailableFailure();
      clock.advance(const Duration(hours: 2));
      final offline = await reader.load();
      expect(offline.savedAt, loadedAt);
      expect(
        [for (final e in offline.events) e.id],
        [for (final e in online.events) e.id],
      );
    });

    test('offline without a copy, the failure is passed on (AC-06.30)', () {
      server.failure = const AccessEventsUnavailableFailure();
      expect(reader.load(), throwsA(isA<AccessEventsUnavailableFailure>()));
    });

    test('the filters work on the copy (AC-06.31)', () async {
      server.events = [
        event(3, result: AccessResult.denied),
        event(2, permission: 'permission-2'),
        event(1),
      ];
      await reader.load();
      server.failure = const AccessEventsUnavailableFailure();

      final denied = await reader.load(result: AccessResult.denied);
      expect(denied.events.single.id, 'event-003');
      expect(denied.savedAt, isNotNull);
      final other = await reader.load(permissionId: 'permission-2');
      expect(other.events.single.id, 'event-002');
    });

    test('the newest 100 are saved, and a filtered answer never replaces '
        'them (AC-06.35)', () async {
      server.events = [for (var n = 150; n > 0; n--) event(n)];
      expect((await reader.load()).events, hasLength(150));
      final copy = (await read('a'))!;
      expect(copy.events, hasLength(100));
      expect(copy.events.first.id, 'event-150');
      expect(copy.events.last.id, 'event-051');

      server.events = [event(200)];
      await reader.load(permissionId: 'permission-1');
      await reader.load(result: AccessResult.granted);
      expect((await read('a'))!.events, hasLength(100));
    });

    test('a refusal deletes the copy and is passed on (AC-06.33)', () async {
      server.events = [event(1)];
      await reader.load();
      server.failure = const AccessEventsNotAllowedFailure();
      await expectLater(
        reader.load(),
        throwsA(isA<AccessEventsNotAllowedFailure>()),
      );
      expect(storage.containsKey(keyA), isFalse);
    });

    test('an answer that comes after sign-out is not saved, and neither user '
        'gets the copy of the other (AC-06.67)', () async {
      for (final next in [
        null,
        user('b'),
        user('a', community: 'c2'),
        user('a', status: MembershipStatus.removed),
      ]) {
        signedIn = user('a');
        server
          ..events = [event(1)]
          ..failure = null
          ..gate = Completer();
        final load = reader.load();
        signedIn = next;
        server.gate!.complete();
        await load;
        expect(storage.getKeys(), {'porta.other'});
      }

      await save('b', [event(9)]);
      signedIn = user('a');
      server
        ..failure = const AccessEventsUnavailableFailure()
        ..gate = Completer();
      final load = reader.load();
      signedIn = user('b');
      server.gate!.complete();
      await expectLater(load, throwsA(isA<AccessEventsUnavailableFailure>()));
    });

    test('offline after the membership ended, the copy is not shown '
        '(PR256-F2; ActivityCacheCleaner deletes it)', () async {
      await save('a', [event(1)]);
      signedIn = user('a', community: null, status: MembershipStatus.none);
      server.failure = const AccessEventsUnavailableFailure();
      await expectLater(
        reader.load(),
        throwsA(isA<AccessEventsUnavailableFailure>()),
      );
    });

    test(
      'an empty filtered answer says whether there is any history',
      () async {
        expect(
          (await reader.load(result: AccessResult.denied)).historyIsEmpty,
          isTrue,
        );
        server.events = [event(1)];
        final online = await reader.load(result: AccessResult.denied);
        expect(online.events, isEmpty);
        expect(online.historyIsEmpty, isFalse);

        server.failure = const AccessEventsUnavailableFailure();
        final offline = await reader.load(result: AccessResult.denied);
        expect(offline.events, isEmpty);
        expect(offline.historyIsEmpty, isFalse);
        expect(offline.savedAt, isNotNull);
      },
    );

    test('without a cache (the demo) it only passes the calls on', () async {
      final plain = ActivityReader(
        events: server,
        currentUser: () => signedIn,
        clock: clock,
      );
      server.events = [event(1)];
      expect((await plain.load()).events, hasLength(1));
      expect(storage.getKeys(), {'porta.other'});
      server.failure = const AccessEventsUnavailableFailure();
      await expectLater(
        plain.load(),
        throwsA(isA<AccessEventsUnavailableFailure>()),
      );
    });
  });

  group('ActivityCacheCleaner', () {
    late FakeAuth auth;
    late SessionController session;
    late PreSignOutHooks hooks;
    late ActivityCacheCleaner cleaner;
    String? clientUser;

    AuthSession sessionOf(String id, {String? community = 'community-1'}) =>
        AuthSession(
          user: user(id, community: community),
          lastAuthenticatedAt: clock.now(),
        );

    setUp(() async {
      await save('a', [event(1)]);
      auth = FakeAuth();
      session = SessionController(authRepository: auth);
      hooks = PreSignOutHooks();
      clientUser = null;
      cleaner = ActivityCacheCleaner(
        cache: cache,
        currentUser: () => session.session?.user,
        hooks: hooks,
        hookUserId: () => clientUser,
      );
      session.addListener(cleaner.onSessionChanged);
    });

    tearDown(() => session.dispose());

    test('nothing is deleted before the session is restored, and a restored '
        'user keeps the copy', () async {
      expect(storage.containsKey(keyA), isTrue);
      auth.saved = sessionOf('a');
      await session.restore();
      await cleaner.onSessionRestored();
      expect(storage.containsKey(keyA), isTrue);
    });

    test('app start with nobody signed in deletes every copy: the server '
        'ended the session (AC-06.66)', () async {
      await session.restore();
      await cleaner.onSessionRestored();
      expect(storage.containsKey(keyA), isFalse);
    });

    test('sign-in of another user deletes the copy (AC-06.32)', () async {
      auth.emit(sessionOf('b'));
      await pumpEventQueue();
      expect(storage.containsKey(keyA), isFalse);
    });

    test('a session that ends while the app runs deletes the copy '
        '(AC-06.66)', () async {
      auth.emit(sessionOf('a'));
      await pumpEventQueue();
      expect(storage.containsKey(keyA), isTrue);
      auth.emit(null);
      await pumpEventQueue();
      expect(storage.containsKey(keyA), isFalse);
    });

    for (final community in [null, 'community-2']) {
      test('a user whose community becomes $community loses the copy '
          '(PR256-F2)', () async {
        auth.emit(sessionOf('a'));
        await pumpEventQueue();
        expect(storage.containsKey(keyA), isTrue);
        auth.emit(sessionOf('a', community: community));
        await pumpEventQueue();
        expect(storage.containsKey(keyA), isFalse);
      });
    }

    test('app start of a user without a community deletes the copy '
        '(PR256-F2)', () async {
      auth.saved = sessionOf('a', community: null);
      await session.restore();
      await cleaner.onSessionRestored();
      expect(storage.containsKey(keyA), isFalse);
    });

    for (final status in MembershipStatus.values.where(
      (s) => s != MembershipStatus.approved,
    )) {
      test(
        'a resident who becomes ${status.name} and keeps the community id '
        'loses the copy, while the app runs and at app start (PR273-S1)',
        () async {
          final ended = AuthSession(
            user: user('a', status: status),
            lastAuthenticatedAt: clock.now(),
          );
          auth.emit(sessionOf('a'));
          await pumpEventQueue();
          expect(storage.containsKey(keyA), isTrue);
          auth.emit(ended);
          await pumpEventQueue();
          expect(storage.containsKey(keyA), isFalse);

          await save('a', [event(1)]);
          auth.saved = ended;
          await session.restore();
          await cleaner.onSessionRestored();
          expect(storage.containsKey(keyA), isFalse);
        },
      );
    }

    test('app start deletes the own copy once it is older than 30 days, also '
        'when Activity is never opened (PR273-S2)', () async {
      auth.saved = sessionOf('a');
      await session.restore();
      clock.advance(ActivityCache.maxAge);
      await cleaner.onSessionRestored();
      expect(storage.containsKey(keyA), isTrue);
      clock.advance(const Duration(seconds: 1));
      await cleaner.onSessionRestored();
      expect(storage.containsKey(keyA), isFalse);
    });

    test('the sign-out hook deletes the copy of the client user, also when '
        'the session is already empty (AC-06.32)', () async {
      clientUser = 'a';
      await hooks.runAll(timeout: const Duration(seconds: 1));
      expect(storage.containsKey(keyA), isFalse);
    });
  });
}
