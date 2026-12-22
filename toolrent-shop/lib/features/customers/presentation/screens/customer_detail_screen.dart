import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../../auth/domain/shop.dart';
import '../../../rentals/domain/rental.dart';
import '../../../rentals/domain/rental_logic.dart';
import '../../../rentals/presentation/screens/rental_detail_screen.dart';
import '../../../rentals/presentation/widgets/rental_card.dart';
import '../../../inventory/domain/inventory_logic.dart'
    show formatInventoryDate;
import '../../data/customer_repository.dart';
import '../../domain/customer.dart';
import '../../domain/customer_logic.dart';
import '../providers/customer_provider.dart';
import 'customer_form_screen.dart';

/// Customer profile: contact actions (call / WhatsApp / copy),
/// notes, live rental history with totals/outstanding computed
/// from rentals. Owner/manager/counter edit; owner/manager delete.
/// No ID proof anywhere (Hamad, 2026-12-22).
class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({
    super.key,
    required this.session,
    required this.customerId,
  });

  final ShopSession session;
  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customersState = ref.watch(customersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Customer')),
      body: customersState.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load customer',
          message: 'Check your connection and try again.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(customersProvider),
        ),
        data: (customers) {
          final customer = customers
              .where((c) => c.id == customerId)
              .firstOrNull;
          if (customer == null) {
            return const EmptyState(
              icon: Icons.person_off_outlined,
              title: 'Customer not found',
              message: 'This customer may have been deleted.',
            );
          }
          return _body(context, ref, customer);
        },
      ),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Customer customer) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final role = session.role;
    final rentalsState = ref.watch(customerRentalsProvider(customer.id));
    final rentals = rentalsState.value;
    // Totals computed live from rentals (cancelled excluded);
    // stored counters are only a pre-4b fallback.
    final totalRentals =
        rentals?.where((r) => r.status != RentalStatus.cancelled).length ??
        customer.totalRentals;
    final outstanding = rentals != null
        ? totalOutstanding(rentals)
        : customer.outstandingAmount;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 32,
              child: Text(
                customer.initials,
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.name.isEmpty ? '(no name)' : customer.name,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatIndianPhone(customer.phone),
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 8),
                  Chip(
                    label: Text(customer.active ? 'Active' : 'Inactive'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor:
                        (customer.active
                                ? (dark
                                      ? AppColors.successDark
                                      : AppColors.success)
                                : (dark
                                      ? AppColors.errorDark
                                      : AppColors.error))
                            .withValues(alpha: 0.15),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _call(context, customer),
                icon: const Icon(Icons.call_outlined),
                label: const Text('Call'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _whatsApp(context, customer),
                icon: const Icon(Icons.chat_outlined),
                label: const Text('WhatsApp'),
              ),
            ),
            const SizedBox(width: 12),
            IconButton.outlined(
              tooltip: 'Copy phone number',
              onPressed: () => _copyPhone(context, customer),
              icon: const Icon(Icons.copy_outlined),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total rentals', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      Text(
                        '$totalRentals',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Outstanding', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      Text(
                        formatRupees(outstanding),
                        style: theme.textTheme.headlineSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              _row(context, 'Phone', formatIndianPhone(customer.phone)),
              _row(
                context,
                'Email',
                customer.email.isEmpty ? '—' : customer.email,
              ),
              _row(
                context,
                'Address',
                customer.address.isEmpty ? '—' : customer.address,
              ),
              _row(
                context,
                'Member since',
                formatInventoryDate(customer.createdAt),
                last: customer.notes.isEmpty,
              ),
              if (customer.notes.isNotEmpty)
                _row(context, 'Notes', customer.notes, last: true),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Rental history', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        _rentalHistory(context, rentalsState),
        if (canEditCustomers(role)) ...[
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    final message = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) => CustomerFormScreen(
                          session: session,
                          customer: customer,
                        ),
                      ),
                    );
                    if (message != null && context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(message)));
                    }
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _toggleActive(context, ref, customer),
                  icon: Icon(
                    customer.active
                        ? Icons.person_off_outlined
                        : Icons.person_outline,
                  ),
                  label: Text(customer.active ? 'Deactivate' : 'Activate'),
                ),
              ),
            ],
          ),
        ],
        if (canDeleteCustomers(role)) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _delete(context, ref, customer),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete customer'),
          ),
          const SizedBox(height: 8),
          Text(
            'Prefer Deactivate — it hides the customer from new '
            'rentals but keeps their history.',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  Widget _rentalHistory(
    BuildContext context,
    AsyncValue<List<Rental>> rentalsState,
  ) {
    final now = DateTime.now();
    final rentalsEnabled = session.shop.hasFeature(ShopFeature.rentals);
    return rentalsState.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => const Card(
        child: ListTile(
          leading: Icon(Icons.cloud_off_outlined),
          title: Text('Could not load rental history'),
          subtitle: Text('Check your connection and reopen this customer.'),
        ),
      ),
      data: (rentals) {
        if (rentals.isEmpty) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.assignment_outlined),
              title: Text('No rentals yet'),
              subtitle: Text('Rentals for this customer will appear here.'),
            ),
          );
        }
        return Column(
          children: [
            for (final rental in rentals)
              RentalCard(
                rental: rental,
                now: now,
                onTap: rentalsEnabled
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => RentalDetailScreen(
                            session: session,
                            rentalId: rental.id,
                          ),
                        ),
                      )
                    : null,
              ),
          ],
        );
      },
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
  }) {
    return Column(
      children: [
        ListTile(title: Text(label), subtitle: Text(value)),
        if (!last) const Divider(height: 1),
      ],
    );
  }

  String? _dialNumber(Customer customer) {
    final normalized =
        normalizeIndianPhone(customer.phone) ?? customer.phoneNormalized;
    return normalized.isEmpty ? null : normalized;
  }

  Future<void> _call(BuildContext context, Customer customer) async {
    final number = _dialNumber(customer);
    if (number == null) return _launchFailed(context, customer);
    final ok = await launchUrl(Uri.parse('tel:+91$number'));
    if (!ok && context.mounted) _launchFailed(context, customer);
  }

  Future<void> _whatsApp(BuildContext context, Customer customer) async {
    final number = _dialNumber(customer);
    if (number == null) return _launchFailed(context, customer);
    final ok = await launchUrl(
      Uri.parse('https://wa.me/91$number'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) _launchFailed(context, customer);
  }

  void _launchFailed(BuildContext context, Customer customer) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Could not open dialer/WhatsApp. Number: '
          '${formatIndianPhone(customer.phone)}',
        ),
      ),
    );
  }

  Future<void> _copyPhone(BuildContext context, Customer customer) async {
    await Clipboard.setData(
      ClipboardData(text: formatIndianPhone(customer.phone)),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Phone number copied.')));
    }
  }

  Future<void> _toggleActive(
    BuildContext context,
    WidgetRef ref,
    Customer customer,
  ) async {
    try {
      await ref
          .read(customerRepositoryProvider)
          .setCustomerActive(
            session.shop.id,
            customer.id,
            active: !customer.active,
            updatedBy: session.user.displayName,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              customer.active
                  ? '${customer.name} deactivated.'
                  : '${customer.name} activated.',
            ),
          ),
        );
      }
    } on CustomerException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Customer customer,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete customer?'),
        content: Text(
          'Permanently delete ${customer.name} '
          '(${formatIndianPhone(customer.phone)})? '
          'This cannot be undone. Deactivating instead keeps '
          'their history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(customerRepositoryProvider)
          .deleteCustomer(session.shop.id, customer);
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('"${customer.name}" deleted.')));
      }
    } on CustomerException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}
