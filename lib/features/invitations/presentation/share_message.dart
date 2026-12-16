import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n/l10n.dart';
import '../../permissions/domain/permission.dart';
import '../../permissions/domain/permission_view.dart';
import '../../permissions/presentation/permission_labels.dart';

/// Builds the guest-facing invitation message (FR-16, P-F03 §11).
///
/// The message holds only what the guest needs: their name, the gate, when
/// the permission is valid, the number of openings and the link. It never
/// contains the resident's name or address, or any community detail other
/// than the gate name (AC-05.8).
///
/// Times are shown on the community's wall clock ([location]) as
/// `dd/MM HH:mm`, 24-hour (NFR-17). While the community time zone is not
/// known yet ([location] is null), the validity line is left out rather
/// than shown in a wrong zone. [localeName] is the app language and
/// [firstDayOfWeekIndex] orders the weekdays of a recurring schedule.
String buildShareMessage({
  required AppLocalizations l10n,
  required PermissionView view,
  required String gateName,
  required String link,
  required tz.Location? location,
  required String localeName,
  required int firstDayOfWeekIndex,
}) {
  final permission = view.permission;
  return [
    l10n.shareMessageGreeting(permission.guestName),
    l10n.shareMessageGate(gateName),
    if (location != null)
      l10n.shareMessageValidity(
        shareValidityText(
          l10n: l10n,
          permission: permission,
          location: location,
          localeName: localeName,
          firstDayOfWeekIndex: firstDayOfWeekIndex,
        ),
      ),
    l10n.shareMessageOpenings(view.remainingOpenings),
    l10n.shareMessageLink(link),
  ].join('\n');
}

/// When [permission] is valid, in one line: the start and end of a one-time
/// permission, or the days, hours and dates of a recurring one.
String shareValidityText({
  required AppLocalizations l10n,
  required Permission permission,
  required tz.Location location,
  required String localeName,
  required int firstDayOfWeekIndex,
}) {
  final schedule = permission.schedule;
  if (permission.type == PermissionType.recurring && schedule != null) {
    final days = formatSchedule(
      l10n,
      schedule,
      localeName,
      firstDayOfWeekIndex,
    );
    final dates = formatDateRange(l10n, schedule, localeName);
    return '$days · $dates';
  }
  final validFrom = permission.validFrom;
  final validUntil = permission.validUntil;
  if (validFrom == null || validUntil == null) return '';
  return l10n.permissionWindow(
    formatPermissionTime(validFrom, location, localeName),
    formatPermissionTime(validUntil, location, localeName),
  );
}
