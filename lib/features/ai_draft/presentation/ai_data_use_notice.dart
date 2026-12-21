import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';

/// What the resident chose on the data-use notice.
enum AiNoticeChoice {
  /// "Accept": remember it and make the request.
  accept,

  /// "Use basic draft": the offline parser drafts and nothing is sent.
  useBasic,
}

/// Shows the one-time data-use notice of S-13 (AC-13.29, AC-13.34, F062-4).
///
/// It says what is sent, that on Gemini's free tier Google may use the prompts
/// and human reviewers may read them, and that no personal data should be
/// typed. Returns null when the resident dismisses it (back or tap outside):
/// nothing is created and the typed text stays.
Future<AiNoticeChoice?> showAiDataUseNotice(BuildContext context) {
  return showModalBottomSheet<AiNoticeChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final l10n = context.l10n;
      final theme = Theme.of(context);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.aiNoticeTitle,
                style: theme.textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.aiNoticeSent, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 12),
            Text(l10n.aiNoticeFreeTier, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 12),
            Text(l10n.aiNoticePersonalData, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(AiNoticeChoice.accept),
              child: Text(l10n.aiNoticeAccept),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () =>
                  Navigator.of(context).pop(AiNoticeChoice.useBasic),
              child: Text(l10n.aiNoticeUseBasic),
            ),
          ],
        ),
      );
    },
  );
}
