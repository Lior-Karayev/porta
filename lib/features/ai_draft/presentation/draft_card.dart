import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/permission_draft.dart';
import 'draft_labels.dart';

/// One saved draft as a list entry: name, type and dates, the engine that
/// produced it, and whether it is incomplete (AC-13.22, AC-13.30).
///
/// The "Incomplete" state is shown as words in a chip, not by colour alone.
class DraftCard extends StatelessWidget {
  /// Creates the card. [onDelete] is optional (Home has no delete button).
  const DraftCard({
    super.key,
    required this.draft,
    required this.onOpen,
    this.onDelete,
  });

  /// The saved draft to show.
  final PermissionDraft draft;

  /// Called when the card is tapped.
  final VoidCallback onOpen;

  /// Called when the delete button is tapped; no button when null.
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final content = draft.draft;
    final summary = draftSummary(l10n, content);
    final missing = content.flags.length;
    final name = content.guestName ?? l10n.draftUntitled;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        onTap: onOpen,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 16,
              top: 12,
              bottom: 12,
              end: 8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: theme.textTheme.titleMedium),
                      if (summary.isNotEmpty) Text(summary),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(l10n.sourceLabel(draft.source)),
                          ),
                          Chip(
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              missing == 0
                                  ? Icons.check_circle_outline
                                  : Icons.pending_outlined,
                              size: 18,
                            ),
                            label: Text(
                              missing == 0
                                  ? l10n.draftComplete
                                  : l10n.draftIncomplete(missing),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (onDelete != null)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: l10n.delete,
                    onPressed: onDelete,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
