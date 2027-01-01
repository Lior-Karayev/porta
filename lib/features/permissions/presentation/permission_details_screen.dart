import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../activity/presentation/saved_activity_mark.dart';
import '../../invitations/domain/share_rules.dart';
import '../domain/permission.dart';
import '../domain/permission_failure.dart';
import '../domain/permission_status.dart';
import '../domain/permission_view.dart';
import 'permission_card.dart';
import 'permission_details_controller.dart';
import 'permission_labels.dart';
import 'permissions_controller.dart';

/// S-04 Permission details (FR-10, FR-11, FR-13, P-F02 §10).
///
/// Shows the guest, gate, status, validity and remaining openings, and the
/// actions allowed for the status ([actionsFor]). Cancelling asks for
/// confirmation first (FR-11, AC-04.3). When the app is built with P-F03,
/// an active or scheduled permission also offers "Share invitation", which
/// opens S-05 (Share, Copy link, Show QR). Recent activity arrives with
/// P-F05.
///
/// Without a connection it shows the saved copy with its time and no action
/// (NFR-14). Actions the backend does not support yet are hidden.
class PermissionDetailsScreen extends StatefulWidget {
  /// Creates the screen for [permissionId].
  const PermissionDetailsScreen({super.key, required this.permissionId});

  /// The permission to show.
  final String permissionId;

  @override
  State<PermissionDetailsScreen> createState() =>
      _PermissionDetailsScreenState();
}

class _PermissionDetailsScreenState extends State<PermissionDetailsScreen> {
  late final PermissionDetailsController _controller =
      PermissionDetailsController(
        repository: context.read<AppDependencies>().permissionRepository!,
        permissionId: widget.permissionId,
        onChanged: context.read<PermissionsController>().replace,
        saved: context.read<AppDependencies>().savedPermissions,
        onRefused: context.read<PermissionsController>().refused,
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(PermissionAction action) async {
    if (action == PermissionAction.cancel && !await _confirmCancel()) return;
    await _controller.run(action);
  }

  Future<bool> _confirmCancel() async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.permissionCancelTitle),
        content: Text(l10n.permissionCancelBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.permissionKeep),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.permissionCancel),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final list = context.watch<PermissionsController>();
    final deps = context.read<AppDependencies>();
    final withInvitations = deps.invitationRepository != null;
    final features = deps.permissionFeatures;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.permissionDetailsTitle)),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final c = _controller;
          final view = c.view;
          if (c.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (view == null) {
            return Center(
              child: Text(switch (c.failure) {
                final failure? => _failureText(l10n, failure, null),
                null => l10n.permissionsLoadFailed,
              }),
            );
          }
          final savedAt = c.savedAt;
          final isCurrent = c.isCurrent;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (savedAt != null)
                SavedActivityMark(
                  savedAt: savedAt,
                  now: deps.clock.now(),
                  location: list.location,
                  onRetry: c.load,
                ),
              _Details(
                view: view,
                gateName: list.gateName(view.permission.gateId),
                list: list,
              ),
              // A preference, not a lifecycle change; hidden once cancelled
              // (FD-02.13, AC-F02.3).
              if (features.entryNotification &&
                  isCurrent &&
                  view.status != PermissionStatus.cancelled)
                SwitchListTile(
                  key: const Key('notifyOnEntry'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.fieldNotifyOnEntry),
                  value: view.permission.notifyOnEntry,
                  onChanged: c.isSavingNotify || c.running != null
                      ? null
                      : c.setNotifyOnEntry,
                ),
              if (c.notifyFailed)
                _ActionMessage(text: l10n.permissionNotifyFailed),
              if (c.changeRefused)
                _ActionMessage(text: l10n.permissionChangeRefused),
              // Re-share the invitation (P-F03 §10): only for active or
              // scheduled permissions.
              if (withInvitations &&
                  isCurrent &&
                  canShareInvitation(view.status))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FilledButton.icon(
                    key: const Key('action-share-invitation'),
                    icon: const Icon(Icons.share),
                    label: Text(l10n.shareInvitationTitle),
                    onPressed: () => context.pushNamed(
                      AppRoutes.shareInvitation,
                      pathParameters: {'permissionId': view.id},
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (c.isResultUnknown)
                _ActionMessage(text: l10n.permissionResultUnknown)
              else if (c.failure case final failure?)
                _ActionMessage(
                  text: _failureText(l10n, failure, c.failedAction),
                ),
              // The action was confirmed in the dialog already, so Retry does
              // not ask again.
              if (c.failedAction case final action? when isCurrent)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    key: const Key('action-retry'),
                    onPressed: () => c.run(action),
                    child: Text(l10n.retry),
                  ),
                ),
              if (!isCurrent && savedAt == null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    key: const Key('permission-retry'),
                    onPressed: c.load,
                    child: Text(l10n.retry),
                  ),
                ),
              if (features.lifecycle && isCurrent)
                for (final action in actionsFor(view.status))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _ActionButton(
                      action: action,
                      busy: c.running == action,
                      enabled: c.running == null && !c.isSavingNotify,
                      onPressed: () => _run(action),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  static String _failureText(
    AppLocalizations l10n,
    PermissionFailure failure,
    PermissionAction? action,
  ) => switch (failure) {
    PermissionInvalidTransitionFailure() => l10n.permissionInvalidTransition,
    PermissionNotFoundFailure() => l10n.permissionNotFound,
    PermissionNotAllowedFailure() => l10n.permissionNotAllowed,
    // "lost": the answer was lost, and the permission read after it shows that
    // the action did not happen.
    PermissionUnavailableFailure(maybeStored: final lost) => switch (action) {
      PermissionAction.suspend when lost => l10n.permissionSuspendNotDone,
      PermissionAction.resume when lost => l10n.permissionResumeNotDone,
      PermissionAction.cancel when lost => l10n.permissionCancelNotDone,
      PermissionAction.suspend => l10n.permissionSuspendFailed,
      PermissionAction.resume => l10n.permissionResumeFailed,
      PermissionAction.cancel => l10n.permissionCancelFailed,
      null => l10n.permissionsLoadFailed,
    },
    PermissionValidationFailure() ||
    PermissionRequestReusedFailure() => l10n.errorUnexpected,
  };
}

