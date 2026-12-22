import '../../inventory/domain/tool_item.dart';
import '../../rentals/domain/rental.dart';
import '../../rentals/domain/rental_logic.dart' show roundMoney;

/// Pure report aggregation over the shop's rentals/tools, computed
/// client-side (shop scale). Unit-tested with a fixed `now`.
///
/// Definitions:
/// - Collected = sum of payments[] whose payment date is in period
///   (advance counts on the day it was collected).
/// - Billed = totalCharge of rentals returned in period.
/// - Started = rentals whose startAt is in period (cancelled excluded).
/// - Pending balance / active / overdue / utilization are "now"
///   figures, independent of the selected period.
enum ReportPeriod { today, last7Days, last30Days, thisMonth }

extension ReportPeriodLabel on ReportPeriod {
  String get label => switch (this) {
    ReportPeriod.today => 'Today',
    ReportPeriod.last7Days => '7 days',
    ReportPeriod.last30Days => '30 days',
    ReportPeriod.thisMonth => 'This month',
  };
}

/// Inclusive start of [period] (local midnight based).
DateTime reportPeriodStart(ReportPeriod period, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return switch (period) {
    ReportPeriod.today => today,
    ReportPeriod.last7Days => today.subtract(const Duration(days: 6)),
    ReportPeriod.last30Days => today.subtract(const Duration(days: 29)),
    ReportPeriod.thisMonth => DateTime(now.year, now.month),
  };
}

/// A report date range: [start] inclusive, [endExclusive]
/// exclusive (local midnights), so a custom range picked as
/// 1 Dec – 22 Dec covers all of 22 Dec.
class ReportRange {
  const ReportRange({
    required this.start,
    required this.endExclusive,
    required this.label,
  });

  final DateTime start;
  final DateTime endExclusive;
  final String label;

  /// Last included day (for display / file names).
  DateTime get endInclusive => endExclusive.subtract(const Duration(days: 1));

  bool contains(DateTime date) =>
      !date.isBefore(start) && date.isBefore(endExclusive);

  /// toolrent-report-YYYYMMDD-YYYYMMDD.pdf
  String get fileName =>
      'toolrent-report-${_stamp(start)}-${_stamp(endInclusive)}.pdf';

  static String _stamp(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}'
      '${date.month.toString().padLeft(2, '0')}'
      '${date.day.toString().padLeft(2, '0')}';
}

/// Range for a preset [period]: period start through today.
ReportRange reportRangeForPeriod(ReportPeriod period, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return ReportRange(
    start: reportPeriodStart(period, now),
    endExclusive: today.add(const Duration(days: 1)),
    label: period.label,
  );
}

/// Range for a custom inclusive [start]–[end] day selection
/// (order-insensitive; time-of-day ignored).
ReportRange customReportRange(DateTime start, DateTime end) {
  var first = DateTime(start.year, start.month, start.day);
  var last = DateTime(end.year, end.month, end.day);
  if (last.isBefore(first)) {
    final swap = first;
    first = last;
    last = swap;
  }
  return ReportRange(
    start: first,
    endExclusive: last.add(const Duration(days: 1)),
    label: 'Custom range',
  );
}

class TopTool {
  const TopTool({
    required this.toolId,
    required this.toolName,
    required this.rentalCount,
    required this.billed,
  });

  final String toolId;
  final String toolName;
  final int rentalCount;
  final double billed;
}

class TopCustomer {
  const TopCustomer({
    required this.customerId,
    required this.customerName,
    required this.rentalCount,
    required this.billed,
  });

  final String customerId;
  final String customerName;
  final int rentalCount;
  final double billed;
}

/// One day of collected revenue for the 30-day chart.
class DayRevenue {
  const DayRevenue({required this.day, required this.collected});

  final DateTime day;
  final double collected;
}

class ShopReport {
  const ShopReport({
    required this.collected,
    required this.billed,
    required this.rentalsStarted,
    required this.returns,
    required this.activeNow,
    required this.overdueNow,
    required this.pendingBalance,
    required this.rentedTools,
    required this.totalTools,
    required this.topTools,
    required this.topCustomers,
    required this.overdueRentals,
    required this.pendingRentals,
    required this.last30Days,
    required this.range,
    required this.rentalsInRange,
  });

  final double collected;
  final double billed;
  final int rentalsStarted;
  final int returns;
  final int activeNow;
  final int overdueNow;

  /// All open balances (active/booked/returned, cancelled excluded).
  final double pendingBalance;
  final int rentedTools;
  final int totalTools;
  final List<TopTool> topTools;
  final List<TopCustomer> topCustomers;

  /// Overdue now, most overdue first (tap → rental detail).
  final List<Rental> overdueRentals;

  /// Open balances, largest first.
  final List<Rental> pendingRentals;

  /// Collected per day, oldest → today (30 entries).
  final List<DayRevenue> last30Days;

  /// The range this report was aggregated over.
  final ReportRange range;

