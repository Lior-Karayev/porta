import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n/l10n.dart';
import '../domain/local_time.dart';
import '../domain/permission_status.dart';
import '../domain/permission_validation.dart';
import '../domain/recurring_schedule.dart';

/// Turns P-F02 codes into localised text. Screens never show a code or a
/// failure's `detail` (architecture §4).
extension PermissionLabels on AppLocalizations {
  /// The text label of a [status]. Status is never shown by colour alone
  /// (NFR-15).
  String permissionStatus(PermissionStatus status) => switch (status) {
    PermissionStatus.active => permissionStatusActive,
    PermissionStatus.scheduled => permissionStatusScheduled,
    PermissionStatus.suspended => permissionStatusSuspended,
    PermissionStatus.expired => permissionStatusExpired,
    PermissionStatus.exhausted => permissionStatusExhausted,
    PermissionStatus.cancelled => permissionStatusCancelled,
  };

  /// The label of a list [filter].
  String permissionFilter(PermissionFilter filter) => switch (filter) {
    PermissionFilter.active => permissionsFilterActive,
    PermissionFilter.suspended => permissionsFilterSuspended,
    PermissionFilter.ended => permissionsFilterEnded,
  };

  /// The inline message for a field error [code] on S-03. The same code
  /// can mean different things on different fields, so the [field] and the
  /// permission type ([recurring]) choose the wording.
  String permissionFieldError(
    PermissionFieldErrorCode code, {
    PermissionField? field,
    bool recurring = false,
  }) => switch (code) {
    PermissionFieldErrorCode.required =>
      field == PermissionField.daysOfWeek
          ? errDaysRequired
          : errorFieldRequired,
    PermissionFieldErrorCode.tooLong => errGuestTooLong,
    PermissionFieldErrorCode.gateInactive => errGateInactive,
    PermissionFieldErrorCode.endNotAfterStart =>
      field == PermissionField.endDate
          ? errRangeEndBeforeStart
          : errEndAfterStart,
    PermissionFieldErrorCode.windowTooLong => errWindowTooLong168,
    PermissionFieldErrorCode.endInPast => errEndNotFuture,
    PermissionFieldErrorCode.tooFarAhead => errEndTooFar,
    PermissionFieldErrorCode.outOfRange => switch (field) {
      PermissionField.startTime => errStartTimeInvalid,
      PermissionField.endTime => errDailyEndAfterStart,
      PermissionField.maxOpenings when recurring => errOpeningsRecurring,
      PermissionField.maxOpenings => errOpeningsOneTime,
      _ => errorUnexpected,
    },
    PermissionFieldErrorCode.timeDoesNotExist => errTimeDoesNotExist,
    PermissionFieldErrorCode.timeZoneUnavailable => errTimeZoneUnavailable,
    PermissionFieldErrorCode.windowCrossesMidnight => errWindowCrossesMidnight,
    PermissionFieldErrorCode.rangeEnded => errRangeEnded,
    PermissionFieldErrorCode.rangeTooLong => errRangeTooLong,
    PermissionFieldErrorCode.noWindowInRange => errNoWindowInRange,
  };
}

/// Formats [instant] as a wall-clock time in [location], in the form
/// `ddd dd/MM HH:mm`, 24-hour (NFR-17). [localeName] is the app language.
String formatPermissionTime(
  DateTime instant,
  tz.Location location,
  String localeName,
) {
  final local = instantToLocal(instant, location);
  // DateFormat formats the fields of the DateTime it gets, so the
  // wall-clock reading in the community zone is passed as a plain value. It
  // is built as UTC only so the device's own zone can never shift it.
  final wallClock = DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  );
  return DateFormat('EEE dd/MM HH:mm', localeName).format(wallClock);
}

/// The short weekday name of the ISO weekday [isoDay] (Monday = 1) in the
/// app language, for example "Tue" or "יום ג׳".
String weekdayName(int isoDay, String localeName) =>
    // 1 Jan 2024 was a Monday, so day N of that week has weekday N.
    DateFormat.E(localeName).format(DateTime.utc(2024, 1, isoDay));

/// The ISO weekdays in display order: the week starts on the locale's first
/// day (Sunday in Hebrew, `firstDayOfWeekIndex` 0 = Sunday).
List<int> weekdayOrder(int firstDayOfWeekIndex) {
  final first = firstDayOfWeekIndex == 0
      ? DateTime.sunday
      : firstDayOfWeekIndex;
  return [for (var i = 0; i < 7; i++) (first - 1 + i) % 7 + 1];
}

/// Minutes from midnight as `HH:mm`, 24-hour; 1440 is shown as `24:00`.
String formatMinutes(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// A recurring schedule as one line, for example `Tue, Thu · 08:00–12:00`.
String formatSchedule(
  AppLocalizations l10n,
  RecurringSchedule schedule,
  String localeName,
  int firstDayOfWeekIndex,
) {
  final days = [
    for (final day in weekdayOrder(firstDayOfWeekIndex))
      if (schedule.daysOfWeek.contains(day)) weekdayName(day, localeName),
  ].join(', ');
  return l10n.permissionSchedule(
    days,
    formatMinutes(schedule.startMinute),
    formatMinutes(schedule.endMinute),
  );
}

/// A recurring date range, for example `01/12/2026 – 31/03/2027`.
String formatDateRange(
  AppLocalizations l10n,
  RecurringSchedule schedule,
  String localeName,
) {
  final format = DateFormat('dd/MM/yyyy', localeName);
  return l10n.permissionDateRange(
    format.format(schedule.firstDate),
    format.format(schedule.lastDate),
  );
}
