import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/providers/theme_provider.dart';
import '../../../auth/domain/gate_logic.dart';
import '../../../auth/domain/session.dart';
import '../../../auth/domain/shop.dart';
import '../../../inventory/presentation/screens/categories_screen.dart';
import '../../../reports/presentation/screens/reports_screen.dart';
import '../../../shop/presentation/screens/my_shop_screen.dart';
import '../../../staff/presentation/screens/staff_screen.dart';

/// More tab: staff (owner), categories, reports (owner/manager),
/// my shop, theme.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key, required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeNotifierProvider);
    final shop = session.shop;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: CircleAvatar(child: Text(session.user.initials)),
            title: Text(session.user.displayName),
            subtitle: Text(
              '${session.user.email}\n${session.role.label} • '
              '${shop.displayName}',
            ),
            isThreeLine: true,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              if (canManageStaff(session.role)) ...[
                ListTile(
                  leading: const Icon(Icons.group_outlined),
                  title: const Text('Staff'),
                  subtitle: const Text(
                    'Add, edit, disable or delete staff logins',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StaffScreen(session: session),
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
              if (shop.hasFeature(ShopFeature.categories)) ...[
                ListTile(
                  leading: const Icon(Icons.category_outlined),
                  title: const Text('Categories'),
                  subtitle: const Text('Organize tools into categories'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CategoriesScreen(session: session),
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
              if (canViewReports(session.role, shop.features)) ...[
                ListTile(
                  leading: const Icon(Icons.bar_chart_outlined),
                  title: const Text('Reports'),
                  subtitle: const Text(
                    'Revenue, utilization, overdue & pending',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ReportsScreen(session: session),
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: const Text('My Shop'),
                subtitle: Text(
                  'Users ${shop.currentUsersCount}/${shop.maxUsers} • '
                  'Tools ${shop.currentToolsCount}/${shop.maxTools}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => MyShopScreen(session: session),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ListTile(
                leading: Icon(Icons.brightness_6_outlined),
                title: Text('Theme'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode),
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode),
                      label: Text('Dark'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto),
                      label: Text('System'),
                    ),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (selection) => ref
                      .read(themeNotifierProvider.notifier)
                      .setThemeMode(selection.first),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
