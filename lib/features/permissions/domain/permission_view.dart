import 'package:timezone/timezone.dart' as tz;

import 'permission.dart';
import 'permission_status.dart';

/// A permission together with the values a screen shows about it
/// (FD-02.17, PD-F02-19).
///
/// Every read and write of `PermissionRepository` returns this type. The
/// derived values are computed by whoever owns the clock: the local
/// repository now, the server later. Screens never compute a status
/// themselves, so the device clock cannot change what they show (NFR-12).
class PermissionView {
  /// Creates a view.
  const PermissionView({
    required this.permission,
    required this.status,
    required this.remainingOpenings,
    required this.serverTime,
    this.nextWindowStart,
    this.nextWindowEnd,
  });

  /// Builds the view of [permission] at the instant [now]. [location] is
  /// the community time zone; it is required for recurring permissions,
  /// which are evaluated on the community's wall clock (FD-02.07).
  factory PermissionView.at(
    Permission permission,
    DateTime now, {
    tz.Location? location,
  }) {
    final status = derivePermissionStatus(permission, now, location: location);
    final window = nextWindow(permission, status, now: now, location: location);
    return PermissionView(
      permission: permission,
      status: status,
      remainingOpenings: permission.remainingOpenings,
      serverTime: now,
      nextWindowStart: window?.start,
      nextWindowEnd: window?.end,
    );
  }

  /// The stored permission.
  final Permission permission;

  /// The derived status (FR-13).
  final PermissionStatus status;

  /// Openings still available (FR-08).
  final int remainingOpenings;

  /// Start of the next (or current) window, or null if there is none.
  final DateTime? nextWindowStart;

  /// End of the next (or current) window, or null if there is none.
  final DateTime? nextWindowEnd;

  /// The instant at which [status] was computed.
  final DateTime serverTime;

  /// Shortcut for `permission.id`.
  String get id => permission.id;
}