  /// Non-cancelled rentals started in [range], oldest first
  /// (the report PDF table rows).
  final List<Rental> rentalsInRange;

  double get utilizationPercent =>
      totalTools == 0 ? 0 : rentedTools * 100 / totalTools;
}

ShopReport buildReport({
  required List<Rental> rentals,
  required List<ToolItem> tools,
  required ReportPeriod period,
  required DateTime now,
}) => buildReportForRange(
  rentals: rentals,
  tools: tools,
  range: reportRangeForPeriod(period, now),
  now: now,
);

/// Aggregation over an arbitrary [range] (preset or custom).
/// Boundaries: start day 00:00 inclusive, end day fully included.
ShopReport buildReportForRange({
  required List<Rental> rentals,
  required List<ToolItem> tools,
  required ReportRange range,
  required DateTime now,
}) {
  bool inPeriod(DateTime date) => range.contains(date);

  final live = rentals
      .where((r) => r.status != RentalStatus.cancelled)
      .toList();

  var collected = 0.0;
  for (final rental in live) {
    for (final payment in rental.payments) {
      if (inPeriod(payment.at)) collected += payment.amount;
    }
  }

  final returnedInPeriod = live.where(
    (r) =>
        r.status == RentalStatus.returned &&
        r.returnedAt != null &&
        inPeriod(r.returnedAt!),
  );
  final billed = returnedInPeriod.fold<double>(
    0,
    (sum, r) => sum + r.totalCharge,
  );

  final startedInPeriod = live.where((r) => inPeriod(r.startAt)).toList();

  final overdue = live.where((r) => r.isOverdueAt(now)).toList()
    ..sort((a, b) => a.dueAt.compareTo(b.dueAt));

  final pending = live.where((r) => r.balanceDue > 0).toList()
    ..sort((a, b) => b.balanceDue.compareTo(a.balanceDue));

  // Top tools/customers: rentals started in period; billed counts
  // only those already returned (final charge known).
  final toolCounts = <String, ({String name, int count, double billed})>{};
  final customerCounts = <String, ({String name, int count, double billed})>{};
  for (final rental in startedInPeriod) {
    final tool = toolCounts[rental.toolId];
    toolCounts[rental.toolId] = (
      name: rental.toolName,
      count: (tool?.count ?? 0) + 1,
      billed:
          (tool?.billed ?? 0) +
          (rental.status == RentalStatus.returned ? rental.totalCharge : 0),
    );
    final customer = customerCounts[rental.customerId];
    customerCounts[rental.customerId] = (
      name: rental.customerName,
      count: (customer?.count ?? 0) + 1,
      billed:
          (customer?.billed ?? 0) +
          (rental.status == RentalStatus.returned ? rental.totalCharge : 0),
    );
  }
  final topTools =
      toolCounts.entries
          .map(
            (e) => TopTool(
              toolId: e.key,
              toolName: e.value.name,
              rentalCount: e.value.count,
              billed: roundMoney(e.value.billed),
            ),
          )
          .toList()
        ..sort((a, b) {
          final byCount = b.rentalCount.compareTo(a.rentalCount);
          return byCount != 0 ? byCount : b.billed.compareTo(a.billed);
        });
  final topCustomers =
      customerCounts.entries
          .map(
            (e) => TopCustomer(
              customerId: e.key,
              customerName: e.value.name,
              rentalCount: e.value.count,
              billed: roundMoney(e.value.billed),
            ),
          )
          .toList()
        ..sort((a, b) {
          final byCount = b.rentalCount.compareTo(a.rentalCount);
          return byCount != 0 ? byCount : b.billed.compareTo(a.billed);
        });

  final today = DateTime(now.year, now.month, now.day);
  final last30Days = List.generate(30, (i) {
    final day = today.subtract(Duration(days: 29 - i));
    var sum = 0.0;
    for (final rental in live) {
      for (final payment in rental.payments) {
        final at = payment.at;
        if (at.year == day.year && at.month == day.month && at.day == day.day) {
          sum += payment.amount;
        }
      }
    }
    return DayRevenue(day: day, collected: roundMoney(sum));
  });

  return ShopReport(
    collected: roundMoney(collected),
    billed: roundMoney(billed),
    rentalsStarted: startedInPeriod.length,
    returns: returnedInPeriod.length,
    activeNow: live.where((r) => r.status == RentalStatus.active).length,
    overdueNow: overdue.length,
    pendingBalance: roundMoney(
      pending.fold<double>(0, (sum, r) => sum + r.balanceDue),
    ),
    rentedTools: tools.where((t) => t.status == ToolStatus.rented).length,
    totalTools: tools.length,
    topTools: topTools.take(5).toList(),
    topCustomers: topCustomers.take(5).toList(),
    overdueRentals: overdue,
    pendingRentals: pending.take(5).toList(),
    last30Days: last30Days,
    range: range,
    rentalsInRange: [...startedInPeriod]
      ..sort((a, b) => a.startAt.compareTo(b.startAt)),
  );
}
