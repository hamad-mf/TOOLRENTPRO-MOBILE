import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/support_contact.dart';
import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../notifications/presentation/providers/notification_provider.dart';
import '../providers/auth_provider.dart';

/// Full-screen hard block shown to every signed-in shop user
/// while the super admin has maintenance mode ON. Replaces the
/// whole app (no tabs, no data) and disappears automatically
/// when maintenance is turned off — the settings stream drives
/// the gate, no restart needed.
class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open. Please contact us manually.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final email = ref.watch(authStateProvider).value?.email;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.construction_outlined,
                    size: 80,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Under Maintenance',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Maintenance is ongoing. The app is temporarily '
                    'unavailable and will be back shortly. Please '
                    'try again later.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              'Contact Customer Service',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          ListTile(
                            leading: const Icon(Icons.call_outlined),
                            title: const Text(supportPhoneDisplay),
                            subtitle: const Text('Tap to call'),
                            onTap: () => _open(
                              context,
                              Uri.parse('tel:+$supportPhoneDigits'),
                            ),
                          ),
                          ListTile(
                            leading: const Icon(Icons.chat_outlined),
                            title: const Text('WhatsApp'),
                            subtitle: const Text(supportPhoneDisplay),
                            onTap: () => _open(
                              context,
                              Uri.parse('https://wa.me/$supportPhoneDigits'),
                            ),
                          ),
                          ListTile(
                            leading: const Icon(Icons.email_outlined),
                            title: const Text(supportEmailAddress),
                            subtitle: const Text('Tap to email'),
                            onTap: () => _open(
                              context,
                              Uri.parse('mailto:$supportEmailAddress'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (email != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Signed in as $email',
                      style: theme.textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: 'Sign Out',
                    icon: Icons.logout,
                    isFullWidth: true,
                    // Also removes this install's device doc
                    // (best effort) before signing out.
                    onPressed: () => signOutWithDeviceCleanup(ref),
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
