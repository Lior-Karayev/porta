import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'connectivity_monitor.dart';

/// Puts the app-wide offline banner above [child] (NFR-14, #155).
///
/// It is used as the `builder` of `MaterialApp.router`, so the banner is
/// above every route, including S-01. The banner takes its own height and the
/// screen below keeps all of the rest: nothing is covered, nothing is
/// disabled, and cached reads and every tap keep working while it shows.
/// Feature screens keep their own offline messages.
///
/// With no [monitor] (Demo Mode has no server) there is no banner.
class OfflineBannerHost extends StatelessWidget {
  /// Creates the host around [child].
  const OfflineBannerHost({
    super.key,
    required this.monitor,
    required this.child,
  });

  /// The connectivity state, or null for no banner.
  final ConnectivityMonitor? monitor;

  /// The router's current page.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final page = child ?? const SizedBox.shrink();
    final source = monitor;
    if (source == null) return page;
    // The tree has the same shape online and offline, so the page keeps its
    // state (typed text, scroll position) when the banner comes and goes.
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) {
        final offline = !source.isOnline;
        return Column(
          children: [
            offline
                ? OfflineBanner(lastOnlineAt: source.lastOnlineAt)
                : const SizedBox.shrink(),
            Expanded(
              // The banner sits in the status-bar area, so the page below
              // must not add the same top inset again.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: offline,
                child: page,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The banner itself: "Offline: last updated hh:mm", or "Offline" when the
/// app never reached the server since it started.
///
/// An icon and text, not colour alone; announced to screen readers when it
/// appears; Hebrew and English with the system text direction (NFR-15,
/// NFR-17). The time is written in 24-hour form, left to right.
class OfflineBanner extends StatelessWidget {
  /// Creates the banner. [lastOnlineAt] is the last successful check.
  const OfflineBanner({super.key, required this.lastOnlineAt});

  /// The time the server was last reached, or null.
  final DateTime? lastOnlineAt;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final time = lastOnlineAt;
    final text = time == null
        ? l10n.offlineBanner
        : l10n.offlineBannerSince(
            MaterialLocalizations.of(context).formatTimeOfDay(
              TimeOfDay.fromDateTime(time),
              alwaysUse24HourFormat: true,
            ),
          );
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      container: true,
      label: text,
      excludeSemantics: true,
      child: Material(
        color: scheme.secondaryContainer,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_off_outlined,
                    size: 20,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
