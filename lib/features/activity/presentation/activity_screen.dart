import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../permissions/domain/permission_view.dart';
import '../../permissions/presentation/permission_labels.dart';
import '../../permissions/presentation/permissions_controller.dart';
import '../data/activity_reader.dart';
import '../domain/access_event.dart';
import 'activity_controller.dart';
import 'activity_labels.dart';
import 'saved_activity_mark.dart';

/// S-06 Activity: who entered with the resident's permissions, and when
/// (FR-27, P-F05 §10).
///
/// Newest first, with filters by permission and by result. It shows a
/// loading indicator, an error with Retry (AC-06.14), a saved list with the
/// time it was loaded when there is no connection (NFR-14), an empty state
/// (AC-06.3) and a "nothing matches" state with "Clear filters"
/// (AC-06.15). Tapping a row opens that permission (S-04).
///
/// In the demo build a "Simulate entry" button stands in for the gate
/// (P-F04 is not built yet), so the history can be tried end to end.
class ActivityScreen extends StatefulWidget {
  /// Creates the screen. Tests may pass a [controller].
  const ActivityScreen({super.key, this.controller});

  /// A controller to use instead of building one.
  final ActivityController? controller;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

/// The two kinds of demo simulation.
enum _Simulation { entry, burst }

class _ActivityScreenState extends State<ActivityScreen> {
  late final ActivityController _controller =
      widget.controller ?? _build(context.read<AppDependencies>());

  static ActivityController _build(AppDependencies deps) => ActivityController(
    reader:
        deps.activityReader ??
        ActivityReader(
          events: deps.accessEventRepository!,
          currentUser: () => deps.session.session?.user,
          clock: deps.clock,
        ),
    demoRecorder: deps.isDemoMode ? deps.demoAccessEventRecorder : null,
    notificationSettings: deps.notificationSettings,
  );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _showMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Demo only: pick a permission and what happens, then record it.
  Future<void> _simulate() async {
    final l10n = context.l10n;
    final list = context.read<PermissionsController>();
    final repository = context.read<AppDependencies>().permissionRepository;
    if (list.all.isEmpty || repository == null) {
      _showMessage(l10n.activitySimulateNoPermissions);
      return;
    }
    final picked = await showDialog<PermissionView>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(l10n.activitySimulatePickPermission),
        children: [
          for (final view in list.all)
            SimpleDialogOption(
              key: Key('simulate-permission-${view.id}'),
              onPressed: () => Navigator.of(dialogContext).pop(view),
              child: Text(_permissionLabel(view, list)),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final kind = await showDialog<_Simulation>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(l10n.activitySimulatePickKind),
        children: [
          SimpleDialogOption(
            key: const Key('simulate-entry'),
            onPressed: () => Navigator.of(dialogContext).pop(_Simulation.entry),
            child: Text(l10n.activitySimulateEntry),
          ),
          SimpleDialogOption(
            key: const Key('simulate-burst'),
            onPressed: () => Navigator.of(dialogContext).pop(_Simulation.burst),
            child: Text(l10n.activitySimulateBurst),
          ),
        ],
      ),
    );
    if (kind == null || !mounted) return;
    try {
      // Read the permission again, so the simulated answer uses its status
      // now, not the one from when the list was loaded.
      final fresh = await repository.getPermission(picked.id);
      if (kind == _Simulation.burst) {
        await _controller.simulateBurst(fresh);
        return;
      }
      final outcome = await _controller.simulateEntry(fresh);
      if (outcome.notify && mounted) {
        _showMessage(
          l10n.activityDemoNotification(
            l10n.entryNotification(
              fresh.permission.guestName,
              list.gateName(fresh.permission.gateId),
            ),
          ),
        );
      }
    } on Object {
      if (mounted) _showMessage(l10n.errorUnexpected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final list = context.watch<PermissionsController>();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.activityTitle)),
      floatingActionButton: _controller.canSimulate
          ? FloatingActionButton.extended(
              key: const Key('activity-simulate'),
              onPressed: _simulate,
              icon: const Icon(Icons.science_outlined),
              label: Text(l10n.activitySimulate),
            )
          : null,
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final c = _controller;
          return RefreshIndicator(
            onRefresh: c.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                _Filters(controller: c, list: list),
                const SizedBox(height: 8),
                if (c.savedAt case final savedAt?)
                  SavedActivityMark(
                    savedAt: savedAt,
                    now: context.read<AppDependencies>().clock.now(),
                    location: list.location,
                    onRetry: c.load,
                  ),
                ..._body(context, c, list),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    ActivityController c,
    PermissionsController list,
  ) {
    final l10n = context.l10n;
    return switch (c.state) {
      ActivityViewState.loading => [
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
      ActivityViewState.failed => [
        _Message(text: l10n.activityLoadFailed),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonal(
            key: const Key('activity-retry'),
            onPressed: c.load,
            child: Text(l10n.retry),
          ),
        ),
      ],
      ActivityViewState.empty => [_Message(text: l10n.activityEmpty)],
      ActivityViewState.noResults => [
        _Message(text: l10n.activityNoResults),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('activity-clear-filters'),
            onPressed: c.clearFilters,
            child: Text(l10n.activityClearFilters),
          ),
        ),
      ],
      ActivityViewState.list => [
        for (final event in c.visible) _EventTile(event: event, list: list),
      ],
    };
  }
}

