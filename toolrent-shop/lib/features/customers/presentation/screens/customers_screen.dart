import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../domain/customer.dart';
import '../../domain/customer_logic.dart';
import '../providers/customer_provider.dart';
import 'customer_detail_screen.dart';
import 'customer_form_screen.dart';

/// Customers: live list, search, active filter. Owner/manager/
/// counter register and edit; floor staff never reach this tab.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key, required this.session});

  final ShopSession session;

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _query = '';
  CustomerStatusFilter _status = CustomerStatusFilter.all;

  @override
  Widget build(BuildContext context) {
    final customersState = ref.watch(customersProvider);
    final canEdit = canEditCustomers(widget.session.role);

    return Scaffold(
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(context),
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Add Customer'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.people_outline),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _countLabel(customersState.value),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              hintText: 'Search name, phone, email',
              leading: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _status == CustomerStatusFilter.all,
                  onSelected: (_) =>
                      setState(() => _status = CustomerStatusFilter.all),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Active'),
                  selected: _status == CustomerStatusFilter.active,
                  onSelected: (_) =>
                      setState(() => _status = CustomerStatusFilter.active),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Inactive'),
                  selected: _status == CustomerStatusFilter.inactive,
                  onSelected: (_) =>
                      setState(() => _status = CustomerStatusFilter.inactive),
                ),
              ],
            ),
          ),
          Expanded(
            child: customersState.when(
              skipLoadingOnReload: true,
              skipLoadingOnRefresh: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load customers',
                message: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(customersProvider),
              ),
              data: (customers) {
                final visible = filterCustomers(
                  customers,
                  query: _query,
                  status: _status,
                );
                if (customers.isEmpty) {
                  return EmptyState(
                    icon: Icons.people_outline,
                    title: 'No customers yet',
                    message: canEdit
                        ? 'Register your first customer to start '
                              'renting tools to them.'
                        : 'No customers registered yet.',
                    actionLabel: canEdit ? 'Add Customer' : null,
                    onAction: canEdit ? () => _openForm(context) : null,
                  );
                }
                if (visible.isEmpty) {
                  return const EmptyState(
                    icon: Icons.search_off_outlined,
                    title: 'No matches',
                    message: 'No customers match your search or filters.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: visible.length,
                  itemBuilder: (context, index) =>
                      _customerCard(context, visible[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _countLabel(List<Customer>? customers) {
    if (customers == null) return 'Customers';
    final active = customers.where((c) => c.active).length;
    return 'Customers ${customers.length} ($active active)';
  }

  Widget _customerCard(BuildContext context, Customer customer) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CustomerDetailScreen(
              session: widget.session,
              customerId: customer.id,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(child: Text(customer.initials)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name.isEmpty ? '(no name)' : customer.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      formatIndianPhone(customer.phone),
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (customer.email.isNotEmpty)
                      Text(
                        customer.email,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Chip(
                          label: Text(customer.active ? 'Active' : 'Inactive'),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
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
                        if (customer.hasId)
                          Chip(
                            label: Text(
                              '${customer.idType.label} '
                              '${maskIdNumber(customer.idNumber)}',
                            ),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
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

  Future<void> _openForm(BuildContext context) async {
    final message = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CustomerFormScreen(session: widget.session),
      ),
    );
    if (message != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
