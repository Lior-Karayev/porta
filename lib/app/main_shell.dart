import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/l10n.dart';
import 'router.dart';

/// The frame around the main tabs: the current tab's screen ([child]) with a
/// bottom navigation bar (Home · Activity · Settings).
///
/// The selected tab is derived from [location], so the bar is always in sync
/// with the URL, including after a redirect or a browser back button.
class MainShell extends StatelessWidget {
  /// Creates the shell around [child], the screen of the current tab.
  const MainShell({super.key, required this.location, required this.child});

  /// The current matched location, for example `/activity`.
  final String location;

  /// The screen of the selected tab.
  final Widget child;

  /// Route names of the tabs, in display order.
  static const List<String> tabRoutes = [
    AppRoutes.home,
    AppRoutes.activity,
    AppRoutes.settings,
  ];

  static const List<String> _tabPaths = [
    AppRoutes.homePath,
    AppRoutes.activityPath,
    AppRoutes.settingsPath,
  ];

  int get _selectedIndex {
    final index = _tabPaths.indexWhere(location.startsWith);
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => context.goNamed(tabRoutes[index]),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: l10n.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_outlined),
            selectedIcon: const Icon(Icons.history),
            label: l10n.navActivity,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: l10n.navSettings,
          ),
        ],
      ),
    );
  }
}
