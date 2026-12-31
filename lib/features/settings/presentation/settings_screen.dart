import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../activity/presentation/entry_notifications_tile.dart';
import '../../activity/presentation/entry_push_phone_tile.dart';
import '../../auth/presentation/session_controller.dart';
import 'server_status_tile.dart';

/// S-12 Settings.
///
/// Sprint 01 slice of P-F01: it shows who is signed in and offers **Sign
/// out**. After sign-out the router's redirect shows S-01, and going Back
/// cannot reach a protected screen (AC-14.7). When the app is built with
/// P-F05, it also shows the switch for all entry notifications (FR-29).
/// With the Supabase backend it shows one read-only server line (INF1-7).
class SettingsScreen extends StatelessWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<SessionController>();
    final user = session.session?.user;
    final dependencies = context.read<AppDependencies>();
    final notificationSettings = dependencies.notificationSettings;
    final entryPushConsent = dependencies.entryPushConsent;
    final serverStatus = dependencies.serverStatus;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          if (user != null)
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(l10n.settingsSignedInAs(user.fullName)),
              subtitle: Text(user.email, textDirection: TextDirection.ltr),
            ),
          // INF1-7: a neutral line for a signed-in user whenever the Supabase
          // backend is active; the local backend has no server to report.
          if (user != null && serverStatus != null)
            ServerStatusTile(
              key: ValueKey('server-status-${user.id}'),
              service: serverStatus,
            ),
          if (user != null && notificationSettings != null)
            EntryNotificationsTile(
              key: ValueKey('entry-notifications-${user.id}'),
              settings: notificationSettings,
            ),
          // P-F05.3: this phone's own part, in a build with push.
          if (user != null && entryPushConsent != null)
            EntryPushPhoneTile(
              key: ValueKey('entry-push-phone-${user.id}'),
              consent: entryPushConsent,
            ),
          // S-08 (P-F01.3): the server checks every decision again.
          if (dependencies.membershipRepository != null &&
              session.isApprovedAdmin)
            ListTile(
              key: const ValueKey('settings-community-admin'),
              leading: const Icon(Icons.group_add_outlined),
              title: Text(l10n.adminTitle),
              onTap: () => context.pushNamed(AppRoutes.admin),
            ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(l10n.signOut),
            onTap: () => context.read<SessionController>().signOut(),
          ),
        ],
      ),
    );
  }
}
