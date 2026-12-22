import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency.dart';
import '../../../../shared/widgets/cards/metric_card.dart';
import '../../../../shared/widgets/feedback/empty_state.dart';
import '../../../auth/domain/session.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../inventory/domain/tool_item.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../rentals/domain/rental.dart';
import '../../../rentals/domain/rental_logic.dart' show formatRentalDate;
import '../../../rentals/presentation/providers/rental_provider.dart';
import '../../../rentals/presentation/screens/rental_detail_screen.dart';
import '../../data/report_pdf.dart';
import '../../domain/report_export.dart';
import '../../domain/report_logic.dart';

/// Reports (owner + manager, Reports feature): period revenue,
/// billed, activity, utilization, top tools/customers, overdue and
/// pending balances. Computed client-side from live streams.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, required this.session});

  final ShopSession session;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.last30Days;
  bool _exporting = false;

  @override
  Widget build(BuildContext context) {
    final rentalsState = ref.watch(rentalsProvider);
    final toolsState = ref.watch(toolsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: rentalsState.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load reports',
          message: 'Check your connection and try again.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(rentalsProvider),
        ),
        data: (rentals) {
          final tools = toolsState.value ?? const [];
          final now = DateTime.now();
          final report = buildReport(
            rentals: rentals,
            tools: tools,
            period: _period,
            now: now,
          );
          return _body(context, report, now, rentals, tools);
        },
      ),
    );
  }

  Widget _body(
    BuildContext context,
    ShopReport report,
    DateTime now,
    List<Rental> rentals,
    List<ToolItem> tools,
  ) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final success = dark ? AppColors.successDark : AppColors.success;
    final error = dark ? AppColors.errorDark : AppColors.error;
    final warning = dark ? AppColors.warningDark : AppColors.warning;

    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<ReportPeriod>(
          segments: [
            for (final period in ReportPeriod.values)
              ButtonSegment(value: period, label: Text(period.label)),
          ],
          selected: {_period},
          onSelectionChanged: (selection) =>
              setState(() => _period = selection.first),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _exporting
                    ? null
                    : () => _export(rentals, tools, share: false),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(_exporting ? 'Generating…' : 'Export PDF'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _exporting
                    ? null
                    : () => _export(rentals, tools, share: true),
                icon: const Icon(Icons.share_outlined),
                label: Text(_exporting ? 'Generating…' : 'Share PDF'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        pair(
          MetricCard(
            title: 'Collected',
            value: formatRupees(report.collected),
            icon: Icons.payments_outlined,
            iconColor: success,
            subtitle: 'Payments received',
          ),
          MetricCard(
            title: 'Billed',
            value: formatRupees(report.billed),
            icon: Icons.receipt_long_outlined,
            iconColor: Colors.blue,
            subtitle: '${report.returns} return(s)',
          ),
        ),
        const SizedBox(height: 12),
        pair(
          MetricCard(
            title: 'Rentals started',
            value: '${report.rentalsStarted}',
            icon: Icons.outbound_outlined,
            iconColor: Colors.purple,
            subtitle: '${report.activeNow} active now',
          ),
          MetricCard(
            title: 'Pending balance',
            value: formatRupees(report.pendingBalance),
            icon: Icons.account_balance_wallet_outlined,
            iconColor: warning,
            subtitle: 'To collect',
          ),
        ),
        const SizedBox(height: 12),
        pair(
          MetricCard(
            title: 'Overdue now',
            value: '${report.overdueNow}',
            icon: Icons.alarm_outlined,
            iconColor: error,
          ),
          MetricCard(
            title: 'Utilization',
            value: '${report.utilizationPercent.round()}%',
            icon: Icons.pie_chart_outline,
            iconColor: Colors.teal,
            subtitle: '${report.rentedTools}/${report.totalTools} tools out',
          ),
        ),
        const SizedBox(height: 16),
        _chartCard(context, report),
        const SizedBox(height: 16),
        _sectionCard(
          context,
          title: 'Top tools (${_period.label})',
          emptyText: 'No rentals started in this period.',
          children: [
            for (final tool in report.topTools)
              ListTile(
                dense: true,
                title: Text(tool.toolName, overflow: TextOverflow.ellipsis),
                subtitle: Text('${tool.rentalCount} rental(s)'),
                trailing: Text(formatRupees(tool.billed)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          context,
          title: 'Top customers (${_period.label})',
          emptyText: 'No rentals started in this period.',
          children: [
            for (final customer in report.topCustomers)
              ListTile(
                dense: true,
                title: Text(
                  customer.customerName,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text('${customer.rentalCount} rental(s)'),
                trailing: Text(formatRupees(customer.billed)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          context,
          title: 'Overdue rentals',
          emptyText: 'No overdue rentals. 🎉',
          children: [
            for (final rental in report.overdueRentals.take(5))
              ListTile(
                dense: true,
                leading: Icon(Icons.alarm_outlined, color: error),
                title: Text(
                  '${rental.toolName} • ${rental.customerName}',
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  'Due ${formatRentalDate(rental.dueAt)}'
                  '${rental.overdueDaysAt(now) > 0 ? ' • ${rental.overdueDaysAt(now)}d overdue' : ''}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openRental(rental.id),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          context,
          title: 'Pending balances',
          emptyText: 'Nothing pending. All collected.',
          children: [
            for (final rental in report.pendingRentals)
              ListTile(
                dense: true,
                leading: Icon(Icons.payments_outlined, color: warning),
                title: Text(
                  '${rental.customerName} • ${rental.toolName}',
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text('Rental ${rental.displayNumber}'),
                trailing: Text(
                  formatRupees(rental.balanceDue),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onTap: () => _openRental(rental.id),
              ),
          ],
        ),
      ],
    );
  }

  Widget _chartCard(BuildContext context, ShopReport report) {
    final theme = Theme.of(context);
    final maxCollected = report.last30Days.fold<double>(
      0,
      (max, day) => math.max(max, day.collected),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Collected — last 30 days',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              maxCollected == 0
                  ? 'No collections in the last 30 days.'
                  : 'Best day ${formatRupees(maxCollected)}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 110,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final day in report.last30Days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Container(
                          height: maxCollected == 0
                              ? 2
                              : math.max(2, 100 * day.collected / maxCollected),
                          decoration: BoxDecoration(
                            color: day.collected > 0
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: 0.15,
                                  ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatRentalDate(report.last30Days.first.day),
                  style: theme.textTheme.bodySmall,
                ),
                Text('Today', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required String emptyText,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (children.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text(emptyText, style: theme.textTheme.bodyMedium),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }

  /// Asks for the export range (presets + custom), defaulting to
  /// the period currently selected on screen.
  Future<ReportRange?> _pickRange() async {
    final now = DateTime.now();
    final choice = await showDialog<Object>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Export report for'),
        children: [
          for (final period in ReportPeriod.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, period),
              child: Row(
                children: [
                  Icon(
                    period == _period
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(period.label),
                ],
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'custom'),
            child: const Row(
              children: [
                Icon(Icons.date_range_outlined, size: 20),
                SizedBox(width: 12),
                Text('Custom range…'),
              ],
            ),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return null;
    if (choice is ReportPeriod) return reportRangeForPeriod(choice, now);
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(
        start: reportPeriodStart(_period, now),
        end: today,
      ),
      helpText: 'Select report dates',
    );
    if (picked == null) return null;
    return customReportRange(picked.start, picked.end);
  }

  Future<void> _export(
    List<Rental> rentals,
    List<ToolItem> tools, {
    required bool share,
  }) async {
    final range = await _pickRange();
    if (range == null || !mounted) return;
    setState(() => _exporting = true);
    try {
      final now = DateTime.now();
      final shop = ref.read(currentShopProvider).value ?? widget.session.shop;
      final report = buildReportForRange(
        rentals: rentals,
        tools: tools,
        range: range,
        now: now,
      );
      final data = buildReportExport(
        shop: shop,
        report: report,
        generatedAt: now,
      );
      if (share) {
        await shareReportPdf(data);
      } else {
        await printReportPdf(data);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not generate the report PDF. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _openRental(String rentalId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            RentalDetailScreen(session: widget.session, rentalId: rentalId),
      ),
    );
  }
}
