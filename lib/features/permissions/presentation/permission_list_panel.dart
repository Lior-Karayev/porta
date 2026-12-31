import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../activity/presentation/saved_activity_mark.dart';
import '../domain/permission_status.dart';
import 'permission_card.dart';
import 'permission_labels.dart';
import 'permissions_controller.dart';

/// The P-F02 part of S-02 Resident home: the permission list with its
/// filters (FR-14, FD-02.12).
///
/// Home embeds it when a `PermissionRepository` is registered. It reads the
/// shared [PermissionsController].
///
/// - With no permissions at all, it shows [empty] (Home's existing empty
///   state, which explains how to create the first one).
/// - With permissions, it shows the filters (opening on Active), the list
///   for the chosen filter, or "no permission has this status".
/// - Above a saved copy it says when the copy was made (NFR-14). It says
///   "Offline", with Retry, only after the server could not be reached.
/// - [header] is shown above the filters, and [footer] below the list (Home's "My drafts").
class PermissionListPanel extends StatelessWidget {
  /// Creates the panel.
  const PermissionListPanel({
    super.key,
    required this.empty,
    this.header,
    this.footer,
  });

  /// Shown when the resident has no permissions.
  final Widget empty;

  /// Shown above the filters when there are permissions, or null.
  final Widget? header;

  /// Shown under the list, or null.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controller = context.watch<PermissionsController>();

    if (controller.isLoading && controller.all.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final savedAt = controller.savedAt;
    if (controller.failure != null &&
        controller.all.isEmpty &&
        savedAt == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.permissionsLoadFailed),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: controller.load, child: Text(l10n.retry)),
          ],
        ),
      );
    }
    final status = _statusLine(context, controller);
    if (controller.all.isEmpty) {
      if (status == null) return empty;
      return Column(
        children: [
          Padding(padding: const EdgeInsets.all(16), child: status),
          Expanded(child: empty),
        ],
      );
    }

    final visible = controller.visible;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      children: [
        if (status != null) ...[status, const SizedBox(height: 8)],
        ?header,
        SegmentedButton<PermissionFilter>(
          segments: [
            for (final filter in PermissionFilter.values)
              ButtonSegment(
                value: filter,
                label: Text(l10n.permissionFilter(filter)),
              ),
          ],
          selected: {controller.filter},
          onSelectionChanged: (selection) =>
              controller.selectFilter(selection.single),
        ),
        const SizedBox(height: 8),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              l10n.permissionsEmptyFilter,
              textAlign: TextAlign.center,
            ),
          ),
        for (final view in visible)
          PermissionCard(
            key: ValueKey(view.id),
            view: view,
            gateName: controller.gateName(view.permission.gateId),
            location: controller.location,
            onOpen: () => context.pushNamed(
              AppRoutes.permissionDetails,
              pathParameters: {'permissionId': view.id},
            ),
          ),
        if (footer case final footer?) ...[const SizedBox(height: 24), footer],
      ],
    );
  }

  /// What to say above the list: the time of a saved copy, also while the
  /// server is asked, or a failed refresh. Null when the list is current.
  Widget? _statusLine(BuildContext context, PermissionsController controller) {
    final savedAt = controller.savedAt;
    if (savedAt != null && controller.isLoading && controller.failure == null) {
      // The first answer is still on its way, so nothing says "Offline" yet.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text(
            context.l10n.permissionsUpdating(
              _savedTime(context, controller, savedAt),
            ),
            key: const Key('permissions-updating'),
          ),
        ],
      );
    }
    if (savedAt != null) {
      return Column(
        children: [
          if (controller.isLoading) const LinearProgressIndicator(),
          SavedActivityMark(
            savedAt: savedAt,
            now: context.read<AppDependencies>().clock.now(),
            location: controller.location,
            onRetry: controller.load,
          ),
        ],
      );
    }
    if (controller.isLoading || controller.failure == null) return null;
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(child: Text(l10n.permissionsLoadFailed)),
        TextButton(onPressed: controller.load, child: Text(l10n.retry)),
      ],
    );
  }

  /// When the saved copy was made, in the community's time zone, or in the
  /// phone's own zone when that is not known.
  String _savedTime(
    BuildContext context,
    PermissionsController controller,
    DateTime savedAt,
  ) {
    final language = Localizations.localeOf(context).toString();
    final location = controller.location;
    if (location != null) {
      return formatPermissionTime(savedAt, location, language);
    }
    return DateFormat('EEE dd/MM HH:mm', language).format(savedAt.toLocal());
  }
}
