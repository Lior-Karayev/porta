import 'package:timezone/timezone.dart' as tz;

import 'local_time.dart';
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

/// Derives the status of [permission] at the instant [now] (FR-13,
/// FD-02.08).
///
/// The checks run in the precedence order of Master Diagram 2, so the first
/// one that matches wins:
///
/// 1. cancelled → [PermissionStatus.cancelled]
/// 2. suspended → [PermissionStatus.suspended]
/// 3. the end has passed → [PermissionStatus.expired]
/// 4. used = limit → [PermissionStatus.exhausted]
/// 5. the start has not come yet → [PermissionStatus.scheduled]
/// 6. otherwise → [PermissionStatus.active]
///
/// "Start" and "end" depend on the type:
///
/// - **One-time:** `validFrom` and `validUntil`, compared as instants. The
///   end is **inclusive** (PD-F02-6): at exactly `validUntil` it is still
///   valid.
/// - **Recurring:** the start of the first window and the end of the last
///   window, compared on the community's wall clock in [location]
///   (FD-02.07). The end is **exclusive**, like every window: at 12:00:00 on
///   the last day of a 08:00–12:00 schedule it is expired (AC-02.6).
///
/// [location] is required for recurring permissions; without it an
/// [ArgumentError] is thrown, because guessing a zone would give wrong
/// answers.
///
/// In the local slice the app computes this with the injected clock. With a
/// backend, the server computes it with its own clock (FD-02.17).
PermissionStatus derivePermissionStatus(
  Permission permission,
  DateTime now, {
  tz.Location? location,
}) {
  if (permission.storedStatus == PermissionStoredStatus.cancelled) {
    return PermissionStatus.cancelled;
  }
  if (permission.storedStatus == PermissionStoredStatus.suspended) {
    return PermissionStatus.suspended;
  }
  final (:hasStarted, :hasEnded) = _progress(permission, now, location);
  if (hasEnded) return PermissionStatus.expired;
  if (permission.usedOpenings >= permission.maxOpenings) {
    return PermissionStatus.exhausted;
  }
  if (!hasStarted) return PermissionStatus.scheduled;
  return PermissionStatus.active;
}

/// Whether the validity period has started and whether it has ended at
/// [now], following the per-type rules described on
/// [derivePermissionStatus].
({bool hasStarted, bool hasEnded}) _progress(
  Permission permission,
  DateTime now,
  tz.Location? location,
) {
  final schedule = permission.schedule;
  if (permission.type == PermissionType.recurring && schedule != null) {
    if (location == null) {
      throw ArgumentError.notNull('location');
    }
    final wallNow = wallClockAt(now, location);
    final first = schedule.firstWindow;
    final last = schedule.lastWindow;
    // A schedule with no window at all cannot be saved (noWindowInRange),
    // so treating it as ended only matters for damaged data.
    if (first == null || last == null) {
      return (hasStarted: true, hasEnded: true);
    }
    return (
      hasStarted: !wallNow.isBefore(first.start),
      hasEnded: !wallNow.isBefore(last.end),
    );
  }
  final validFrom = permission.validFrom;
  final validUntil = permission.validUntil;
  return (
    hasStarted: validFrom == null || !now.isBefore(validFrom),
    hasEnded: validUntil != null && now.isAfter(validUntil),
  );
}

/// The window that is open now, or else the next one, as instants
/// (FD-02.09, FR-14). Only [PermissionStatus.scheduled] and
/// [PermissionStatus.active] permissions have one.
///
/// - **One-time:** the single window `validFrom`–`validUntil`.
/// - **Recurring:** the window open at [now] on the community's wall clock,
///   or the next one in the range, or null when none is left. The wall-clock
///   edges are turned into instants only for display ([displayInstantFor]).
///   [location] is required for recurring permissions.
({DateTime start, DateTime end})? nextWindow(
  Permission permission,
  PermissionStatus status, {
  DateTime? now,
  tz.Location? location,
}) {
  if (status != PermissionStatus.scheduled &&
      status != PermissionStatus.active) {
    return null;
  }
  final schedule = permission.schedule;
  if (permission.type == PermissionType.recurring && schedule != null) {
    if (now == null || location == null) {
      throw ArgumentError('now and location are required for recurring');
    }
    final window = schedule.windowAtOrAfter(wallClockAt(now, location));
    if (window == null) return null;
    return (
      start: displayInstantFor(window.start, location),
      end: displayInstantFor(window.end, location),
    );
  }
  final validFrom = permission.validFrom;
  final validUntil = permission.validUntil;
  if (validFrom == null || validUntil == null) return null;
  return (start: validFrom, end: validUntil);
}
