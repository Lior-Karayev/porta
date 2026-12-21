import 'package:material_ui/material_ui.dart';

import '../../../core/backend/server_status.dart';
import '../../../core/l10n/l10n.dart';

/// The read-only server line of S-12 (INF1-7): "Server: connected ·
/// `<community>`", "Server: connected" or "Server: not reachable".
///
/// It checks once when it appears (and again when [service] changes), shows
/// "Server: checking…" meanwhile, and never shows a URL, a key or an error.
/// The text carries the meaning, so colour is not the only signal (NFR-15);
/// the community name is shown as stored, in the app's text direction.
class ServerStatusTile extends StatefulWidget {
  /// Creates the line for [service].
  const ServerStatusTile({
    required this.service,
    this.timeout = const Duration(seconds: 12),
    super.key,
  });

  /// Checks the connection.
  final ServerStatusService service;

  /// Hard upper bound for the whole check, so the line never stays on
  /// "checking" even if [service] misbehaves (AC-INF1.6).
  final Duration timeout;

  @override
  State<ServerStatusTile> createState() => _ServerStatusTileState();
}

class _ServerStatusTileState extends State<ServerStatusTile> {
  late Future<ServerStatus> _status;

  @override
  void initState() {
    super.initState();
    _status = _check();
  }

  @override
  void didUpdateWidget(ServerStatusTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service) _status = _check();
  }

  Future<ServerStatus> _check() async {
    try {
      return await widget.service.check().timeout(widget.timeout);
    } on Object {
      return const ServerNotReachable();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FutureBuilder<ServerStatus>(
      future: _status,
      builder: (context, snapshot) {
        final status = snapshot.data;
        final (icon, text) = switch (status) {
          null => (Icons.sync, l10n.settingsServerChecking),
          ServerConnected(:final communityName) => (
            Icons.cloud_done_outlined,
            communityName == null
                ? l10n.settingsServerConnected
                : l10n.settingsServerConnectedCommunity(communityName),
          ),
          ServerNotReachable() => (
            Icons.cloud_off_outlined,
            l10n.settingsServerNotReachable,
          ),
        };
        return Semantics(
          container: true,
          liveRegion: true,
          label: text,
          child: ExcludeSemantics(
            child: ListTile(
              key: const ValueKey('server-status'),
              leading: Icon(icon),
              title: Text(text),
            ),
          ),
        );
      },
    );
  }
}
