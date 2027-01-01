import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../permissions/presentation/permissions_controller.dart';
import 'activity_labels.dart';
import 'recent_activity_controller.dart';
import 'saved_activity_mark.dart';

/// "Recent activity" on S-04: the newest entries of one permission, with a
/// link to all of them (FR-27, P-F05.5 §10).
///
/// It loads by itself and fails by itself, so the rest of S-04 works when
/// only the activity cannot be loaded (AC-06.37). Without a connection it
/// shows the saved entries with the time they were loaded (AC-06.38). It only
/// reads: no control changes anything or waits to be sent (AC-06.39).
///
/// The guest's name is not repeated, because S-04 is about one guest. In a
/// build without P-F05 the section is empty.
class RecentActivitySection extends StatefulWidget {
  /// Creates the section for [permissionId].
  const RecentActivitySection({super.key, required this.permissionId});

  /// The permission whose entries are shown.
  final String permissionId;

  @override
  State<RecentActivitySection> createState() => _RecentActivitySectionState();
}

/// Kept alive, so scrolling S-04 does not load the entries again.
class _RecentActivitySectionState extends State<RecentActivitySection>
    with AutomaticKeepAliveClientMixin {
  RecentActivityController? _controller;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final history = context.read<AppDependencies>().activityHistory;
    if (history == null) return;
    _controller = RecentActivityController(
      history: history,
      permissionId: widget.permissionId,
    )..load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final location = context.watch<PermissionsController>().location;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 32),
          Semantics(
            header: true,
            child: Text(
              l10n.recentActivityTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (controller.savedAt case final savedAt?)
            SavedActivityMark(
              savedAt: savedAt,
              now: context.read<AppDependencies>().clock.now(),
              location: location,
              onRetry: controller.load,
            ),
          ...switch (controller.state) {
            RecentActivityState.loading => const [
              Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            RecentActivityState.failed ||
            RecentActivityState.failedNoneSaved => [
              _Message(l10n.activityLoadFailed),
              if (controller.state == RecentActivityState.failedNoneSaved)
                _Message(l10n.recentActivityNoneSaved),
              TextButton(
                key: const Key('recent-activity-retry'),
                onPressed: controller.load,
                child: Text(l10n.retry),
              ),
            ],
            RecentActivityState.empty => [_Message(l10n.recentActivityEmpty)],
            RecentActivityState.noneSaved => [
              _Message(l10n.recentActivityNoneSaved),
            ],
            RecentActivityState.list => [
              for (final event in controller.events)
                ListTile(
                  key: Key('recent-event-${event.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(activityResultIcon(event)),
                  title: Text(l10n.activityResult(event)),
                  subtitle: Text(activityTime(context, event, location)),
                ),
            ],
          },
          TextButton(
            key: const Key('recent-activity-all'),
            // Pushed, so Back returns to this permission.
            onPressed: () => context.pushNamed(
              AppRoutes.activity,
              queryParameters: {
                AppRoutes.activityPermissionParam: widget.permissionId,
              },
            ),
            child: Text(l10n.recentActivityAll),
          ),
        ],
      ),
    );
  }
}

/// A short text in place of the rows.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(text),
  );
}
