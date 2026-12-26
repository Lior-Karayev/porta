import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/notification_settings.dart';
import '../domain/notification_settings_failure.dart';

/// What is known about the switch.
enum _Known {
  /// The first read is running.
  loading,

  /// The value was confirmed by [NotificationSettings].
  value,

  /// The value could not be read.
  notLoaded,

  /// The user has no approved membership, so there is no switch.
  notAllowed,
}

/// The S-12 switch for all entry notifications (FR-29, P-F05.4 §10).
///
/// While it is off, no entry notification is sent for any permission. Each
/// permission keeps its own "Notify me on entry" value (P-F02), so turning
/// the switch back on restores every permission's own setting.
///
/// The switch never lies: it has a position only when the value was confirmed.
/// In the other states the row says in words what is wrong.
class EntryNotificationsTile extends StatefulWidget {
  /// Creates the switch over [settings].
  const EntryNotificationsTile({super.key, required this.settings});

  /// Where the value is read and saved.
  final NotificationSettings settings;

  @override
  State<EntryNotificationsTile> createState() => _EntryNotificationsTileState();
}

class _EntryNotificationsTileState extends State<EntryNotificationsTile> {
  _Known _known = _Known.loading;

  /// The position of the switch; used only with [_Known.value].
  bool _on = true;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final (known, on) = await _read();
    if (!mounted) return;
    setState(() {
      _known = known;
      _on = on ?? _on;
    });
  }

  /// Reads the value; it is null when it is not known.
  Future<(_Known, bool?)> _read() async {
    try {
      return (_Known.value, await widget.settings.allEntriesOn());
    } on NotificationSettingsNotAllowedFailure {
      return (_Known.notAllowed, null);
    } on Object {
      return (_Known.notLoaded, null);
    }
  }

  void _retry() {
    setState(() => _known = _Known.loading);
    _load();
  }

  Future<void> _set(bool on) async {
    final before = _on;
    setState(() {
      _on = on;
      _saving = true;
      _saveFailed = false;
    });
    var known = _Known.value;
    var stored = on;
    try {
      await widget.settings.setAllEntries(on);
    } on NotificationSettingsNotAllowedFailure {
      known = _Known.notAllowed;
    } on Object {
      // The change may have reached the server although the answer did not
      // come back, so the value is read again. Without an answer the last
      // confirmed value returns (AC-06.57).
      final (again, value) = await _read();
      if (again == _Known.notAllowed) known = again;
      stored = value ?? before;
    }
    if (!mounted) return;
    setState(() {
      _known = known;
      _on = stored;
      _saving = false;
      _saveFailed = stored != on;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_known != _Known.value) {
      return ListTile(
        key: const Key('entry-notifications-no-value'),
        leading: const Icon(Icons.notifications_outlined),
        title: Text(l10n.notificationsAllTitle),
        subtitle: Text(switch (_known) {
          _Known.notLoaded => l10n.notificationsLoadFailed,
          _Known.notAllowed => l10n.notificationsNotAllowed,
          _Known.loading || _Known.value => l10n.notificationsAllSubtitle,
        }),
        trailing: _known == _Known.notLoaded
            ? TextButton(
                key: const Key('entry-notifications-retry'),
                onPressed: _retry,
                child: Text(l10n.retry),
              )
            : null,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const Key('entry-notifications-switch'),
          secondary: const Icon(Icons.notifications_outlined),
          title: Text(l10n.notificationsAllTitle),
          subtitle: Text(l10n.notificationsAllSubtitle),
          value: _on,
          onChanged: _saving ? null : _set,
        ),
        if (_saveFailed)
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
