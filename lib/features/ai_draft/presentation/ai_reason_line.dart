import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/ai_availability.dart';
import '../domain/draft_result.dart';

/// One line that says why AI drafts are not available: an icon and the text,
/// so it never relies on colour alone (P-F06.3 §8).
///
/// Shows nothing for a [reason] outside [rememberedRefusalReasons].
class AiReasonLine extends StatelessWidget {
  /// Creates the line for [reason].
  const AiReasonLine({
    required this.reason,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  /// Why AI drafts are not available, or null when they may be.
  final AiUnavailableReason? reason;

  /// Space around the line; there is none when the line is not shown.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = switch (reason) {
      AiUnavailableReason.dailyLimitReached => l10n.aiRefusedUserLimit,
      AiUnavailableReason.quotaExhausted => l10n.aiRefusedGlobalLimit,
      AiUnavailableReason.providerChanged => l10n.aiRefusedSwitchedOff,
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: MergeSemantics(
        child: Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 20,
              semanticLabel: l10n.aiUnavailableLabel,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

/// The reason line for the refusal that is still remembered, kept up to date
/// while the screen is open. Shows nothing in a build without a remote engine.
class RememberedAiReasonLine extends StatelessWidget {
  /// Creates the line over [availability].
  const RememberedAiReasonLine({
    required this.availability,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  /// What the app remembers, or null when there is no remote engine.
  final AiAvailability? availability;

  /// Space around the line when it is shown.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final availability = this.availability;
    if (availability == null) return const SizedBox.shrink();
    return StreamBuilder<void>(
      stream: availability.changes,
      builder: (context, _) => AiReasonLine(
        reason: availability.rememberedRefusal,
        padding: padding,
      ),
    );
  }
}
