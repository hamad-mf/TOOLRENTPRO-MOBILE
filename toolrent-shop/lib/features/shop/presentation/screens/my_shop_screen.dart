import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../auth/domain/session.dart';
import '../../../auth/domain/shop.dart';
import '../../../customers/domain/customer_logic.dart' show formatIndianPhone;
import '../../../auth/presentation/providers/auth_provider.dart';

/// App version shown in My Shop. Keep in sync with pubspec version.
const shopAppVersion = '1.0.0';

/// My Shop (all roles, read-only): identity, usage vs limits,
/// enabled features, your profile, support contact. Limits and
/// features are controlled by the platform owner from the Admin app.
class MyShopScreen extends ConsumerWidget {
  const MyShopScreen({super.key, required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Live shop doc so usage/features move without re-login.
    final shop = ref.watch(currentShopProvider).value ?? session.shop;
    final settings =
        ref.watch(platformSettingsProvider).value ?? session.settings;
    final isOwner = session.isShopAdmin;

    return Scaffold(
      appBar: AppBar(title: const Text('My Shop')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.storefront_outlined),
              ),
              title: Text(
                shop.displayName,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                [
                  if (shop.name.trim().isNotEmpty &&
                      shop.name.trim() != shop.displayName)
                    shop.name.trim(),
                  if (shop.slug.trim().isNotEmpty) shop.slug.trim(),
                  shop.active ? 'Active' : 'Suspended',
                ].join(' • '),
              ),
            ),
          ),
          if (settings.maintenanceMode) ...[
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.errorContainer,
              child: const ListTile(
                leading: Icon(Icons.construction_outlined),
                title: Text('Maintenance mode is ON'),
                subtitle: Text(
                  'The platform is under maintenance. '
                  'Some actions may be unavailable.',
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          _card(
            context,
            title: 'Shop contact',
            children: [
              if (shop.hasPhone)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(formatIndianPhone(shop.phone)),
                  subtitle: const Text('Shown on customer invoices'),
                  trailing: const Icon(Icons.call_outlined),
                  onTap: () => _call(context, shop.phone),
                )
              else
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.phone_missed_outlined),
                  title: Text('No mobile number added'),
                  subtitle: Text(
                    'Ask the platform owner to add the shop '
                    'mobile — it appears on invoices.',
                  ),
                ),
              if (shop.email.trim().isNotEmpty) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.mail_outline),
                  title: Text(shop.email.trim()),
                  trailing: const Icon(Icons.open_in_new_outlined),
                  onTap: () => _mail(context, shop.email.trim()),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _card(
            context,
            title: 'Usage & limits',
            children: [
              _usage(
                context,
                icon: Icons.group_outlined,
                label: 'Users',
                current: shop.currentUsersCount,
                max: shop.maxUsers,
              ),
              const SizedBox(height: 16),
              _usage(
                context,
                icon: Icons.build_outlined,
                label: 'Tools',
                current: shop.currentToolsCount,
                max: shop.maxTools,
              ),
              const SizedBox(height: 12),
              Text(
                'Contact support to increase limits.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _card(
            context,
            title: 'Features',
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final feature in ShopFeature.values)
                    Chip(
                      avatar: Icon(
                        shop.hasFeature(feature)
                            ? Icons.check_circle_outline
                            : Icons.cancel_outlined,
                        size: 18,
                      ),
                      label: Text(feature.label),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Features are enabled by the platform owner. '
                'Contact support to change them.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _card(
            context,
            title: 'Your account',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text(session.user.initials)),
                title: Text(session.user.displayName),
                subtitle: Text(
                  '${session.user.email}\n${session.role.label}'
                  '${isOwner ? ' (owner)' : ''}',
                ),
                isThreeLine: true,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _card(
            context,
            title: 'Support',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.mail_outline),
                title: Text(settings.supportEmail),
                subtitle: Text('${settings.platformName} support'),
                trailing: const Icon(Icons.open_in_new_outlined),
                onTap: () => _mail(context, settings.supportEmail),
              ),
              const Divider(height: 1),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline),
                title: Text('App version'),
                trailing: Text(shopAppVersion),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _usage(
    BuildContext context, {
    required IconData icon,
    required String label,
    required int current,
    required int max,
  }) {
    final theme = Theme.of(context);
    final full = max > 0 && current >= max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
            Text(
              '$current of $max',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: full ? theme.colorScheme.error : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: max <= 0 ? 0 : (current / max).clamp(0, 1),
          color: full ? theme.colorScheme.error : null,
        ),
        if (full) ...[
          const SizedBox(height: 4),
          Text(
            '$label limit reached.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _call(BuildContext context, String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final ok = await launchUrl(Uri.parse('tel:$digits'));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Shop mobile: $phone')));
    }
  }

  Future<void> _mail(BuildContext context, String email) async {
    final ok = await launchUrl(Uri.parse('mailto:$email'));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Support email: $email')));
    }
  }
}
