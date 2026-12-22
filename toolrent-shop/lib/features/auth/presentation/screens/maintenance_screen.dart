import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../notifications/presentation/providers/notification_provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/support_contact_card.dart';

/// Full-screen hard block shown to every signed-in shop user
/// while the super admin has maintenance mode ON. Replaces the
/// whole app (no tabs, no data) and disappears automatically
/// when maintenance is turned off — the settings stream drives
/// the gate, no restart needed.
class MaintenanceScreen extends ConsumerStatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> {
  @override
  void initState() {
    super.initState();
    // Hard block: pop any detail screen pushed over the shell
    // so it cannot stay visible (and usable) above this screen
    // when maintenance flips live. Same as PaymentDueScreen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
                  const SupportContactCard(),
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
