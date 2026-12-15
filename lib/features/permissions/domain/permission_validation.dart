import '../../../core/rules/permission_limits.dart';
import '../../community/domain/gate.dart';
import 'permission.dart';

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
  final errors = <PermissionFieldError>[];

  final nameLength = guestNameLength(input.guestName);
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

  if (input.gateId.isEmpty) {
    errors.add(
      const PermissionFieldError(
        PermissionField.gate,
        PermissionFieldErrorCode.required,
      ),
    );
  } else if (!activeGates.any(
    (gate) => gate.id == input.gateId && gate.isActive,
  )) {
    errors.add(
      const PermissionFieldError(
        PermissionField.gate,
        PermissionFieldErrorCode.gateInactive,
      ),
    );
  }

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
