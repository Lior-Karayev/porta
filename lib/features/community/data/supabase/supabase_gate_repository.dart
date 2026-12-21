import 'dart:developer' as developer;

import '../../../../core/errors/app_failure.dart';
import '../../domain/gate.dart';
import '../../domain/gate_repository.dart';
import 'gate_list_port.dart';

/// Reads the active gates of the signed-in user's community from the server
/// (`list_active_gates()`, CONTRACTS.md §5.5; P-F01.4 FR-04).
///
/// **The server decides the community (C5, D-67).** No community id is ever
/// sent. The `communityId` argument of [listActiveGates] is only compared with
/// the community of the session: a different one is logged and answered with
/// an empty list, with no request, never with another community's gates.
class SupabaseGateRepository implements GateRepository {
  /// Creates the repository.
  ///
  /// [currentCommunityId] returns the community of the signed-in user, or null
  /// when nobody is signed in or the user has no community. [log] receives the
  /// message of a mismatch; it never contains an id.
  SupabaseGateRepository({
    required this._port,
    required this._currentCommunityId,
    void Function(String message)? log,
  }) : _log = log ?? _defaultLog;

  final GateListPort _port;
  final String? Function() _currentCommunityId;
  final void Function(String message) _log;

  static void _defaultLog(String message) =>
      developer.log(message, name: 'porta.gates');

  @override
  Future<List<Gate>> listActiveGates({required String communityId}) async {
    final own = _currentCommunityId();
    if (own == null || own != communityId) {
      _log('gate list: the requested community is not the session community');
      return const [];
    }
    final List<GateRow> rows;
    try {
      rows = await _port.listActiveGates();
    } on GateListRefused {
      // Removed, no longer approved or not a member: nothing to choose from,
      // and nothing is kept as authority (AC-10.34).
      return const [];
    } on Object catch (error) {
      throw AppFailure(
        'gates-unavailable',
        detail: error.runtimeType.toString(),
      );
    }
    return [
      for (final row in rows)
        // Defence in depth: a row of another community is never returned.
        if (row.communityId == own)
          Gate(
            id: row.id,
            communityId: row.communityId,
            name: row.name,
            isActive: true,
          ),
    ];
  }
}
