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
    this._onRefused,
    void Function(String message)? log,
  }) : _log = log ?? _defaultLog;

  final GateListPort _port;
  final String? Function() _currentCommunityId;
  final void Function(String message) _log;

  /// Told that the server refused the list, so the membership the app holds
  /// may be out of date (AC-10.34). Called once until a read succeeds again:
  /// reading the session may itself lead to another gate read, and that must
  /// not loop.
  final void Function()? _onRefused;
  bool _refusalReported = false;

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
      if (!_refusalReported) {
        _refusalReported = true;
        _onRefused?.call();
      }
      return const [];
    } on Object catch (error) {
      throw AppFailure(
        'gates-unavailable',
        detail: error.runtimeType.toString(),
      );
    }
    _refusalReported = false;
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
