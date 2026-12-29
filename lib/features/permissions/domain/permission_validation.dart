import '../../../core/rules/permission_limits.dart';

import 'package:timezone/timezone.dart' as tz;

import '../../community/domain/gate.dart';
import 'local_time.dart';
import 'permission.dart';
import 'recurring_schedule.dart';

/// A field of the permission form that can be invalid.
///
/// The recurring fields exist already so the contract does not have to
/// change when recurring permissions are added (S3, additive).
enum PermissionField {
  /// The guest's name.
  guestName,

  /// The gate.
  gate,

  /// One-time start.
  validFrom,

  /// One-time end.
  validUntil,

  /// The opening limit.
  maxOpenings,

  /// Recurring: first date.
  startDate,

  /// Recurring: last date.
  endDate,

  /// Recurring: weekdays.
  daysOfWeek,

  /// Recurring: daily start time.
  startTime,

  /// Recurring: daily end time.
  endTime,
}

/// Why a field is invalid. Screens turn each value into a localised message.
enum PermissionFieldErrorCode {
  /// The field is empty.
  required,

  /// The text is longer than allowed.
  tooLong,

  /// The gate does not exist in the community or is not active.
  gateInactive,

  /// The end is not after the start.
  endNotAfterStart,

  /// The window is longer than [PermissionLimits.oneTimeMaxWindow].
  windowTooLong,

  /// The end is not in the future.
  endInPast,

  /// The end is more than [PermissionLimits.oneTimeMaxDaysAhead] days away.
  tooFarAhead,

  /// The number is outside the allowed range.
  outOfRange,

  /// The local time does not exist on that day, because the clocks jump
  /// forward (FD-02.06).
  timeDoesNotExist,

  /// Recurring: the daily window crosses midnight (Q-08).
  windowCrossesMidnight,

  /// Recurring: the last window has already ended.
  rangeEnded,

  /// Recurring: the date range is longer than 365 days.
  rangeTooLong,

  /// Recurring: no selected weekday falls inside the range.
  noWindowInRange,

  /// The community time zone is not available, so times cannot be
  /// converted (FD-02.06).
  timeZoneUnavailable,
}

/// One validation problem: which field, and why.
class PermissionFieldError {
  /// Creates an error for [field] with [code].
  const PermissionFieldError(this.field, this.code);

  /// The invalid field.
  final PermissionField field;

  /// The reason.
  final PermissionFieldErrorCode code;

  @override
  bool operator ==(Object other) =>
      other is PermissionFieldError &&
      other.field == field &&
      other.code == code;

  @override
  int get hashCode => Object.hash(field, code);

  @override
  String toString() => 'PermissionFieldError(${field.name}, ${code.name})';
}

/// The length of a guest name as the rules count it: Unicode code points
/// after trimming (PD-F02-22). Dart `runes.length` and Postgres
/// `char_length` agree on this count, so the app and a future server give
/// the same answer. Kept in one function so the rule can change in one
/// place.
int guestNameLength(String name) => name.trim().runes.length;

/// Checks [input] against the FR-06 rules (FD-02.04) and returns every
/// problem found. An empty list means it is valid.
///
/// [now] is passed in so tests are deterministic. [activeGates] are the
/// active gates of the caller's community.
///
/// The app's checks are fast feedback only; a backend runs the same rules
/// again (NFR-04, AGENTS.md §7).
List<PermissionFieldError> validateNewOneTimePermission(
  NewOneTimePermission input, {
  required DateTime now,
  required List<Gate> activeGates,
}) {
  final errors = <PermissionFieldError>[
    ..._guestAndGateErrors(input.guestName, input.gateId, activeGates),
  ];

  // Elapsed time between two instants, so a clock change counts as the
  // real hour it is (PD-F02-4: 7 days = 168 hours).
  if (!input.validUntil.isAfter(input.validFrom)) {
    errors.add(
      const PermissionFieldError(
        PermissionField.validUntil,
        PermissionFieldErrorCode.endNotAfterStart,
      ),
    );
  } else if (input.validUntil.difference(input.validFrom) >
      PermissionLimits.oneTimeMaxWindow) {
    errors.add(
      const PermissionFieldError(
        PermissionField.validUntil,
        PermissionFieldErrorCode.windowTooLong,
      ),
    );
  }
  // An end equal to now is already in the past (AC-01.21).
  if (!input.validUntil.isAfter(now)) {
    errors.add(
      const PermissionFieldError(
        PermissionField.validUntil,
        PermissionFieldErrorCode.endInPast,
      ),
    );
  } else if (input.validUntil.difference(now) >
      const Duration(days: PermissionLimits.oneTimeMaxDaysAhead)) {
    errors.add(
      const PermissionFieldError(
        PermissionField.validUntil,
        PermissionFieldErrorCode.tooFarAhead,
      ),
    );
  }

  if (input.maxOpenings < PermissionLimits.minOpenings ||
      input.maxOpenings > PermissionLimits.oneTimeMaxOpenings) {
    errors.add(
      const PermissionFieldError(
        PermissionField.maxOpenings,
        PermissionFieldErrorCode.outOfRange,
      ),
    );
  }

  return errors;
}

