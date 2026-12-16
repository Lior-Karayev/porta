import 'access_event.dart';

/// Reads the signed-in resident's activity history (FR-27, P-F05 §11).
///
/// **Read-only by design (AC-06.9).** Events are written only by the server,
/// inside P-F04's gate-open transaction (PD-F04-9), so this contract has no
/// method that creates, changes or deletes an event. There is no `record`
/// here; the local demo recorder is a separate, demo-only class.
abstract interface class AccessEventRepository {
  /// The caller's own events, **newest first** (FR-27).
  ///
  /// [permissionId] keeps only the events of that permission, and [result]
  /// only granted or only denied events; null means "any". Throws
  /// `AccessEventsNotAllowedFailure` when nobody is signed in as a resident
  /// and `AccessEventsUnavailableFailure` when the history cannot be read.
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  });
}
