import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Hosts the five main tabs and the bottom navigation bar. Each tab keeps
/// its own navigation state (scroll position etc.) thanks to
/// `StatefulShellRoute.indexedStack`.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(LucideIcons.house),
      selectedIcon: Icon(LucideIcons.house),
      label: 'Home',
    ),
    NavigationDestination(icon: Icon(LucideIcons.compass), label: 'Explore'),
    NavigationDestination(icon: Icon(LucideIcons.map), label: 'My Trips'),
    NavigationDestination(icon: Icon(LucideIcons.wallet), label: 'Expenses'),
    NavigationDestination(icon: Icon(LucideIcons.user), label: 'Profile'),
  ];

  void _onTap(int index) {
    navigationShell.goBranch(
      index,
      // Tapping the current tab again returns to its first screen.
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final onHome = navigationShell.currentIndex == 0;
    return PopScope(
      // Android back from another tab goes to Home before leaving the app.
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onTap(0);
      },
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onTap,
          destinations: _destinations,
        ),
      ),
    );
  }
}
