import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../domain/rental.dart';
import '../../domain/rental_logic.dart';
import '../providers/rental_provider.dart';
import '../widgets/rental_card.dart';
import 'checkout_screen.dart';
import 'rental_detail_screen.dart';

/// Rentals & Returns: live list with Active/Overdue/Booked/
/// Returned filters, search, outstanding summary. Owner/manager/
/// counter process; floor staff never reach this tab.
class RentalsScreen extends ConsumerStatefulWidget {
  const RentalsScreen({super.key, required this.session});

  final ShopSession session;

  @override
  ConsumerState<RentalsScreen> createState() => _RentalsScreenState();
}

class _RentalsScreenState extends ConsumerState<RentalsScreen> {
  String _query = '';
  RentalFilter _filter = RentalFilter.active;

  static const _filters = [
    (RentalFilter.active, 'Active'),
    (RentalFilter.overdue, 'Overdue'),
    (RentalFilter.booked, 'Booked'),
    (RentalFilter.returned, 'Returned'),
    (RentalFilter.all, 'All'),
  ];

  @override
  Widget build(BuildContext context) {
    final rentalsState = ref.watch(rentalsProvider);
    final canProcess = canProcessRentals(widget.session.role);
    final now = DateTime.now();

    return Scaffold(
      floatingActionButton: canProcess
          ? FloatingActionButton.extended(
              onPressed: _openCheckout,
              icon: const Icon(Icons.add),
              label: const Text('New Rental'),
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
                    const Icon(Icons.assignment_outlined),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _summaryLabel(rentalsState.value, now),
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
              hintText: 'Search customer, tool, number, phone',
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
                for (final (filter, label) in _filters) ...[
                  ChoiceChip(
                    label: Text(
                      _chipLabel(filter, label, rentalsState.value, now),
                    ),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: rentalsState.when(
              skipLoadingOnReload: true,
              skipLoadingOnRefresh: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load rentals',
                message: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(rentalsProvider),
              ),
              data: (rentals) {
                final visible = filterRentals(
                  rentals,
                  query: _query,
                  filter: _filter,
                  now: now,
                );
                if (rentals.isEmpty) {
                  return EmptyState(
                    icon: Icons.assignment_outlined,
                    title: 'No rentals yet',
                    message: canProcess
                        ? 'Rent out your first tool with New Rental.'
                        : 'No rentals recorded yet.',
                    actionLabel: canProcess ? 'New Rental' : null,
                    onAction: canProcess ? _openCheckout : null,
                  );
                }
                if (visible.isEmpty) {
                  return const EmptyState(
                    icon: Icons.search_off_outlined,
                    title: 'No matches',
                    message: 'No rentals match your search or filter.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: visible.length,
                  itemBuilder: (context, index) => RentalCard(
                    rental: visible[index],
                    now: now,
                    onTap: () => _openDetail(visible[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _summaryLabel(List<Rental>? rentals, DateTime now) {
    if (rentals == null) return 'Rentals';
    final active = rentals.where((r) => r.status == RentalStatus.active).length;
    final overdue = overdueCount(rentals, now);
    final outstanding = totalOutstanding(rentals);
    final parts = [
      '$active active',
      if (overdue > 0) '$overdue overdue',
      if (outstanding > 0) '${formatRupees(outstanding)} to collect',
    ];
    return parts.join(' • ');
  }

  String _chipLabel(
    RentalFilter filter,
    String label,
    List<Rental>? rentals,
    DateTime now,
  ) {
    if (rentals == null || filter != RentalFilter.overdue) return label;
    final count = overdueCount(rentals, now);
    return count > 0 ? '$label ($count)' : label;
  }

  Future<void> _openCheckout() async {
    final message = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CheckoutScreen(session: widget.session),
      ),
    );
    if (message != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _openDetail(Rental rental) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            RentalDetailScreen(session: widget.session, rentalId: rental.id),
      ),
    );
  }
}
