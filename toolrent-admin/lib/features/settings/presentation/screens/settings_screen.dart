import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../../admin_key/presentation/providers/admin_key_provider.dart';
import '../../data/settings_repository.dart';
import '../providers/settings_provider.dart';
import 'maintenance_mode_screen.dart';
import 'platform_identity_screen.dart';
import 'send_notifications_screen.dart';
import 'service_account_key_screen.dart';
import 'version_management_screen.dart';

/// Settings menu. Each item pushes its own screen with its own
/// save/actions, so sections can never overwrite each other.
/// Status chips summarize the current stored state.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings =
        ref.watch(platformSettingsProvider).value ?? PlatformSettings.defaults;
    final keyState = ref.watch(adminKeyProvider);
    final key = keyState.value;

    void push(Widget screen) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => screen));
    }

    final platformName = settings.platformName.trim();
    final version = settings.shopAppVersion.trim();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _SettingsMenuItem(
          icon: Icons.business_outlined,
          title: 'Platform Identity',
          subtitle: 'Platform name and support email',
          chipLabel: platformName.isEmpty ? 'Not set' : platformName,
          chipColor: theme.colorScheme.primary,
          onTap: () => push(const PlatformIdentityScreen()),
        ),
        const SizedBox(height: 12),
        _SettingsMenuItem(
          icon: Icons.system_update_outlined,
          title: 'Version Management',
          subtitle: 'Force-update version for the Shop app',
          chipLabel: version.isEmpty ? 'Not set' : version,
          chipColor: version.isEmpty
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.primary,
          onTap: () => push(const VersionManagementScreen()),
        ),
        const SizedBox(height: 12),
        _SettingsMenuItem(
          icon: Icons.construction_outlined,
          title: 'Maintenance Mode',
          subtitle: 'Hard-block the Shop app for all shop users',
          chipLabel: settings.maintenanceMode ? 'ON' : 'OFF',
          chipColor: settings.maintenanceMode
              ? theme.colorScheme.error
              : Colors.green,
          onTap: () => push(const MaintenanceModeScreen()),
        ),
        const SizedBox(height: 12),
        _SettingsMenuItem(
          icon: Icons.key_outlined,
          title: 'Service Account Key',
          subtitle: 'User-management key stored on this device',
          chipLabel: keyState.isLoading && key == null
              ? 'Checking…'
              : key?.clientEmail ?? 'Not imported',
          chipColor: key == null
              ? theme.colorScheme.onSurfaceVariant
              : Colors.green,
          onTap: () => push(const ServiceAccountKeyScreen()),
        ),
        const SizedBox(height: 12),
        _SettingsMenuItem(
          icon: Icons.notifications_outlined,
          title: 'Send Notifications',
          subtitle: 'Push notification to shop devices',
          chipLabel: 'Push',
          chipColor: theme.colorScheme.primary,
          onTap: () => push(const SendNotificationsScreen()),
        ),
      ],
    );
  }
}

class _SettingsMenuItem extends StatelessWidget {
  const _SettingsMenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.chipLabel,
    required this.chipColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String chipLabel;
  final Color chipColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
        ),
        title: Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(subtitle),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: StatusBadge(label: chipLabel, color: chipColor),
              ),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
