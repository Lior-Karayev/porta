import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n/l10n.dart';
import '../domain/permission.dart';
import '../domain/permission_status.dart';
import '../domain/permission_view.dart';
import 'permission_labels.dart';

/// One permission in the S-02 list (FR-14): guest, type, status, gate, the
/// next window and the remaining openings.
class PermissionCard extends StatelessWidget {
  /// Creates the card. [location] is the community time zone, or null when
  /// it is unknown (times are then left out). [onOpen] opens S-04.
  const PermissionCard({
    super.key,
    required this.view,
    required this.gateName,
    required this.location,
    required this.onOpen,
  });

  /// The permission to show.
  final PermissionView view;

  /// The gate's display name.
  final String gateName;

  /// The community time zone.
  final tz.Location? location;

  /// Called when the card is tapped.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final permission = view.permission;
    final type = permission.type == PermissionType.oneTime
        ? l10n.typeOneTime
        : l10n.typeRecurring;
    final window = permissionWindowText(context, view, location);
    final schedule = permission.schedule;
    return Card(
      child: ListTile(
        onTap: onOpen,
        minVerticalPadding: 12,
        title: Text(permission.guestName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$type · $gateName'),
            if (schedule != null)
              Text(
                formatSchedule(
                  l10n,
                  schedule,
                  Localizations.localeOf(context).toLanguageTag(),
                  MaterialLocalizations.of(context).firstDayOfWeekIndex,
                ),
              ),
            ?window,
            Text(
              l10n.permissionOpeningsLeft(
                view.remainingOpenings,
                permission.maxOpenings,
              ),
            ),
          ],
        ),
        trailing: PermissionStatusChip(status: view.status),
      ),
    );
  }
}

/// The status as a text label (never colour alone, NFR-15).
class PermissionStatusChip extends StatelessWidget {
  /// Creates the chip.
  const PermissionStatusChip({super.key, required this.status});

  /// The status to show.
  final PermissionStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ended =
        status == PermissionStatus.expired ||
        status == PermissionStatus.exhausted ||
        status == PermissionStatus.cancelled;
    return Chip(
      label: Text(context.l10n.permissionStatus(status)),
      backgroundColor: ended
          ? scheme.surfaceContainerHighest
          : scheme.secondaryContainer,
    );
  }
}

/// The next (or current) window of [view] as a left-to-right text unit, or
/// null when there is no window or no time zone.
///
/// Times are shown in the community time zone and kept left to right even in
/// Hebrew, so a range reads correctly (NFR-17).
Widget? permissionWindowText(
  BuildContext context,
  PermissionView view,
  tz.Location? location,
) {
  final start = view.nextWindowStart;
  final end = view.nextWindowEnd;
  if (start == null || end == null || location == null) return null;
  final localeName = Localizations.localeOf(context).toLanguageTag();
  return Text(
    context.l10n.permissionWindow(
      formatPermissionTime(start, location, localeName),
      formatPermissionTime(end, location, localeName),
    ),
    textDirection: TextDirection.ltr,
  );
}
