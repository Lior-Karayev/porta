import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/local_seed/local_seed.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/community/domain/gate.dart';

void main() {
  test('lists the active gates of the demo community', () async {
    const repo = LocalGateRepository(seed: LocalSeed.demo);
    final gates = await repo.listActiveGates(communityId: 'community-demo');
    expect(gates.map((g) => g.id), ['gate-main']);
    expect(gates.single.name, 'Main gate');
  });

  test('an unknown community has no gates', () async {
    const repo = LocalGateRepository(seed: LocalSeed.demo);
    expect(await repo.listActiveGates(communityId: 'other'), isEmpty);
  });

  test(
    'inactive gates are left out and the result is sorted by name',
    () async {
      const seed = LocalSeed(
        community: SeedCommunity(id: 'c', name: 'C', timeZone: 'UTC'),
        gates: [
          Gate(id: 'g2', communityId: 'c', name: 'West gate', isActive: true),
          Gate(id: 'g1', communityId: 'c', name: 'East gate', isActive: true),
          Gate(id: 'g3', communityId: 'c', name: 'Old gate', isActive: false),
          Gate(id: 'g4', communityId: 'd', name: 'Other', isActive: true),
        ],
        users: [],
      );
      final gates = await const LocalGateRepository(seed: seed)
          .listActiveGates(communityId: 'c');
      expect(gates.map((g) => g.id), ['g1', 'g2']);
    },
  );
}
