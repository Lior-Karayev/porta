import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/entry_push_consent.dart';

/// The short explanation before Android asks for the notification permission
/// (P-F05.3 §8 rule 6, §10), with "Allow" and "Not now".
///
/// It takes no space unless there is something to ask: not in a build without
/// push, not on a phone that cannot receive pushes, and never again after an
/// answer on this phone.
class EntryPushExplanation extends StatefulWidget {
  /// Creates the explanation.
  const EntryPushExplanation({super.key});

  @override
  State<EntryPushExplanation> createState() => _EntryPushExplanationState();
}

class _EntryPushExplanationState extends State<EntryPushExplanation> {
  late final EntryPushConsent? _consent = context
      .read<AppDependencies>()
      .entryPushConsent;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final show = await _consent?.shouldExplain() ?? false;
    if (mounted && show) setState(() => _visible = true);
  }

  /// Hides the explanation at once, so one tap gives one answer.
  void _answer(Future<void> Function() answer) {
    setState(() => _visible = false);
    answer();
  }

  @override
  Widget build(BuildContext context) {
    final consent = _consent;
    if (consent == null || !_visible) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Card(
      key: const Key('entry-push-explanation'),
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.entryPushTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(l10n.entryPushBody),
            const SizedBox(height: 8),
            // Wraps on a narrow screen or with large text (NFR-15).
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  key: const Key('entry-push-allow'),
                  onPressed: () => _answer(consent.allow),
                  child: Text(l10n.entryPushAllow),
                ),
                TextButton(
                  key: const Key('entry-push-not-now'),
                  onPressed: () => _answer(consent.notNow),
                  child: Text(l10n.entryPushNotNow),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
