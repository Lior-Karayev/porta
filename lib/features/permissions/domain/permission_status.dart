import 'permission.dart';

/// The status a resident sees (FR-13).
///
/// Three values are stored ([PermissionStoredStatus]); the other three are
/// derived from the time and the counter.
enum PermissionStatus {
  /// Valid now.
  active,

  /// Not started yet.
  scheduled,

  /// Blocked by the resident; can be resumed.
  suspended,

  /// The end has passed.
  expired,

  /// Every opening has been used.
  exhausted,

  /// Cancelled for good.
  cancelled,
}

/// The three filters of the list on S-02 (FR-14, FD-02.12).
enum PermissionFilter {
  /// Active and scheduled permissions. The list opens on this filter.
  active,

  /// Suspended permissions.
  suspended,

  /// Expired, exhausted and cancelled permissions.
  ended;

  /// Whether a permission with [status] is shown under this filter.
  bool includes(PermissionStatus status) => switch (this) {
    PermissionFilter.active =>
      status == PermissionStatus.active || status == PermissionStatus.scheduled,
    PermissionFilter.suspended => status == PermissionStatus.suspended,
    PermissionFilter.ended =>
      status == PermissionStatus.expired ||
          status == PermissionStatus.exhausted ||
          status == PermissionStatus.cancelled,
  };
}

/// Derives the status of a one-time [permission] at the instant [now]
/// (FR-13, FD-02.08).
///
/// The checks run in the precedence order of Master Diagram 2, so the first
/// one that matches wins:
///
/// 1. cancelled → [PermissionStatus.cancelled]
/// 2. suspended → [PermissionStatus.suspended]
/// 3. now **after** `validUntil` → [PermissionStatus.expired]. The end is
///    inclusive (PD-F02-6): at exactly `validUntil` the permission is still
///    valid.
/// 4. used = limit → [PermissionStatus.exhausted]
/// 5. now before `validFrom` → [PermissionStatus.scheduled]
/// 6. otherwise → [PermissionStatus.active]
///
/// In the local slice the app computes this with the injected clock. With a
/// backend, the server computes it with its own clock (FD-02.17).
PermissionStatus derivePermissionStatus(Permission permission, DateTime now) {
  if (permission.storedStatus == PermissionStoredStatus.cancelled) {
    return PermissionStatus.cancelled;
  }
  if (permission.storedStatus == PermissionStoredStatus.suspended) {
    return PermissionStatus.suspended;
  }
  final validFrom = permission.validFrom;
  final validUntil = permission.validUntil;
  if (validUntil != null && now.isAfter(validUntil)) {
    return PermissionStatus.expired;
  }
  if (permission.usedOpenings >= permission.maxOpenings) {
    return PermissionStatus.exhausted;
  }
  if (validFrom != null && now.isBefore(validFrom)) {
    return PermissionStatus.scheduled;
  }
  return PermissionStatus.active;
}

/// The next window in which a one-time permission can be used
/// (FD-02.09, FR-14).
///
/// A one-time permission has a single window, `validFrom`–`validUntil`. It is
/// returned while the permission is [PermissionStatus.scheduled] or
/// [PermissionStatus.active]. Every other status has no next window.
({DateTime start, DateTime end})? nextWindow(
  Permission permission,
  PermissionStatus status,
) {
  final validFrom = permission.validFrom;
  final validUntil = permission.validUntil;
  if (validFrom == null || validUntil == null) return null;
  if (status != PermissionStatus.scheduled &&
      status != PermissionStatus.active) {
    return null;
  }
  return (start: validFrom, end: validUntil);
}
