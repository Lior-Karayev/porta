import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/l10n.dart';
import '../../auth/presentation/session_controller.dart';

/// S-12 Settings.
///
/// Sprint 01 slice of P-F01: it shows who is signed in and offers **Sign
/// out**. After sign-out the router's redirect shows S-01, and going Back
/// cannot reach a protected screen (AC-14.7). Other settings (notifications,
/// P-F05) arrive with their features.
class SettingsScreen extends StatelessWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<SessionController>();
    final user = session.session?.user;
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
