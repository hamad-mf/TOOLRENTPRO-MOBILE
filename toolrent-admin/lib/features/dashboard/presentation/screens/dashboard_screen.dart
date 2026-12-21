import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:toolrent_admin/shared/widgets/cards/metric_card.dart';
import 'package:toolrent_admin/core/theme/app_colors.dart';

import '../../../shops/domain/shop.dart';
import '../../../shops/presentation/providers/shops_provider.dart';
import '../../../users/presentation/providers/users_provider.dart';

/// Platform dashboard showing key metrics from live Firestore data
/// (via the shops/users providers). A fresh project shows zeros.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  List<Shop> get _shops => ref.watch(shopsProvider);
  int get _totalShops => _shops.length;
  int get _activeShops => _shops.where((shop) => shop.active).length;
  int get _totalUsers => ref.watch(usersProvider).length;
  int get _superAdmins =>
      ref.watch(usersProvider).where((user) => user.isSuperAdmin).length;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Column(
            // Stretch so the chart/status cards are always full width,
            // not shrink-wrapped to their widest child.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Summary Metrics Grid
              _buildMetricsGrid(),
              const SizedBox(height: 24),

              // Shop Growth Chart
              _buildShopGrowthChart(),
              const SizedBox(height: 24),

              // Shop Status Chart
              _buildShopStatusChart(),
              const SizedBox(height: 24),

              // System Status
              _buildSystemStatus(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    // Natural-height rows instead of a fixed-aspect-ratio grid: the card
    // content (icon, title, value, subtitle) is taller than a 1.3 aspect
    // ratio allows at phone widths, which overflowed by ~59px. Rows size
    // to the tallest card, so they fit any width and text scale.
    final cards = <Widget>[
      _animatedMetricCard(
        400,
        MetricCard(
          title: 'Total Shops',
          value: _totalShops.toString(),
          icon: Icons.store,
          iconColor: Colors.blue,
          subtitle: 'Manage Shops',
          onTap: () {
            // Navigate to shops
          },
        ),
      ),
      _animatedMetricCard(
        500,
        MetricCard(
          title: 'Active Shops',
          value: _activeShops.toString(),
          icon: Icons.check_circle,
          iconColor: AppColors.success,
          subtitle: 'Operational',
        ),
      ),
      _animatedMetricCard(
        600,
        MetricCard(
          title: 'Total Users',
          value: _totalUsers.toString(),
          icon: Icons.people,
          iconColor: Colors.purple,
          subtitle: 'View All',
          onTap: () {
            // Navigate to users
          },
        ),
      ),
      _animatedMetricCard(
        700,
        MetricCard(
          title: 'Super Admins',
          value: _superAdmins.toString(),
          icon: Icons.admin_panel_settings,
          iconColor: Colors.orange,
          subtitle: 'Platform access',
        ),
      ),
    ];

    Widget row(Widget left, Widget right) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 16),
            Expanded(child: right),
          ],
        ),
      );
    }

    return Column(
      children: [
        row(cards[0], cards[1]),
        const SizedBox(height: 16),
        row(cards[2], cards[3]),
      ],
    );
  }

  Widget _animatedMetricCard(int durationMs, MetricCard card) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: durationMs),
      curve: Curves.easeOut,
      builder: (context, value, child) {
        return Transform.scale(scale: value, child: child);
      },
      child: card,
    );
  }

  Widget _buildShopGrowthChart() {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i),
    ];
    const monthNames = [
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
    // Cumulative shop count at the end of each month.
    final spots = <FlSpot>[
      for (var i = 0; i < months.length; i++)
        FlSpot(
          i.toDouble(),
          _shops
              .where(
                (shop) => shop.createdAt.isBefore(
                  DateTime(months[i].year, months[i].month + 1),
                ),
              )
              .length
              .toDouble(),
        ),
    ];
    final maxY = (spots.last.y < 4 ? 4 : spots.last.y + 2).toDouble();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Shop Growth (Last 6 Months)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 2,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.1,
                        ),
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toInt().toString(),
                            style: theme.textTheme.bodySmall,
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index >= 0 && index < months.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                monthNames[months[index].month - 1],
                                style: theme.textTheme.bodySmall,
                              ),
                            );
                          }
                          return const Text('');
                        },
                      ),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: theme.colorScheme.primary,
                      barWidth: 3,
                      dotData: const FlDotData(show: true),
                      belowBarData: BarAreaData(
                        show: true,
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      ),
                    ),
                  ],
                  minY: 0,
                  maxY: maxY,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShopStatusChart() {
    final theme = Theme.of(context);
    final suspendedShops = _totalShops - _activeShops;
    final statusCounts = <String, int>{
      'Active': _activeShops,
      'Suspended': suspendedShops,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Shop Status',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  // Scale the fixed-size donut down instead of letting it
                  // overflow when the legend takes more room (large text).
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 200,
                      height: 200,
                      child: PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 50,
                          sections: _totalShops == 0
                              ? [
                                  PieChartSectionData(
                                    value: 1,
                                    title: '',
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.15),
                                    radius: 60,
                                  ),
                                ]
                              : statusCounts.entries.map((entry) {
                                  final color = _getStatusColor(entry.key);
                                  final percentage =
                                      (entry.value / _totalShops * 100)
                                          .toStringAsFixed(1);

                                  return PieChartSectionData(
                                    value: entry.value.toDouble(),
                                    title: '$percentage%',
                                    color: color,
                                    radius: 60,
                                    titleStyle: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  );
                                }).toList(),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: statusCounts.entries.map((entry) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: _getStatusColor(entry.key),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${entry.key} (${entry.value})',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemStatus() {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'System Status',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle,
                    color: AppColors.success,
                    size: 32,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'All Systems Operational',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$_activeShops of $_totalShops shops currently active',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Active':
        return AppColors.success;
      case 'Suspended':
        return AppColors.error;
      default:
        return Colors.grey;
    }
  }

  Future<void> _handleRefresh() async {
    try {
      await Future.wait([
        ref.read(shopsProvider.notifier).load(),
        ref.read(usersProvider.notifier).load(),
      ]);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dashboard refreshed!'),
          duration: Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Refresh failed: $e')));
    }
  }
}
