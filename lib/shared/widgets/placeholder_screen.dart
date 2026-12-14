import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';

/// A simple screen that stands in for a screen not built yet.
///
/// It shows [title] in the app bar and a "coming soon" message, so the
/// navigation can be built and tested before the real screens exist. When a
/// feature task builds the real screen, it replaces the placeholder in
/// `lib/app/router.dart`.
class PlaceholderScreen extends StatelessWidget {
  /// Creates a placeholder titled [title].
  const PlaceholderScreen({super.key, required this.title});

  /// The localised screen title.
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.l10n.comingSoon,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }
}
