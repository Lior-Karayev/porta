import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/l10n.dart';
import 'session_controller.dart';

/// The landing state of a signed-in user whose membership status is `none`
/// (P-F01.2, AC-14.40): the account exists and joining a community comes
/// later (P-F01.3).
///
/// The router sends such a user here from every other page, so S-02 is never
/// shown to them. The only action is **Sign out**. This is a client-side
/// convenience: the server refuses every resident feature without an approved
/// membership (NFR-04).
class NoCommunityScreen extends StatelessWidget {
  /// Creates the landing state.
  const NoCommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<SessionController>();
    final name = session.session?.user.fullName ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(l10n.noCommunityTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle_outline,
                size: 48,
                color: Theme.of(context).colorScheme.primary,
                semanticLabel: l10n.noCommunityTitle,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.noCommunityBody(name),
                key: const ValueKey('no-community-body'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('no-community-sign-out'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: session.signOut,
                child: Text(l10n.signOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
