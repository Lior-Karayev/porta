import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n/l10n.dart';
import '../domain/local_time.dart';
import '../domain/permission_status.dart';
import '../domain/permission_validation.dart';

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

  /// The inline message for a field error [code] on S-03.
  String permissionFieldError(PermissionFieldErrorCode code) => switch (code) {
    PermissionFieldErrorCode.required => errorFieldRequired,
    PermissionFieldErrorCode.tooLong => errGuestTooLong,
    PermissionFieldErrorCode.gateInactive => errGateInactive,
    PermissionFieldErrorCode.endNotAfterStart => errEndAfterStart,
    PermissionFieldErrorCode.windowTooLong => errWindowTooLong168,
    PermissionFieldErrorCode.endInPast => errEndNotFuture,
    PermissionFieldErrorCode.outOfRange => errOpeningsOneTime,
    PermissionFieldErrorCode.timeDoesNotExist => errTimeDoesNotExist,
    PermissionFieldErrorCode.timeZoneUnavailable => errTimeZoneUnavailable,
    // Recurring codes (S3). Until recurring permissions exist they can only
    // come from a backend, so a generic message is enough here.
    PermissionFieldErrorCode.windowCrossesMidnight ||
    PermissionFieldErrorCode.rangeEnded ||
    PermissionFieldErrorCode.rangeTooLong ||
    PermissionFieldErrorCode.noWindowInRange => errorUnexpected,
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
