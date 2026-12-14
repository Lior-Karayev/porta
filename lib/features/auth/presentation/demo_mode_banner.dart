import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../core/l10n/l10n.dart';

/// The visible "Demo Mode" label (AC-14.18).
///
/// It is shown on S-01, S-02 and the sign-up screen only when the demo-only
/// backend is in use (`AppDependencies.isDemoMode`), and is absent
/// otherwise. It is text with an icon, not colour alone, and it has a
/// screen-reader label that explains what Demo Mode means.
class DemoModeBanner extends StatelessWidget {
  /// Creates the label.
  const DemoModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.read<AppDependencies>().isDemoMode) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: l10n.demoModeSemantics,
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: colors.tertiaryContainer,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.science_outlined,
                size: 18,
                color: colors.onTertiaryContainer,
              ),
              const SizedBox(width: 8),
              Text(
                l10n.demoModeLabel,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: colors.onTertiaryContainer),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
