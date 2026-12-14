import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../core/l10n/l10n.dart';
import 'session_controller.dart';

/// S-01 Sign in (placeholder).
///
/// The authentication task (LIO-8) replaces the body with the real sign-in,
/// sign-up and join-community flow. Until then, debug builds show
/// a button that marks the session as signed in, so the rest of the app can
/// be used. Profile and release builds never show that button.
class SignInScreen extends StatelessWidget {
  /// Creates the sign-in screen.
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final showBypass = context
        .read<AppDependencies>()
        .config
        .debugShortcutsEnabled;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.signInTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.signInPlaceholderBody,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              if (showBypass) ...[
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: () =>
                      context.read<SessionController>().markSignedIn(),
                  child: Text(l10n.signInDebugBypass),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
