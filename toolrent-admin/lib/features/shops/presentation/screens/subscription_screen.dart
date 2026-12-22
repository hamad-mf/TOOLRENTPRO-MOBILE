import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/buttons/secondary_button.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../../shared/widgets/feedback/error_snackbar.dart';
import '../../domain/shop.dart';
import '../../domain/subscription_logic.dart';
import '../providers/shops_provider.dart';
import '../widgets/subscription_status_chip.dart';

/// Admin subscription setup for one shop: due day, current-month
/// paid/unpaid, and the last 6 months' history. Reads the live
/// shop from [shopsProvider], so toggles reflect as soon as they
/// save (and if the shop changes elsewhere).
class SubscriptionScreen extends ConsumerStatefulWidget {
  final String shopId;

  /// Injectable for tests; defaults to now.
  final DateTime? today;

  const SubscriptionScreen({super.key, required this.shopId, this.today});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  /// Due-day selection being edited. [_hasSelection] distinguishes
  /// "user picked Disabled (null)" from "not touched yet — follow
  /// the saved value".
  int? _selectedDueDay;
  bool _hasSelection = false;
  bool _savingDueDay = false;
  String? _togglingMonthKey;

  DateTime get _today => widget.today ?? DateTime.now();

  Future<void> _saveDueDay(Shop shop, int? dueDay) async {
    if (_savingDueDay) return;
    setState(() => _savingDueDay = true);
    try {
      await ref
          .read(shopsProvider.notifier)
          .updateSubscription(shop.id, dueDay: dueDay);
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingDueDay = false);
      showErrorSnackBar(context, e);
      return;
    }
    if (!mounted) return;
    setState(() => _savingDueDay = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          dueDay == null
              ? 'Subscription disabled'
              : 'Subscription due day saved: $dueDay',
        ),
      ),
    );
  }

  Future<void> _toggleMonth(Shop shop, DateTime month, bool paid) async {
    final key = monthKey(month);
    if (_togglingMonthKey != null) return;
    setState(() => _togglingMonthKey = key);
    final paidMonths = shop.subscriptionPaidMonths.toSet();
    if (paid) {
      paidMonths.add(key);
    } else {
      paidMonths.remove(key);
    }
    try {
      await ref
          .read(shopsProvider.notifier)
          .updateSubscription(shop.id, paidMonths: paidMonths.toList()..sort());
    } catch (e) {
      if (!mounted) return;
      setState(() => _togglingMonthKey = null);
      showErrorSnackBar(context, e);
      return;
    }
    if (!mounted) return;
    setState(() => _togglingMonthKey = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${subscriptionMonthLabel(month)} marked ${paid ? 'paid' : 'unpaid'}',
        ),
      ),
    );
  }

  String _phaseExplanation(Shop shop, SubscriptionStatus status) {
    switch (status.phase) {
      case SubscriptionPhase.disabled:
        return shop.subscriptionDueDay == null
            ? 'Subscription is not set up. Pick a due day below to '
                  'start reminder banners and blocking for this shop.'
            : 'The saved due day (${shop.subscriptionDueDay}) is '
                  'invalid, so the subscription is treated as '
                  'disabled. Pick a due day below to fix it.';
      case SubscriptionPhase.ok:
        final currentPaid = shop.subscriptionPaidMonths.contains(
          monthKey(_today),
        );
        if (currentPaid) {
          return '${subscriptionMonthLabel(_today)} is paid. '
              'No banner or block for this shop.';
        }
        return 'Unpaid, but the reminder banner only starts on '
            '${subscriptionDateLabel(status.bannerStartDate!)}.';
      case SubscriptionPhase.bannerDue:
        return 'Reminder banner is showing in the shop app. '
            'Due ${subscriptionDateLabel(status.dueDate!)}; blocked '
            'from ${subscriptionDateLabel(status.blockDate!)} if '
            'still unpaid.';
      case SubscriptionPhase.bannerOverdueGrace:
        return 'Overdue — reminder banner is showing. Blocked from '
            '${subscriptionDateLabel(status.blockDate!)} if '
            '${_monthLabelForKey(status.monthKey!)} stays unpaid.';
      case SubscriptionPhase.blocked:
        return 'Blocked since '
            '${subscriptionDateLabel(status.blockDate!)}. Mark '
            '${_monthLabelForKey(status.monthKey!)} paid below to '
            'unblock this shop.';
    }
  }

  String _monthLabelForKey(String key) {
    final parts = key.split('-');
    return subscriptionMonthLabel(
      DateTime(int.parse(parts[0]), int.parse(parts[1])),
    );
  }

  Widget _sectionCard({
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _previewRow(IconData icon, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final shops = ref.watch(shopsProvider);
    Shop? shop;
    for (final item in shops) {
      if (item.id == widget.shopId) shop = item;
    }

    if (shop == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Subscription')),
        body: const EmptyState(
          icon: Icons.store_outlined,
          title: 'Shop not found',
          message: 'This shop may have been deleted.',
        ),
      );
    }
    final currentShop = shop;
    final today = _today;
    final status = subscriptionStatus(
      dueDay: currentShop.subscriptionDueDay,
      paidMonths: currentShop.subscriptionPaidMonths,
      today: today,
    );
    final effectiveDueDay = _hasSelection
        ? _selectedDueDay
        : currentShop.subscriptionDueDay;
    final dueDayDirty = effectiveDueDay != currentShop.subscriptionDueDay;
    final currentPaid = currentShop.subscriptionPaidMonths.contains(
      monthKey(today),
    );
    final paidColor = isDark ? AppColors.successDark : AppColors.success;
    final unpaidColor = isDark ? AppColors.warningDark : AppColors.warning;

    return Scaffold(
      appBar: AppBar(title: const Text('Subscription')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          currentShop.name,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SubscriptionStatusChip(shop: currentShop, today: today),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(_phaseExplanation(currentShop, status)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _sectionCard(
            title: 'Due day',
            subtitle:
                'Day of the month payment is due. Months with fewer '
                'days use their last day (e.g. day 31 in February). '
                'Disabled means no banners and no blocking.',
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const ValueKey('subscription-due-disabled'),
                    label: const Text('Disabled'),
                    selected: effectiveDueDay == null,
                    onSelected: (_) => setState(() {
                      _selectedDueDay = null;
                      _hasSelection = true;
                    }),
                  ),
                  for (var day = 1; day <= 31; day++)
                    ChoiceChip(
                      key: ValueKey('subscription-due-$day'),
                      label: Text('$day'),
                      selected: effectiveDueDay == day,
                      onSelected: (_) => setState(() {
                        _selectedDueDay = day;
                        _hasSelection = true;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                key: const ValueKey('subscription-save-due-day'),
                label: 'Save due day',
                icon: Icons.check,
                isFullWidth: true,
                isLoading: _savingDueDay,
                onPressed: dueDayDirty && !_savingDueDay
                    ? () => _saveDueDay(currentShop, effectiveDueDay)
                    : null,
              ),
            ],
          ),
          if (isValidSubscriptionDueDay(effectiveDueDay)) ...[
            const SizedBox(height: 16),
            Builder(
              builder: (context) {
                final due = subscriptionDueDate(effectiveDueDay!, today);
                return _sectionCard(
                  title: 'Status preview',
                  subtitle:
                      '${subscriptionMonthLabel(today)} cycle'
                      '${dueDayDirty ? ' (unsaved due day)' : ''}',
                  children: [
                    _previewRow(
                      Icons.notifications_outlined,
                      'Reminder banner from '
                      '${subscriptionDateLabel(due.subtract(const Duration(days: 5)))}',
                    ),
                    _previewRow(
                      Icons.event_outlined,
                      'Due date ${subscriptionDateLabel(due)}',
                    ),
                    _previewRow(
                      Icons.hourglass_bottom_outlined,
                      'Grace period until '
                      '${subscriptionDateLabel(due.add(const Duration(days: 3)))}',
                    ),
                    _previewRow(
                      Icons.block_outlined,
                      'Blocked from '
                      '${subscriptionDateLabel(due.add(const Duration(days: 4)))} '
                      'if unpaid',
                    ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 16),
          _sectionCard(
            title: 'Current month',
            children: [
              Text(
                subscriptionMonthLabel(today),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                currentPaid ? 'Paid' : 'Unpaid',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: currentPaid ? paidColor : unpaidColor,
                ),
              ),
              if (isValidSubscriptionDueDay(
                currentShop.subscriptionDueDay,
              )) ...[
                const SizedBox(height: 4),
                Text(
                  'Due ${subscriptionDateLabel(subscriptionDueDate(currentShop.subscriptionDueDay!, today))}',
                ),
              ],
              const SizedBox(height: 16),
              if (currentPaid)
                SecondaryButton(
                  key: const ValueKey('subscription-current-toggle'),
                  label: 'Mark unpaid',
                  icon: Icons.undo_outlined,
                  isFullWidth: true,
                  isLoading: _togglingMonthKey == monthKey(today),
                  onPressed: _togglingMonthKey == null
                      ? () => _toggleMonth(currentShop, today, false)
                      : null,
                )
              else
                PrimaryButton(
                  key: const ValueKey('subscription-current-toggle'),
                  label: 'Mark paid',
                  icon: Icons.check_circle_outline,
                  isFullWidth: true,
                  isLoading: _togglingMonthKey == monthKey(today),
                  onPressed: _togglingMonthKey == null
                      ? () => _toggleMonth(currentShop, today, true)
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 16),
          _sectionCard(
            title: 'Last 6 months',
            subtitle:
                'Toggle a month to mark it paid or unpaid. '
                'Changes save immediately.',
            children: [
              for (final month in lastMonths(today, 6))
                Builder(
                  builder: (context) {
                    final key = monthKey(month);
                    final paid = currentShop.subscriptionPaidMonths.contains(
                      key,
                    );
                    final isCurrent =
                        month.year == today.year && month.month == today.month;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${subscriptionMonthLabel(month)}'
                                  '${isCurrent ? ' (current)' : ''}',
                                  style: theme.textTheme.bodyLarge,
                                ),
                                Text(
                                  paid ? 'Paid' : 'Unpaid',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: paid ? paidColor : unpaidColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            key: ValueKey('subscription-toggle-$key'),
                            value: paid,
                            onChanged: _togglingMonthKey == null
                                ? (value) =>
                                      _toggleMonth(currentShop, month, value)
                                : null,
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
