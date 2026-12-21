import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/widgets/feedback/error_snackbar.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../../shops/presentation/providers/shops_provider.dart';
import '../../domain/app_user.dart';
import '../providers/users_provider.dart';
import 'user_form_screen.dart';

/// User detail / inspect screen.
class UserDetailScreen extends ConsumerWidget {
  final String userId;

  const UserDetailScreen({super.key, required this.userId});

  String _formatDate(DateTime? date) {
    if (date == null) return 'Never';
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
    AppUser user,
  ) async {
    if (user.active &&
        ref.read(usersProvider.notifier).isLastActiveSuperAdmin(user)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This is the last active Super Admin — add another one first.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: user.active ? 'Deactivate user?' : 'Activate user?',
      message: user.active
          ? '"${user.displayName}" will not be able to sign in until '
                'activated again.'
          : '"${user.displayName}" will be able to sign in again.',
      confirmLabel: user.active ? 'Deactivate' : 'Activate',
      destructive: user.active,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(usersProvider.notifier).setActive(user.id, !user.active);
    } catch (e) {
      if (!context.mounted) return;
      showErrorSnackBar(context, e);
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(user.active ? 'User deactivated' : 'User activated'),
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    if (ref.read(usersProvider.notifier).isLastActiveSuperAdmin(user)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This is the last active Super Admin — add another one first.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete user?',
      message:
          '"${user.displayName}" (${user.email}) will be removed. '
          'This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(usersProvider.notifier).deleteUser(user.id);
    } catch (e) {
      if (!context.mounted) return;
      showErrorSnackBar(context, e);
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('User deleted')));
    Navigator.pop(context);
  }

  Widget _infoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final theme = Theme.of(context);
    return Padding(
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
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final users = ref.watch(usersProvider);
    final shops = ref.watch(shopsProvider);

    AppUser? user;
    for (final item in users) {
      if (item.id == userId) user = item;
    }

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('User')),
        body: const EmptyState(
          icon: Icons.person_off_outlined,
          title: 'User not found',
          message: 'This user may have been deleted.',
        ),
      );
    }
    final currentUser = user;

    String? shopName;
    for (final shop in shops) {
      if (shop.id == currentUser.shopId) shopName = shop.name;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit user',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => UserFormScreen(user: currentUser),
                ),
              );
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'toggle') {
                _toggleActive(context, ref, currentUser);
              } else if (value == 'delete') {
                _delete(context, ref, currentUser);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'toggle',
                child: ListTile(
                  leading: Icon(
                    currentUser.active
                        ? Icons.block
                        : Icons.check_circle_outline,
                  ),
                  title: Text(currentUser.active ? 'Deactivate' : 'Activate'),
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
                    child: Text(
                      currentUser.initials,
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    currentUser.displayName,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    currentUser.email,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      StatusBadge(
                        label: currentUser.active ? 'Active' : 'Inactive',
                        color: currentUser.active
                            ? (isDark
                                  ? AppColors.successDark
                                  : AppColors.success)
                            : (isDark ? AppColors.errorDark : AppColors.error),
                        icon: currentUser.active
                            ? Icons.check_circle
                            : Icons.block,
                      ),
                      StatusBadge(
                        label: currentUser.role.label,
                        color: theme.colorScheme.primary,
                      ),
                      StatusBadge(
                        label: shopName ?? 'Global',
                        color: isDark ? AppColors.infoDark : AppColors.info,
                        icon: currentUser.isSuperAdmin
                            ? Icons.public
                            : Icons.store_outlined,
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
                  Text('Details', style: theme.textTheme.titleMedium),
                  _infoRow(
                    context,
                    Icons.admin_panel_settings_outlined,
                    'Role',
                    currentUser.role.label,
                  ),
                  _infoRow(
                    context,
                    Icons.store_outlined,
                    'Shop',
                    shopName ?? 'Global (all shops)',
                  ),
                  _infoRow(
                    context,
                    Icons.login,
                    'Last login',
                    _formatDate(currentUser.lastLogin),
                  ),
                  _infoRow(
                    context,
                    Icons.receipt_long_outlined,
                    'Rentals processed',
                    '${currentUser.processedRentalsCount}',
                  ),
                  _infoRow(
                    context,
                    Icons.calendar_today_outlined,
                    'Created',
                    _formatDate(currentUser.createdAt),
                  ),
                  _infoRow(
                    context,
                    Icons.update,
                    'Last updated',
                    _formatDate(currentUser.updatedAt),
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
