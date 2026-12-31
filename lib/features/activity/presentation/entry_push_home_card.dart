import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/entry_push_consent.dart';
import 'entry_push_explanation.dart';

/// Home's part in the entry notifications of this phone (P-F05.3 §8 rule 6),
/// above the list of a resident who has permissions:
///
/// - never asked on this phone: the explanation with its question (AC-06.75);
/// - "Not now" earlier, or blocked by Android: a tip that leads back, which the
///   resident can hide for good (AC-06.2, AC-06.74).
///
/// It takes no space when there is nothing to say, and in a build without push.
class EntryPushHomeCard extends StatefulWidget {
  /// Creates the card.
  const EntryPushHomeCard({super.key});

  @override
  State<EntryPushHomeCard> createState() => _EntryPushHomeCardState();
}

class _EntryPushHomeCardState extends State<EntryPushHomeCard> {
  late final EntryPushConsent? _consent = context
      .read<AppDependencies>()
      .entryPushConsent;
  late final AppLifecycleListener _lifecycle;
  bool _explain = false;
  EntryPushOnPhone? _tip;

  @override
  void initState() {
    super.initState();
    // Back from the Android settings, there may be nothing left to say.
    _lifecycle = AppLifecycleListener(onShow: _read);
    _consent?.answers.addListener(_read);
    _read();
  }

  @override
  void dispose() {
    _consent?.answers.removeListener(_read);
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final consent = _consent;
    if (consent == null) return;
    final explain = await consent.shouldExplain();
    final tip = explain ? null : await consent.reminder();
    if (!mounted) return;
    setState(() {
      _explain = explain;
      _tip = tip;
    });
  }

  void _hide() {
    setState(() => _tip = null);
    _consent?.hideReminder();
  }

  @override
  Widget build(BuildContext context) {
    final consent = _consent;
    if (consent == null) return const SizedBox.shrink();
    if (_explain) return const EntryPushExplanation();
    final l10n = context.l10n;
    final (text, label, action) = switch (_tip) {
      EntryPushOnPhone.off => (
        l10n.entryPushPhoneOff,
        l10n.entryPushTurnOn,
        consent.allow,
      ),
      EntryPushOnPhone.blocked => (
        l10n.entryPushPhoneBlocked,
        l10n.entryPushOpenSettings,
        consent.openPhoneSettings,
      ),
      _ => (null, null, null),
    };
    if (text == null || label == null || action == null) {
      return const SizedBox.shrink();
    }
    return Card(
      key: const Key('entry-push-tip'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text),
            // Wraps on a narrow screen or with large text (NFR-15).
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  key: const Key('entry-push-tip-action'),
                  onPressed: action,
                  child: Text(label),
                ),
                TextButton(
                  key: const Key('entry-push-tip-hide'),
                  onPressed: _hide,
                  child: Text(l10n.entryPushHideTip),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
