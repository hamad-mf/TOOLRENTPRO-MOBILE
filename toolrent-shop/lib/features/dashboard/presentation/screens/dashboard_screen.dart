import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/cards/metric_card.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../../auth/domain/shop.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../rentals/domain/rental_logic.dart';
import '../../../rentals/presentation/providers/rental_provider.dart';
import '../../../rentals/presentation/screens/rental_detail_screen.dart';
import '../../../rentals/presentation/widgets/rental_card.dart';

/// Shop dashboard. Counters come from live subcollection counts;
/// a brand-new shop honestly shows zeros. Floor staff get a
/// simplified tools-only view (no customers/rentals/money).
/// Feature switches gate the Customers card and Recent Rentals:
/// a switched-off module leaves no trace on the dashboard.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key, required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final counts = ref.watch(dashboardCountsProvider);
    final shop = session.shop;

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(dashboardCountsProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (session.settings.maintenanceMode) ...[
            Card(
              color: theme.colorScheme.errorContainer,
              child: ListTile(
                leading: Icon(
                  Icons.warning_amber,
                  color: theme.colorScheme.onErrorContainer,
                ),
                title: Text(
                  'Maintenance in progress',
                  style: TextStyle(
                    color: theme.colorScheme.onErrorContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  'Some features may be unavailable for a while.',
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            'Hello, ${session.user.displayName.split(' ').first}',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            '${shop.displayName} • ${session.role.label}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 16),
          counts.when(
            skipLoadingOnReload: true,
            skipLoadingOnRefresh: true,
            loading: () => _MetricGrid(
              counts: null,
              showCustomers: shop.hasFeature(ShopFeature.customers),
            ),
            error: (_, _) => _MetricGrid(
              counts: const DashboardCounts(),
              showCustomers: shop.hasFeature(ShopFeature.customers),
            ),
            data: (data) => _MetricGrid(
              counts: data,
              floorStaff: session.isFloorStaff,
              fallbackTotalTools: shop.currentToolsCount,
              showCustomers: shop.hasFeature(ShopFeature.customers),
            ),
          ),
          const SizedBox(height: 16),
          if (session.isFloorStaff) ...[
            Card(
              child: Column(
                children: [
                  const ListTile(
                    leading: Icon(Icons.qr_code_scanner),
                    title: Text('Scan tool QR'),
                    subtitle: Text('Coming with Tools (Phase 3)'),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(Icons.build_outlined),
                    title: Text('Equipment list'),
                    subtitle: Text('Coming with Tools (Phase 3)'),
                  ),
                ],
              ),
            ),
          ] else if (shop.hasFeature(ShopFeature.rentals)) ...[
            _RecentRentals(session: session),
          ],
        ],
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({
    required this.counts,
    this.floorStaff = false,
    this.fallbackTotalTools = 0,
    this.showCustomers = true,
  });

  final DashboardCounts? counts;
  final bool floorStaff;
  final int fallbackTotalTools;

  /// False when the Customers feature is OFF for this shop.
  final bool showCustomers;

  @override
  Widget build(BuildContext context) {
    final loading = counts == null;
    final data = counts ?? const DashboardCounts();
    // Prefer the live subcollection count; fall back to the shop
    // counter maintained by the platform.
    final totalTools = data.totalTools > 0
        ? data.totalTools
        : fallbackTotalTools;

    final cards = <Widget>[
      MetricCard(
        title: 'Total Tools',
        value: '$totalTools',
        icon: Icons.build_outlined,
        iconColor: Colors.blue,
        isLoading: loading,
      ),
      MetricCard(
        title: 'Available',
        value: '${data.availableTools}',
        icon: Icons.check_circle_outline,
        iconColor: Colors.green,
        isLoading: loading,
      ),
      if (floorStaff)
        MetricCard(
          title: 'In Maintenance',
          value: '${data.maintenanceTools}',
          icon: Icons.handyman_outlined,
          iconColor: Colors.orange,
          isLoading: loading,
        )
      else ...[
        MetricCard(
          title: 'Rented Out',
          value: '${data.rentedTools}',
          icon: Icons.outbound_outlined,
          iconColor: Colors.orange,
          subtitle: '${data.activeRentals} active rentals',
          isLoading: loading,
        ),
        if (showCustomers)
          MetricCard(
            title: 'Customers',
            value: '${data.customers}',
            icon: Icons.people_outline,
            iconColor: Colors.purple,
            isLoading: loading,
          ),
      ],
    ];

    return Column(
      children: [
        for (var i = 0; i < cards.length; i += 2) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cards[i]),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < cards.length
                    ? cards[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          if (i + 2 < cards.length) const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// Latest 5 rentals + overdue badge, live from the rentals stream.
class _RecentRentals extends ConsumerWidget {
  const _RecentRentals({required this.session});

  final ShopSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final rentalsState = ref.watch(rentalsProvider);
    final now = DateTime.now();
    final rentals = rentalsState.value;
    final overdue = rentals == null ? 0 : overdueCount(rentals, now);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent Rentals',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (overdue > 0)
                    Chip(
                      label: Text('$overdue overdue'),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: theme.colorScheme.errorContainer,
                      labelStyle: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ),
            rentalsState.when(
              skipLoadingOnReload: true,
              skipLoadingOnRefresh: true,
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => const EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load rentals',
                message: 'Pull to refresh and try again.',
              ),
              data: (rentals) {
                if (rentals.isEmpty) {
                  return const EmptyState(
                    icon: Icons.assignment_outlined,
                    title: 'No rentals yet',
                    message:
                        'Your recent checkouts will appear here. '
                        'Start one from the Rentals tab.',
                  );
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: Column(
                    children: [
                      for (final rental in rentals.take(5))
                        RentalCard(
                          rental: rental,
                          now: now,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RentalDetailScreen(
                                session: session,
                                rentalId: rental.id,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
