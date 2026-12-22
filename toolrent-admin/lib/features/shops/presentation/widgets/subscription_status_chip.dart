import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/feedback/status_badge.dart';
import '../../domain/shop.dart';
import '../../domain/subscription_logic.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _monthNamesShort = [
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

/// "December 2026" for the month containing [date].
String subscriptionMonthLabel(DateTime date) =>
    '${_monthNames[date.month - 1]} ${date.year}';

/// "5 Dec 2026".
String subscriptionDateLabel(DateTime date) =>
    '${date.day} ${_monthNamesShort[date.month - 1]} ${date.year}';

/// Compact subscription status pill.
///
/// Default (detail / subscription screens): Blocked (red) and
/// Overdue (amber, grace period) take precedence, then the current
/// month's Paid (green) / Unpaid (amber), or "Not set" (grey) when
/// no valid due day is configured.
///
/// With [currentMonthOnly] (shop list card) it shows strictly the
/// current month: Paid (green) / Unpaid (amber, red when the shop
/// is in grace/blocked), and nothing at all when not set.
class SubscriptionStatusChip extends StatelessWidget {
  final Shop shop;

  /// Injectable for tests; defaults to now.
  final DateTime? today;
  final bool currentMonthOnly;

  const SubscriptionStatusChip({
    super.key,
    required this.shop,
    this.today,
    this.currentMonthOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final success = isDark ? AppColors.successDark : AppColors.success;
    final warning = isDark ? AppColors.warningDark : AppColors.warning;
    final error = isDark ? AppColors.errorDark : AppColors.error;
    final muted = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.6);

    final now = today ?? DateTime.now();
    final status = subscriptionStatus(
      dueDay: shop.subscriptionDueDay,
      paidMonths: shop.subscriptionPaidMonths,
      today: now,
    );

    if (status.phase == SubscriptionPhase.disabled) {
      if (currentMonthOnly) return const SizedBox.shrink();
      return StatusBadge(
        label: 'Not set',
        color: muted,
        icon: Icons.event_busy_outlined,
      );
    }

    final currentPaid = shop.subscriptionPaidMonths.contains(monthKey(now));

    if (!currentMonthOnly && status.phase == SubscriptionPhase.blocked) {
      return StatusBadge(label: 'Blocked', color: error, icon: Icons.block);
    }
    if (!currentMonthOnly &&
        status.phase == SubscriptionPhase.bannerOverdueGrace) {
      return StatusBadge(
        label: 'Overdue',
        color: warning,
        icon: Icons.warning_amber_outlined,
      );
    }
    if (currentPaid) {
      return StatusBadge(
        label: 'Paid',
        color: success,
        icon: Icons.check_circle,
      );
    }
    final urgent =
        status.phase == SubscriptionPhase.blocked ||
        status.phase == SubscriptionPhase.bannerOverdueGrace;
    return StatusBadge(
      label: 'Unpaid',
      color: urgent ? error : warning,
      icon: Icons.schedule_outlined,
    );
  }
}
