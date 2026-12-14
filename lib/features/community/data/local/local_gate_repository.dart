import '../../../../core/local_seed/local_seed.dart';
import '../../domain/gate.dart';
import '../../domain/gate_repository.dart';

/// **Demo-only** [GateRepository] that reads the gates of a [LocalSeed].
class LocalGateRepository implements GateRepository {
  /// Creates the repository over [seed].
  const LocalGateRepository({required this.seed});

  /// The demo data to read.
  final LocalSeed seed;

  @override
  Future<List<Gate>> listActiveGates({required String communityId}) async {
    final gates =
        seed.gates
            .where((gate) => gate.communityId == communityId && gate.isActive)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    return gates;
  }
}
