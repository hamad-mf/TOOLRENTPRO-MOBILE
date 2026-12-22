import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../notifications/presentation/providers/notification_provider.dart';
import '../providers/auth_provider.dart';

/// Shown when a signed-in account cannot enter the Shop app:
/// no profile, deactivated, super admin, unassigned, or the
/// shop is suspended/missing.
class AccessDeniedScreen extends ConsumerWidget {
  const AccessDeniedScreen({super.key, required this.reason});

  final String reason;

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
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 72,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Access Denied',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    reason,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (email != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Signed in as $email',
                      style: theme.textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 32),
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
