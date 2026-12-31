import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../activity/presentation/entry_push_home_card.dart';
import '../../ai_draft/presentation/ai_reason_line.dart';
import '../../ai_draft/presentation/draft_card.dart';
import '../../ai_draft/presentation/drafts_controller.dart';
import '../../auth/presentation/demo_mode_banner.dart';
import '../../auth/presentation/session_controller.dart';
import '../../permissions/presentation/permission_list_panel.dart';

/// S-02 Resident home: the resident's landing page.
///
/// Sprint 01 skeleton. It shows the app bar with sign out, the empty state of
/// "My permissions" with both ways to create a permission, and a
/// "New permission" button that opens the chooser from the Master PRD
/// wireframe (fill in the form, or describe in words). When the app is built
/// with permission management (P-F02), the list and its status filters
/// (FR-14) replace the empty state once the resident has a permission.
class HomeScreen extends StatelessWidget {
  /// Creates the home screen.
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.homeTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: l10n.signOut,
            onPressed: () => context.read<SessionController>().signOut(),
          ),
        ],
      ),
      body: Column(
        children: [
          const DemoModeBanner(),
          Expanded(
            child: context.read<AppDependencies>().permissionRepository == null
                ? const _EmptyPermissions()
                : const PermissionListPanel(
                    empty: _EmptyPermissions(),
                    header: EntryPushHomeCard(),
                    footer: _MyDrafts(),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(l10n.newPermission),
        onPressed: () => showNewPermissionChooser(context),
      ),
    );
  }
}

/// Opens the "+ New permission" chooser: fill in the form (S-03) or
/// describe the permission in words (S-13).
Future<void> showNewPermissionChooser(BuildContext context) {
  final l10n = context.l10n;
  final availability = context.read<AppDependencies>().aiAvailability;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      // Scrolls when the reason line and large text do not fit the sheet.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: Text(l10n.newPermissionFillForm),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.pushNamed(AppRoutes.newPermission);
              },
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: Text(l10n.describeInWords),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.pushNamed(AppRoutes.describePermission);
              },
            ),
            RememberedAiReasonLine(
              availability: availability,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The empty state of "My permissions": explains how to start and offers
/// both ways to create the first permission.
class _EmptyPermissions extends StatelessWidget {
  const _EmptyPermissions();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.door_front_door_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.homeEmptyTitle,
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.homeEmptyBody,
              style: textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.edit_note),
              label: Text(l10n.newPermissionFillForm),
              onPressed: () => context.pushNamed(AppRoutes.newPermission),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: Text(l10n.describeInWords),
              onPressed: () => context.pushNamed(AppRoutes.describePermission),
            ),
            RememberedAiReasonLine(
              availability: context.read<AppDependencies>().aiAvailability,
              padding: const EdgeInsets.only(top: 12),
            ),
            const SizedBox(height: 32),
            const _MyDrafts(),
          ],
        ),
      ),
    );
  }
}

/// "My drafts" on Home: the three most recent saved drafts (P-F06, D-48),
/// with a link to the full list (S-13a). Drafts are not permissions: they
/// live on this device only.
class _MyDrafts extends StatelessWidget {
  const _MyDrafts();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final drafts = context.watch<DraftsController>().drafts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.draftsTitle,
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.start,
        ),
        const SizedBox(height: 8),
        for (final draft in drafts.take(3))
          DraftCard(
            draft: draft,
            onOpen: () => context.pushNamed(
              AppRoutes.draftEditor,
              queryParameters: {'id': draft.id},
            ),
          ),
        TextButton(
          onPressed: () => context.pushNamed(AppRoutes.drafts),
          child: Text(l10n.draftsSeeAll),
        ),
      ],
    );
  }
}
