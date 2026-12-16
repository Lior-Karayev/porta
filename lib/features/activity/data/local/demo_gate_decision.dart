import '../../../permissions/domain/permission.dart';
import '../../../permissions/domain/permission_status.dart';
import '../../../permissions/domain/permission_view.dart';
import '../../domain/access_event.dart';

/// **Demo-only** stand-in for P-F04's gate-open decision (D-53).
///
/// The real decision runs on the server, in one transaction, and also
/// counts openings and rate limits (P-F04 §8). This simplified version only
/// maps the permission's derived status to the answer the server would give,
/// so the local activity history shows realistic rows:
///
/// | Status | Result |
/// |---|---|
/// | active, inside a window | granted |
/// | active recurring, between windows | denied, `OUTSIDE_HOURS` |
/// | scheduled | denied, `NOT_STARTED` |
/// | suspended | denied, `SUSPENDED` |
/// | expired | denied, `EXPIRED` |
/// | exhausted | denied, `EXHAUSTED` |
/// | cancelled | denied, `CANCELLED` (AC-06.5) |
({AccessResult result, AccessReason? reason}) demoGateDecision(
  PermissionView view,
) => switch (view.status) {
  PermissionStatus.active when _betweenWindows(view) => (
    result: AccessResult.denied,
    reason: AccessReason.outsideHours,
  ),
  PermissionStatus.active => (result: AccessResult.granted, reason: null),
  PermissionStatus.scheduled => (
    result: AccessResult.denied,
    reason: AccessReason.notStarted,
  ),
  PermissionStatus.suspended => (
    result: AccessResult.denied,
    reason: AccessReason.suspended,
  ),
  PermissionStatus.expired => (
    result: AccessResult.denied,
    reason: AccessReason.expired,
  ),
  PermissionStatus.exhausted => (
    result: AccessResult.denied,
    reason: AccessReason.exhausted,
  ),
  PermissionStatus.cancelled => (
    result: AccessResult.denied,
    reason: AccessReason.cancelled,
  ),
};

/// A recurring permission is "active" for its whole date range, but the gate
/// opens only inside a window: when the current (or next) window starts
/// after the moment the status was computed, the guest is between windows.
bool _betweenWindows(PermissionView view) {
  if (view.permission.type != PermissionType.recurring) return false;
  final start = view.nextWindowStart;
  return start == null || start.isAfter(view.serverTime);
}
