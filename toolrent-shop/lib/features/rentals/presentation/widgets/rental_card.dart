import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency.dart';
import '../../../customers/domain/customer_logic.dart' show formatIndianPhone;
import '../../../inventory/presentation/widgets/tool_photo.dart';
import '../../domain/rental.dart';
import '../../domain/rental_logic.dart';

/// One rental in a list (Rentals tab, dashboard recent, customer
/// history): tool photo, customer, number, due + balance badges.
class RentalCard extends StatelessWidget {
  const RentalCard({
    super.key,
    required this.rental,
    required this.now,
    this.onTap,
  });

  final Rental rental;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final overdue = rental.isOverdueAt(now);
    final dueBadge = dueBadgeLabel(rental, now);
    final showBalance =
        rental.balanceDue > 0 && rental.status != RentalStatus.cancelled;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ToolPhoto(url: rental.toolPhotoUrl, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            rental.toolName.isEmpty
                                ? '(tool)'
                                : rental.toolName,
                            style: theme.textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          rental.displayNumber,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${rental.customerName} • '
                      '${formatIndianPhone(rental.customerPhone)}',
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${formatRentalDate(rental.startAt)} → '
                      '${formatRentalDate(rental.dueAt)}',
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ToolStatusChip(
                          label: rentalStatusLabel(rental, now),
                          color: rentalStatusColor(
                            rental,
                            dark: dark,
                            now: now,
                          ),
                        ),
                        if (dueBadge != null)
                          ToolStatusChip(
                            label: dueBadge,
                            color: overdue
                                ? (dark ? AppColors.errorDark : AppColors.error)
                                : (dark
                                      ? AppColors.warningDark
                                      : AppColors.warning),
                          ),
                        if (showBalance)
                          ToolStatusChip(
                            label: 'Balance ${formatRupees(rental.balanceDue)}',
                            color: dark
                                ? AppColors.warningDark
                                : AppColors.warning,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