/// "Guest · Gate", the name of a permission in the filter and the dialogs.
String _permissionLabel(PermissionView view, PermissionsController list) =>
    '${view.permission.guestName} · ${list.gateName(view.permission.gateId)}';

/// The permission filter and the result filter.
class _Filters extends StatelessWidget {
  const _Filters({required this.controller, required this.list});

  final ActivityController controller;
  final PermissionsController list;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selected = controller.permissionFilter;
    // A filter on a permission that is no longer listed falls back to "all",
    // because a dropdown must show one of its own items.
    final known = list.all.any((view) => view.id == selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButton<String?>(
          key: const Key('activity-permission-filter'),
          isExpanded: true,
          value: known ? selected : null,
          onChanged: controller.selectPermission,
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(l10n.activityAllPermissions),
            ),
            for (final view in list.all)
              DropdownMenuItem<String?>(
                value: view.id,
                child: Text(
                  _permissionLabel(view, list),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              key: const Key('activity-result-all'),
              label: Text(l10n.activityFilterAll),
              selected: controller.resultFilter == null,
              onSelected: (_) => controller.selectResult(null),
            ),
            ChoiceChip(
              key: const Key('activity-result-granted'),
              label: Text(l10n.activityFilterGranted),
              selected: controller.resultFilter == AccessResult.granted,
              onSelected: (_) => controller.selectResult(AccessResult.granted),
            ),
            ChoiceChip(
              key: const Key('activity-result-denied'),
              label: Text(l10n.activityFilterDenied),
              selected: controller.resultFilter == AccessResult.denied,
              onSelected: (_) => controller.selectResult(AccessResult.denied),
            ),
          ],
        ),
      ],
    );
  }
}

/// One row: who, at which gate, when, and the result as text and icon.
class _EventTile extends StatelessWidget {
  const _EventTile({required this.event, required this.list});

  final AccessEvent event;
  final PermissionsController list;

  /// The gate's name: the one that came with the event, or else the name of
  /// an active gate. Null when there is none, so a row never shows an ID
  /// (AC-06.24, AC-06.63).
  String? _gateName() {
    final id = event.requestedGateId;
    if (event.requestedGateName != null || id == null) {
      return event.requestedGateName;
    }
    final name = list.gateName(id);
    return name == id ? null : name;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final localeName = Localizations.localeOf(context).toLanguageTag();
    final location = list.location;
    final time = location == null
        ? DateFormat('dd/MM HH:mm', localeName).format(event.occurredAt)
        : formatPermissionTime(event.occurredAt, location, localeName);
    final guest = event.guestNameSnapshot ?? l10n.activityUnknownGuest;
    final gate = _gateName();
    final title = gate == null ? guest : '$guest · $gate';
    final granted = event.result == AccessResult.granted;
    final permissionId = event.permissionId;
    return ListTile(
      key: Key('activity-event-${event.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(granted ? Icons.check_circle_outline : Icons.block),
      title: Text(title),
      subtitle: Text('$time · ${l10n.activityResult(event)}'),
      onTap: permissionId == null
          ? null
          : () => context.pushNamed(
              AppRoutes.permissionDetails,
              pathParameters: {'permissionId': permissionId},
            ),
    );
  }
}

/// A short message in the body of the list.
class _Message extends StatelessWidget {
  const _Message({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(text, textAlign: TextAlign.center),
  );
}