/// The read-only facts of the permission.
class _Details extends StatelessWidget {
  const _Details({
    required this.view,
    required this.gateName,
    required this.list,
  });

  final PermissionView view;
  final String gateName;
  final PermissionsController list;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final permission = view.permission;
    final location = list.location;
    final localeName = Localizations.localeOf(context).toLanguageTag();
    final validFrom = permission.validFrom;
    final validUntil = permission.validUntil;
    final schedule = permission.schedule;
    final window = permissionWindowText(context, view, location);
    final firstDay = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                permission.guestName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            PermissionStatusChip(status: view.status),
          ],
        ),
        const SizedBox(height: 8),
        _Fact(
          label: l10n.fieldType,
          value: permission.type == PermissionType.oneTime
              ? l10n.typeOneTime
              : l10n.typeRecurring,
        ),
        _Fact(label: l10n.fieldGate, value: gateName),
        _Fact(
          label: l10n.permissionFieldStatus,
          value: l10n.permissionStatus(view.status),
        ),
        if (validFrom != null && validUntil != null && location != null)
          _Fact(
            label: l10n.permissionFieldValidity,
            ltr: true,
            value: l10n.permissionWindow(
              formatPermissionTime(validFrom, location, localeName),
              formatPermissionTime(validUntil, location, localeName),
            ),
          ),
        if (schedule != null) ...[
          _Fact(
            label: l10n.permissionFieldValidity,
            ltr: true,
            value: formatDateRange(l10n, schedule, localeName),
          ),
          _Fact(
            label: l10n.permissionFieldSchedule,
            value: formatSchedule(l10n, schedule, localeName, firstDay),
          ),
        ],
        if (window != null)
          _Fact(label: l10n.permissionFieldNextWindow, child: window),
        _Fact(
          label: l10n.permissionFieldOpenings,
          value: l10n.permissionOpeningsLeft(
            view.remainingOpenings,
            permission.maxOpenings,
          ),
        ),
        if (location != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              l10n.permissionTimeZoneNote(location.name),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

/// One "label: value" line.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, this.value, this.child, this.ltr = false});

  final String label;
  final String? value;
  final Widget? child;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          Expanded(
            child:
                child ??
                Text(
                  value ?? '',
                  textDirection: ltr ? TextDirection.ltr : null,
                ),
          ),
        ],
      ),
    );
  }
}

/// One lifecycle button. Cancel is shown as a destructive action.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.action,
    required this.busy,
    required this.enabled,
    required this.onPressed,
  });

  final PermissionAction action;
  final bool busy;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = switch (action) {
      PermissionAction.suspend => l10n.permissionSuspend,
      PermissionAction.resume => l10n.permissionResume,
      PermissionAction.cancel => l10n.permissionCancel,
    };
    final child = busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label);
    final key = Key('action-${action.name}');
    if (action == PermissionAction.cancel) {
      return OutlinedButton(
        key: key,
        style: OutlinedButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.error,
        ),
        onPressed: enabled ? onPressed : null,
        child: child,
      );
    }
    return FilledButton.tonal(
      key: key,
      onPressed: enabled ? onPressed : null,
      child: child,
    );
  }
}

/// The message after a failed action, with the status left unchanged.
class _ActionMessage extends StatelessWidget {
  const _ActionMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
    );
  }
}
