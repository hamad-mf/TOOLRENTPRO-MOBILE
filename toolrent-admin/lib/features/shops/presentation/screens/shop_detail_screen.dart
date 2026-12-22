import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/feedback/error_snackbar.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../domain/shop.dart';
import '../../domain/shop_contact.dart';
import '../../domain/subscription_logic.dart';
import '../providers/shops_provider.dart';
import '../widgets/subscription_status_chip.dart';
import 'shop_form_screen.dart';
import 'subscription_screen.dart';

/// Shop detail / inspect screen.
class ShopDetailScreen extends ConsumerWidget {
  final String shopId;

  const ShopDetailScreen({super.key, required this.shopId});

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    Shop shop,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: shop.active ? 'Suspend shop?' : 'Activate shop?',
      message: shop.active
          ? '"${shop.name}" users will not be able to sign in until '
                'the shop is activated again.'
          : '"${shop.name}" users will be able to sign in again.',
      confirmLabel: shop.active ? 'Suspend' : 'Activate',
      destructive: shop.active,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(shopsProvider.notifier).setActive(shop.id, !shop.active);
    } catch (e) {
      if (!context.mounted) return;
      showErrorSnackBar(context, e);
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(shop.active ? 'Shop suspended' : 'Shop activated'),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Shop shop) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete shop?',
      message:
          '"${shop.name}" and its platform access will be removed. '
          'This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(shopsProvider.notifier).deleteShop(shop.id);
    } catch (e) {
      if (!context.mounted) return;
      showErrorSnackBar(context, e);
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Shop deleted')));
    Navigator.pop(context);
  }

  Widget _infoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              Icon(
                Icons.copy_outlined,
                size: 16,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label copied')));
  }

  Widget _usageBar(BuildContext context, String label, int current, int max) {
    final theme = Theme.of(context);
    final fraction = max == 0 ? 0.0 : (current / max).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                '$current / $max',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: fraction,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            color: fraction >= 0.9
                ? theme.colorScheme.error
                : theme.colorScheme.primary,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final shops = ref.watch(shopsProvider);
    Shop? shop;
    for (final item in shops) {
      if (item.id == shopId) shop = item;
    }

    if (shop == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Shop')),
        body: const EmptyState(
          icon: Icons.store_outlined,
          title: 'Shop not found',
          message: 'This shop may have been deleted.',
        ),
      );
    }
    final currentShop = shop;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit shop',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ShopFormScreen(shop: currentShop),
                ),
              );
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'toggle') {
                _toggleActive(context, ref, currentShop);
              } else if (value == 'delete') {
                _delete(context, ref, currentShop);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'toggle',
                child: ListTile(
                  leading: Icon(
                    currentShop.active
                        ? Icons.block
                        : Icons.check_circle_outline,
                  ),
                  title: Text(currentShop.active ? 'Suspend' : 'Activate'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    'Delete',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: theme.colorScheme.primary.withValues(
                      alpha: 0.12,
                    ),
                    child: Icon(
                      Icons.store,
                      size: 36,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    currentShop.name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    currentShop.slug,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'monospace',
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      StatusBadge(
                        label: currentShop.active ? 'Active' : 'Suspended',
                        color: currentShop.active
                            ? (isDark
                                  ? AppColors.successDark
                                  : AppColors.success)
                            : (isDark ? AppColors.errorDark : AppColors.error),
                        icon: currentShop.active
                            ? Icons.check_circle
                            : Icons.block,
                      ),
                      if (!currentShop.hasPhone)
                        StatusBadge(
                          label: 'No mobile',
                          color: isDark
                              ? AppColors.warningDark
                              : AppColors.warning,
                          icon: Icons.phone_missed_outlined,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Usage', style: theme.textTheme.titleMedium),
                  _usageBar(
                    context,
                    'Users',
                    currentShop.currentUsersCount,
                    currentShop.maxUsers,
                  ),
                  _usageBar(
                    context,
                    'Tools',
                    currentShop.currentToolsCount,
                    currentShop.maxTools,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SubscriptionScreen(shopId: currentShop.id),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.calendar_month_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Subscription',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isValidSubscriptionDueDay(
                                  currentShop.subscriptionDueDay,
                                )
                                ? 'Due day '
                                      '${currentShop.subscriptionDueDay} '
                                      'every month'
                                : 'Not set — tap to set a due day and '
                                      'track paid months',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SubscriptionStatusChip(shop: currentShop),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Details', style: theme.textTheme.titleMedium),
                  if (currentShop.hasPhone)
                    _infoRow(
                      context,
                      Icons.phone_outlined,
                      'Mobile',
                      formatIndianPhone(currentShop.phone),
                      onTap: () => _copy(
                        context,
                        'Mobile number',
                        formatIndianPhone(currentShop.phone),
                      ),
                    )
                  else
                    _infoRow(
                      context,
                      Icons.phone_missed_outlined,
                      'Mobile',
                      'Not added yet — edit shop to add',
                    ),
                  if (currentShop.email.trim().isNotEmpty)
                    _infoRow(
                      context,
                      Icons.mail_outline,
                      'Email',
                      currentShop.email.trim(),
                      onTap: () =>
                          _copy(context, 'Email', currentShop.email.trim()),
                    ),
                  _infoRow(
                    context,
                    Icons.badge_outlined,
                    'System name',
                    currentShop.systemName,
                  ),
                  _infoRow(
                    context,
                    Icons.calendar_today_outlined,
                    'Created',
                    _formatDate(currentShop.createdAt),
                  ),
                  _infoRow(
                    context,
                    Icons.update,
                    'Last updated',
                    _formatDate(currentShop.updatedAt),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Features', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  if (currentShop.features.isEmpty)
                    Text(
                      'No features enabled.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: currentShop.features
                          .map(
                            (feature) => Chip(
                              avatar: const Icon(Icons.check, size: 16),
                              label: Text(feature.label),
                            ),
                          )
                          .toList(),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
