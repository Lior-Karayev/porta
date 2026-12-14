import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import 'draft_card.dart';
import 'drafts_controller.dart';

/// S-13a Drafts list: the resident's saved drafts. Tap to edit, delete with a
/// confirmation, empty state when there are none.
class DraftsListScreen extends StatelessWidget {
  /// Creates the screen.
  const DraftsListScreen({super.key});

  Future<void> _confirmDelete(
    BuildContext context,
    DraftsController controller,
    String id,
  ) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.draftDeleteTitle),
        content: Text(l10n.draftDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final deleted = await controller.delete(id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(deleted ? l10n.draftDeleted : l10n.errorUnexpected),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controller = context.watch<DraftsController>();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.draftsTitle),
        leading: BackButton(
          onPressed: () => context.canPop()
              ? context.pop()
              : context.goNamed(AppRoutes.home),
        ),
      ),
      body: SafeArea(
        child: controller.isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (controller.someUnreadable)
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: ListTile(
                        leading: const Icon(Icons.warning_amber_outlined),
                        title: Text(l10n.draftsUnreadable),
                      ),
                    ),
                  if (controller.drafts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          Icon(
                            Icons.drafts_outlined,
                            size: 64,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            l10n.draftsEmptyTitle,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.draftsEmptyBody,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  for (final draft in controller.drafts)
                    DraftCard(
                      draft: draft,
                      onOpen: () async {
                        await context.pushNamed(
                          AppRoutes.draftEditor,
                          queryParameters: {'id': draft.id},
                        );
                        await controller.load();
                      },
                      onDelete: () =>
                          _confirmDelete(context, controller, draft.id),
                    ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.auto_fix_high),
        label: Text(l10n.describeInWords),
        onPressed: () => context.pushNamed(AppRoutes.describePermission),
      ),
    );
  }
}
