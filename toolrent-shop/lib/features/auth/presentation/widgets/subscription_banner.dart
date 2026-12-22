import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/subscription_logic.dart';

/// Non-dismissible subscription warning shown at the top of the
/// dashboard during the banner window (due − 5 … due) and the
/// grace window (due + 1 … due + 3). No amount is shown — the
/// shop app does not know the subscription price; payment is
/// arranged with customer service. Renders nothing for other
/// phases, so callers can include it unconditionally.
class SubscriptionBanner extends StatelessWidget {
  const SubscriptionBanner({super.key, required this.status});

  final SubscriptionStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final String message;
    final Color background;
    final Color foreground;
    final Color accent;
    switch (status.phase) {
      case SubscriptionPhase.bannerDue:
        message =
            'Subscription payment due on '
            '${formatSubscriptionDate(status.dueDate)}. '
            'Please make the payment to avoid interruption.';
        accent = dark ? AppColors.warningDark : AppColors.warning;
        background = accent.withValues(alpha: dark ? 0.18 : 0.15);
        foreground = theme.colorScheme.onSurface;
      case SubscriptionPhase.bannerOverdueGrace:
        message =
            'Subscription payment overdue. App will be blocked '
            'from ${formatSubscriptionDate(status.blockDate)} '
            'if payment is not made.';
        accent = theme.colorScheme.error;
        background = theme.colorScheme.errorContainer;
        foreground = theme.colorScheme.onErrorContainer;
      case SubscriptionPhase.disabled:
      case SubscriptionPhase.ok:
      case SubscriptionPhase.blocked:
        return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_outlined, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
