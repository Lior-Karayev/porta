import '../../domain/gate.dart';
import '../../domain/gate_repository.dart';

/// Stands in for the server gate list until a server feature reads
/// `list_active_gates()` (CONTRACTS.md §5.5).
///
/// INF.1 (#107) wires no gate behaviour. Returning no gates (never the demo
/// gates) means nothing shows demo data while the Supabase backend is used.
class UnavailableGateRepository implements GateRepository {
  /// Creates the repository.
  const UnavailableGateRepository();

  @override
  Future<List<Gate>> listActiveGates({required String communityId}) async =>
      const [];
}
