import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/community/domain/active_gate_names.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:porta/features/community/domain/gate_repository.dart';

class _Gates implements GateRepository {
  List<String> names = ['Main gate', 'Parking gate'];
  Object? failure;
  final List<String> asked = [];

  @override
  Future<List<Gate>> listActiveGates({required String communityId}) async {
    asked.add(communityId);
    final error = failure;
    if (error != null) throw error;
    return [
      for (final name in names)
        Gate(id: name, communityId: communityId, name: name, isActive: true),
    ];
  }
}

void main() {
  late _Gates gates;
  late String? user;
  late String? community;
  late DateTime now;
  late ActiveGateNames cache;

  setUp(() {
    gates = _Gates();
    user = 'u1';
    community = 'c1';
    now = DateTime(2026, 12, 21, 9);
    cache = ActiveGateNames(
      gates: gates,
      userId: () => user,
      communityId: () => community,
      now: () => now,
    );
  });

  test('nobody signed in, or no community: empty and nothing is read', () {
    user = null;
    expect(cache.names, isEmpty);
    user = 'u1';
    community = null;
    expect(cache.names, isEmpty);
    expect(gates.asked, isEmpty);
  });

  test('the first answer is empty and starts a read; then the names are '
      'there', () async {
    expect(cache.names, isEmpty);
    await Future<void>.delayed(Duration.zero);
    expect(gates.asked, ['c1']);
    expect(cache.names, ['Main gate', 'Parking gate']);
    expect(gates.asked, hasLength(1), reason: 'fresh: no second read');
  });

  test('an old answer is used and read again in the background', () async {
    await cache.refresh();
    now = now.add(const Duration(minutes: 3));
    gates.names = ['Main gate'];
    expect(cache.names, ['Main gate', 'Parking gate']);
    await Future<void>.delayed(Duration.zero);
    expect(cache.names, ['Main gate']);
  });

  test('another user or community starts from nothing', () async {
    await cache.refresh();
    user = 'u2';
    expect(cache.names, isEmpty);
    await Future<void>.delayed(Duration.zero);
    expect(cache.names, ['Main gate', 'Parking gate']);
    expect(gates.asked, hasLength(2));
  });

  test('after sign-out the names are forgotten', () async {
    await cache.refresh();
    user = null;
    expect(cache.names, isEmpty);
    user = 'u1';
    expect(cache.names, isEmpty, reason: 'read again, not kept');
  });

  test('a failed read never throws and is tried again', () async {
    gates.failure = StateError('network down');
    await cache.refresh();
    expect(cache.names, isEmpty, reason: 'and this call asks again');
    await Future<void>.delayed(Duration.zero);
    gates.failure = null;
    expect(cache.names, isEmpty, reason: 'this call asks a third time');
    await Future<void>.delayed(Duration.zero);
    expect(cache.names, ['Main gate', 'Parking gate']);
  });

  test('a read that ends after the user changed is thrown away', () async {
    final slow = _SlowGates();
    final cacheOfSlow = ActiveGateNames(
      gates: slow,
      userId: () => user,
      communityId: () => community,
      now: () => now,
    );
    final reading = cacheOfSlow.refresh();
    user = 'u2';
    await reading;
    expect(cacheOfSlow.names, isEmpty, reason: 'u1 names are not u2 names');
  });
}

class _SlowGates implements GateRepository {
  @override
  Future<List<Gate>> listActiveGates({required String communityId}) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return [
      Gate(
        id: 'g',
        communityId: communityId,
        name: 'Main gate',
        isActive: true,
      ),
    ];
  }
}
