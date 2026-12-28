/// The FR-06 and FR-07 limits, in one place.
///
/// The P-F06 draft sanitiser and P-F02 validation both read these, so
/// neither depends on the other. The backend enforces them independently.
abstract final class PermissionLimits {
  /// Longest allowed guest name, in characters, after trimming.
  static const int guestNameMaxLength = 60;

  /// Smallest opening limit (one-time and recurring).
  static const int minOpenings = 1;

  /// Largest opening limit of a one-time permission (FR-06).
  static const int oneTimeMaxOpenings = 20;

  /// Default opening limit of a one-time permission (entry and exit).
  static const int oneTimeDefaultOpenings = 2;

  /// Longest one-time validity window (FR-06).
  static const Duration oneTimeMaxWindow = Duration(days: 7);

  /// How far ahead a one-time permission may end, in days. It catches a
  /// mistyped year; the calendar of S-03 ends earlier.
  static const int oneTimeMaxDaysAhead = 1096;

  /// Largest opening limit of a recurring permission (FR-07).
  static const int recurringMaxOpenings = 500;

  /// Default opening limit of a recurring permission (FR-07).
  static const int recurringDefaultOpenings = 20;

  /// Longest recurring date range, in days, both ends inclusive (FR-07).
  static const int recurringMaxDays = 365;
}
