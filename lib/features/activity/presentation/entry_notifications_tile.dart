import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/notification_settings.dart';

/// The S-12 switch for all entry notifications (FR-29, AC-06.11).
///
/// While it is off, no entry notification is sent for any permission. Each
/// permission keeps its own "Notify me on entry" value (P-F02), so turning
/// the switch back on restores every permission's own setting.
class EntryNotificationsTile extends StatefulWidget {
  /// Creates the switch over [settings].
  const EntryNotificationsTile({super.key, required this.settings});

  /// Where the value is read and saved.
  final NotificationSettings settings;

  @override
  State<EntryNotificationsTile> createState() => _EntryNotificationsTileState();
}

class _EntryNotificationsTileState extends State<EntryNotificationsTile> {
  bool? _on;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    bool on;
    try {
      on = await widget.settings.allEntriesOn();
    } on Object {
      on = true;
    }
    if (mounted) setState(() => _on = on);
  }

  Future<void> _set(bool on) async {
    final before = _on;
    setState(() {
      _on = on;
      _saving = true;
      _failed = false;
    });
    var failed = false;
    try {
      await widget.settings.setAllEntries(on);
    } on Object {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failed = failed;
      // A failed save keeps the old value, so the switch never lies.
      if (failed) _on = before;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final on = _on;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const Key('entry-notifications-switch'),
          secondary: const Icon(Icons.notifications_outlined),
          title: Text(l10n.notificationsAllTitle),
          subtitle: Text(l10n.notificationsAllSubtitle),
          value: on ?? true,
          onChanged: on == null || _saving ? null : _set,
        ),
        if (_failed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              l10n.notificationsSaveFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