/// Checks [input] against the FR-07 rules (FD-02.05) and returns every
/// problem found. An empty list means it is valid.
///
/// - Guest name and gate: as for one-time permissions.
/// - First date ≤ last date, at most 365 dates (both ends included). The
///   first date may be in the past (PD-F02-24).
/// - At least one weekday, each 1–7 (ISO).
/// - Start before end on the same day; the end may be 24:00, the start may
///   not (PD-F02-14). Overnight windows are not supported (Q-08).
/// - Limit 1–500.
/// - At least one window falls in the range, and the last window ends after
///   now on the community's wall clock in [location] (PD-F02-5).
///
/// Without a [location] the last rule cannot be checked, so the input is
/// refused with `timeZoneUnavailable` (FD-02.06).
List<PermissionFieldError> validateNewRecurringPermission(
  NewRecurringPermission input, {
  required DateTime now,
  required List<Gate> activeGates,
  required tz.Location? location,
}) {
  final errors = <PermissionFieldError>[
    ..._guestAndGateErrors(input.guestName, input.gateId, activeGates),
  ];
  final schedule = input.schedule;
  void add(PermissionField field, PermissionFieldErrorCode code) =>
      errors.add(PermissionFieldError(field, code));

  final rangeOk = schedule.dayCount > 0;
  if (!rangeOk) {
    add(PermissionField.endDate, PermissionFieldErrorCode.endNotAfterStart);
  } else if (schedule.dayCount > PermissionLimits.recurringMaxDays) {
    add(PermissionField.endDate, PermissionFieldErrorCode.rangeTooLong);
  }

  final daysOk =
      schedule.daysOfWeek.isNotEmpty &&
      schedule.daysOfWeek.every(
        (day) => day >= DateTime.monday && day <= DateTime.sunday,
      );
  if (schedule.daysOfWeek.isEmpty) {
    add(PermissionField.daysOfWeek, PermissionFieldErrorCode.required);
  } else if (!daysOk) {
    add(PermissionField.daysOfWeek, PermissionFieldErrorCode.outOfRange);
  }

  if (schedule.startMinute < 0 ||
      schedule.startMinute >= RecurringSchedule.minutesPerDay) {
    // 24:00 is an end, never a start (AC-02.12).
    add(PermissionField.startTime, PermissionFieldErrorCode.outOfRange);
  } else if (schedule.endMinute > RecurringSchedule.minutesPerDay) {
    add(PermissionField.endTime, PermissionFieldErrorCode.outOfRange);
  } else if (schedule.endMinute <= schedule.startMinute) {
    add(
      PermissionField.endTime,
      PermissionFieldErrorCode.windowCrossesMidnight,
    );
  }

  if (input.maxOpenings < PermissionLimits.minOpenings ||
      input.maxOpenings > PermissionLimits.recurringMaxOpenings) {
    add(PermissionField.maxOpenings, PermissionFieldErrorCode.outOfRange);
  }

  // The window rules need a well-formed range, days and times.
  if (rangeOk &&
      schedule.dayCount <= PermissionLimits.recurringMaxDays &&
      daysOk &&
      schedule.hasValidTimes) {
    final last = schedule.lastWindow;
    if (last == null) {
      add(PermissionField.daysOfWeek, PermissionFieldErrorCode.noWindowInRange);
    } else if (location == null) {
      add(
        PermissionField.startDate,
        PermissionFieldErrorCode.timeZoneUnavailable,
      );
    } else if (!last.end.isAfter(wallClockAt(now, location))) {
      add(PermissionField.endDate, PermissionFieldErrorCode.rangeEnded);
    }
  }

  return errors;
}

/// The guest-name and gate rules shared by both types (FD-02.04): a name of
/// 1–60 code points, and an active gate of the caller's community.
List<PermissionFieldError> _guestAndGateErrors(
  String guestName,
  String gateId,
  List<Gate> activeGates,
) {
  final errors = <PermissionFieldError>[];
  final nameLength = guestNameLength(guestName);
  if (nameLength == 0) {
    errors.add(
      const PermissionFieldError(
        PermissionField.guestName,
        PermissionFieldErrorCode.required,
      ),
    );
  } else if (nameLength > PermissionLimits.guestNameMaxLength) {
    errors.add(
      const PermissionFieldError(
        PermissionField.guestName,
        PermissionFieldErrorCode.tooLong,
      ),
    );
  }
  if (gateId.isEmpty) {
    errors.add(
      const PermissionFieldError(
        PermissionField.gate,
        PermissionFieldErrorCode.required,
      ),
    );
  } else if (!activeGates.any((gate) => gate.id == gateId && gate.isActive)) {
    errors.add(
      const PermissionFieldError(
        PermissionField.gate,
        PermissionFieldErrorCode.gateInactive,
      ),
    );
  }
  return errors;
}
