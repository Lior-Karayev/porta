import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n/l10n.dart';
import '../../permissions/presentation/permission_labels.dart';
import '../domain/access_event.dart';

/// Turns P-F05 codes into localised text. Screens never show a reason code
/// (P-F04 §8.2 lists the codes; this is the resident-facing wording).
extension ActivityLabels on AppLocalizations {
  /// The short text of a denial [reason].
  String activityReason(AccessReason reason) => switch (reason) {
    AccessReason.notStarted => activityReasonNotStarted,
    AccessReason.outsideHours => activityReasonOutsideHours,
    AccessReason.suspended => activityReasonSuspended,
    AccessReason.gateInactive => activityReasonGateInactive,
    AccessReason.rateLimited => activityReasonRateLimited,
    AccessReason.cancelled => activityReasonCancelled,
    AccessReason.expired => activityReasonExpired,
    AccessReason.exhausted => activityReasonExhausted,
    AccessReason.invalidLink => activityReasonInvalidLink,
    AccessReason.gateNotAllowed => activityReasonGateNotAllowed,
    AccessReason.duplicateRequest => activityReasonDuplicateRequest,
  };

  /// The result of [event] as text: "Granted", or "Denied: (reason)", with
  /// the number of attempts for a rate-limit summary. The result is always
  /// written out, never shown by colour alone (NFR-15).
  String activityResult(AccessEvent event) {
    if (event.result == AccessResult.granted) return activityGranted;
    final reason = event.reason;
    final text = activityDenied(
      reason == null ? activityReasonUnknown : activityReason(reason),
    );
    final attempts = event.attemptCount;
    return event.kind == AccessEventKind.rateLimitSummary && attempts != null
        ? '$text · ${activityAttempts(attempts)}'
        : text;
  }
}

/// The icon next to the result text of [event].
IconData activityResultIcon(AccessEvent event) =>
    event.result == AccessResult.granted
    ? Icons.check_circle_outline
    : Icons.block;

/// When [event] happened, in the community's time zone [location]; null falls
/// back to the phone's own zone.
String activityTime(
  BuildContext context,
  AccessEvent event,
  tz.Location? location,
) {
  final localeName = Localizations.localeOf(context).toLanguageTag();
  return location == null
      ? DateFormat('dd/MM HH:mm', localeName).format(event.occurredAt.toLocal())
      : formatPermissionTime(event.occurredAt, location, localeName);
}
