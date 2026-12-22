import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../notifications/presentation/providers/notification_provider.dart';
import '../../domain/subscription_logic.dart';
import '../widgets/support_contact_card.dart';

/// Full-screen hard block shown to every signed-in user of a
/// shop whose subscription payment is past its grace window
/// (see subscription_logic.dart). Replaces the whole app (no
/// tabs, no data), like the maintenance screen. It disappears
/// automatically when the Super Admin marks the month paid —
/// the live shop stream re-runs the gate, no restart or
/// re-login needed.
class PaymentDueScreen extends ConsumerStatefulWidget {
  const PaymentDueScreen({super.key, this.status, this.email});

  /// The blocked subscription status, for the due-date line.
  final SubscriptionStatus? status;

  /// Signed-in user's email, shown so they can quote it to
  /// customer service. Hidden when null/empty.
  final String? email;

  @override
  ConsumerState<PaymentDueScreen> createState() => _PaymentDueScreenState();
}

class _PaymentDueScreenState extends ConsumerState<PaymentDueScreen> {
  @override
  void initState() {
    super.initState();
    // Hard block: if this flipped live while a detail screen
    // was pushed over the shell, that route would otherwise
    // stay visible (and usable) above this screen. Pop back
    // to the root route, where this screen lives.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dueDate = widget.status?.dueDate;
    final signedInEmail = widget.email?.trim();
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
                    Icons.payment_outlined,
                    size: 80,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Payment Due',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Your subscription payment is pending, so '
                    'access to the app is temporarily blocked. '
                    'Please make the payment to restore access. '
                    'Once the payment is confirmed, the app will '
                    'open automatically.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (dueDate != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Payment was due on '
                      '${formatSubscriptionDate(dueDate)}.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 24),
                  const SupportContactCard(),
                  if (signedInEmail != null && signedInEmail.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Signed in as $signedInEmail',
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
