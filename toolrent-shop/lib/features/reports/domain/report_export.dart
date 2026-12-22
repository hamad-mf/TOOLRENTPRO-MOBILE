import '../../auth/domain/shop.dart';
import '../../customers/domain/customer_logic.dart' show formatIndianPhone;
import '../../invoice/domain/invoice_data.dart' show formatInvoiceAmount;
import '../../rentals/domain/rental.dart';
import '../../rentals/domain/rental_logic.dart'
    show formatRentalDate, roundMoney;
import 'report_logic.dart';

/// Pure report-PDF content builder. The renderer only lays this
/// out, so every line/total is unit-tested without the pdf package.
class ReportExportData {
  const ReportExportData({
    required this.shopName,
    required this.shopPhone,
    required this.shopEmail,
    required this.periodLabel,
    required this.generatedLabel,
    required this.fileName,
    required this.summaryLines,
    required this.topToolLines,
    required this.rentalRows,
    required this.totalsRow,
  });

  final String shopName;

  /// Formatted shop mobile; empty when the shop has none yet.
  final String shopPhone;
  final String shopEmail;

  /// e.g. "30 days (23 Nov 2026 – 22 Dec 2026)".
  final String periodLabel;
  final String generatedLabel;
  final String fileName;

  /// (label, value) summary pairs.
  final List<(String, String)> summaryLines;

  /// (tool, rentals, billed) rows; empty when no rentals in range.
  final List<(String, String, String)> topToolLines;

  /// Rentals started in range:
  /// [#, customer, tool, start, due/returned, status,
  ///  total, paid, balance]
  final List<List<String>> rentalRows;

  /// Totals over [rentalRows]: ['', '', '', '', '', 'Totals',
  /// total, paid, balance]
  final List<String> totalsRow;
}

ReportExportData buildReportExport({
  required Shop shop,
  required ShopReport report,
  required DateTime generatedAt,
}) {
  final range = report.range;
  final rows = <List<String>>[];
  var totalSum = 0.0;
  var paidSum = 0.0;
  var balanceSum = 0.0;
  for (final rental in report.rentalsInRange) {
    totalSum += rental.totalCharge;
    paidSum += rental.amountPaid;
    balanceSum += rental.balanceDue;
    rows.add([
      rental.displayNumber,
      rental.customerName,
      rental.toolName,
      formatRentalDate(rental.startAt),
      formatRentalDate(rental.returnedAt ?? rental.dueAt),
      rental.status == RentalStatus.returned
          ? 'Returned'
          : rental.isOverdueAt(generatedAt)
          ? 'Overdue'
          : rental.status.label,
      formatInvoiceAmount(rental.totalCharge),
      formatInvoiceAmount(rental.amountPaid),
      formatInvoiceAmount(rental.balanceDue),
    ]);
  }

  return ReportExportData(
    shopName: shop.name.trim().isEmpty ? shop.displayName : shop.name,
    shopPhone: shop.hasPhone ? formatIndianPhone(shop.phone) : '',
    shopEmail: shop.email.trim(),
    periodLabel:
        '${range.label} (${formatRentalDate(range.start)} – '
        '${formatRentalDate(range.endInclusive)})',
    generatedLabel: 'Generated ${formatRentalDate(generatedAt)}',
    fileName: range.fileName,
    summaryLines: [
      ('Collected (payments received)', formatInvoiceAmount(report.collected)),
      ('Billed (returned rentals)', formatInvoiceAmount(report.billed)),
      ('Rentals started', '${report.rentalsStarted}'),
      ('Returns', '${report.returns}'),
      ('Active now', '${report.activeNow}'),
      ('Overdue now', '${report.overdueNow}'),
      (
        'Pending balance (all open)',
        formatInvoiceAmount(report.pendingBalance),
      ),
      (
        'Utilization now',
        '${report.utilizationPercent.round()}% '
            '(${report.rentedTools}/${report.totalTools} tools out)',
      ),
    ],
    topToolLines: [
      for (final tool in report.topTools)
        (
          tool.toolName,
          '${tool.rentalCount}',
          formatInvoiceAmount(tool.billed),
        ),
    ],
    rentalRows: rows,
    totalsRow: [
      '',
      '',
      '',
      '',
      '',
      'Totals',
      formatInvoiceAmount(roundMoney(totalSum)),
      formatInvoiceAmount(roundMoney(paidSum)),
      formatInvoiceAmount(roundMoney(balanceSum)),
    ],
  );
}
