import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/entry_push_consent.dart';

/// The S-12 row about this phone: whether entry pushes arrive on it, and the
/// way to turn them on (P-F05.3 §8 rule 6, P-F05.4 §8 rule 7).
///
/// It is separate from the switch above it, which is the resident's choice for
/// all their phones. It takes no space when there is nothing to do: when pushes
/// arrive here, or this phone or build cannot receive them.
class EntryPushPhoneTile extends StatefulWidget {
  /// Creates the row over [consent].
  const EntryPushPhoneTile({super.key, required this.consent});

  /// What is known about this phone, and the actions.
  final EntryPushConsent consent;

  @override
  State<EntryPushPhoneTile> createState() => _EntryPushPhoneTileState();
}

class _EntryPushPhoneTileState extends State<EntryPushPhoneTile> {
  late final AppLifecycleListener _lifecycle;
  EntryPushOnPhone? _state;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Back from the Android settings, the answer may be another one (AC-06.59).
    _lifecycle = AppLifecycleListener(onShow: _read);
    _read();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final state = await widget.consent.onThisPhone();
    if (mounted) setState(() => _state = state);
  }

  /// Runs [action] once, then reads the state again.
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    await action();
    await _read();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final consent = widget.consent;
    final (text, label, action) = switch (_state) {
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
      EntryPushOnPhone.on ||
      EntryPushOnPhone.unavailable ||
      null => (null, null, null),
    };
    if (text == null || label == null || action == null) {
      return const SizedBox.shrink();
    }
    return ListTile(
      key: const Key('entry-push-phone'),
      leading: const Icon(Icons.notifications_off_outlined),
      title: Text(text),
      // Below the text and not beside it, so large text fits (NFR-15).
      subtitle: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const Key('entry-push-phone-action'),
          onPressed: _busy ? null : () => _run(action),
          child: Text(label),
        ),
      ),
    );
  }
}
