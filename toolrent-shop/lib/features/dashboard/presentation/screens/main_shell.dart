import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/providers/theme_provider.dart';
import '../../../auth/domain/gate_logic.dart';
import '../../../auth/domain/session.dart';
import '../../../customers/presentation/screens/customers_screen.dart';
import '../../../notifications/presentation/providers/notification_provider.dart';
import '../../../inventory/presentation/screens/tools_screen.dart';
import '../../../rentals/presentation/screens/rentals_screen.dart';
import 'dashboard_screen.dart';
import 'more_screen.dart';

/// Feature + role aware navigation shell.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.session});

  final ShopSession session;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(themeNotifierProvider);
    final session = widget.session;
    // Push registration for this admitted session (permission
    // prompt + FCM token -> shops/{id}/devices). Void provider:
    // never affects rendering, service dedupes repeat calls.
    ref.watch(
      notificationRegistrationProvider((
        uid: session.user.id,
        shopId: session.shop.id,
      )),
    );
    final tabs = visibleTabs(
      role: session.role,
      features: session.shop.features,
    );
    final index = _currentIndex.clamp(0, tabs.length - 1);
    final tab = tabs[index];

    return Scaffold(
      appBar: AppBar(
        title: Text(_title(tab, session)),
        actions: [
          IconButton(
            icon: Icon(switch (themeMode) {
              ThemeMode.light => Icons.light_mode,
              ThemeMode.dark => Icons.dark_mode,
              ThemeMode.system => Icons.brightness_auto,
            }),
            onPressed: () =>
                ref.read(themeNotifierProvider.notifier).toggleTheme(),
            tooltip: 'Toggle theme',
          ),
          PopupMenuButton<String>(
            icon: CircleAvatar(
              backgroundColor: theme.colorScheme.primary,
              child: Text(
                session.user.initials,
                style: const TextStyle(color: Colors.white),
              ),
            ),
            offset: const Offset(0, 50),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'profile',
                enabled: false,
                child: ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(session.user.displayName),
                  subtitle: Text(
                    '${session.user.email}\n${session.role.label}',
                  ),
                  isThreeLine: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: ListTile(
                  leading: Icon(Icons.logout),
                  title: Text('Sign Out'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
            onSelected: (value) {
              if (value == 'logout') _handleLogout();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: KeyedSubtree(key: ValueKey(tab), child: _screen(tab, session)),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: [for (final t in tabs) _destination(t)],
      ),
    );
  }

  String _title(ShopTab tab, ShopSession session) => switch (tab) {
    ShopTab.dashboard => session.shop.displayName,
    ShopTab.tools => 'Tools',
    ShopTab.customers => 'Customers',
    ShopTab.rentals => 'Rentals & Returns',
    ShopTab.more => 'More',
  };

  Widget _screen(ShopTab tab, ShopSession session) => switch (tab) {
    ShopTab.dashboard => DashboardScreen(session: session),
    ShopTab.tools => ToolsScreen(session: session),
    ShopTab.customers => CustomersScreen(session: session),
    ShopTab.rentals => RentalsScreen(session: session),
    ShopTab.more => MoreScreen(session: session),
  };

  NavigationDestination _destination(ShopTab tab) => switch (tab) {
    ShopTab.dashboard => const NavigationDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard),
      label: 'Dashboard',
    ),
    ShopTab.tools => const NavigationDestination(
      icon: Icon(Icons.build_outlined),
      selectedIcon: Icon(Icons.build),
      label: 'Tools',
    ),
    ShopTab.customers => const NavigationDestination(
      icon: Icon(Icons.people_outline),
      selectedIcon: Icon(Icons.people),
      label: 'Customers',
    ),
    ShopTab.rentals => const NavigationDestination(
      icon: Icon(Icons.assignment_outlined),
      selectedIcon: Icon(Icons.assignment),
      label: 'Rentals',
    ),
    ShopTab.more => const NavigationDestination(
      icon: Icon(Icons.more_horiz),
      selectedIcon: Icon(Icons.more_horiz),
      label: 'More',
    ),
  };

  void _handleLogout() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              // Deletes the device doc first (best effort) so
              // this phone stops receiving the shop's pushes.
              await signOutWithDeviceCleanup(
                ref,
                uid: widget.session.user.id,
                shopId: widget.session.shop.id,
              );
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}
