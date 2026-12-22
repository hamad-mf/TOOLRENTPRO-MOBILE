import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/invoice/data/invoice_pdf.dart';
import 'package:toolrent_shop/features/invoice/domain/invoice_data.dart';
import 'package:toolrent_shop/features/rentals/domain/rental.dart';
import 'package:toolrent_shop/features/reports/data/report_pdf.dart';
import 'package:toolrent_shop/features/reports/domain/report_export.dart';
import 'package:toolrent_shop/features/reports/domain/report_logic.dart';

Shop shop({String phone = '', String email = ''}) => Shop(
  id: 'shop1',
  name: 'Udma Tools Rent',
  slug: 'udma-tools-rent',
  systemName: 'Udma Tools Rent',
  phone: phone,
  phoneNormalized: phone.replaceAll(RegExp(r'[^0-9]'), ''),
  email: email,
  maxUsers: 5,
  maxTools: 50,
  active: true,
  features: ShopFeature.values,
  currentUsersCount: 2,
  currentToolsCount: 3,
);

Rental rental({
  String id = 'r1',
  int number = 1,
  DateTime? startAt,
  DateTime? returnedAt,
  double totalCharge = 750,
  double amountPaid = 750,
  double balanceDue = 0,
  List<RentalPayment> payments = const [],
}) => Rental(
  id: id,
  rentalNumber: number,
  customerId: 'c1',
  customerName: 'Ramesh Kumar',
  customerPhone: '9876543210',
  toolId: 't1',
  toolName: 'Drill Machine',
  dailyRate: 250,
  startAt: startAt ?? DateTime(2026, 12, 20, 10),
  dueAt: DateTime(2026, 12, 23, 23, 59),
  returnedAt: returnedAt ?? DateTime(2026, 12, 22, 11),
  status: RentalStatus.returned,
  totalCharge: totalCharge,
  amountPaid: amountPaid,
  balanceDue: balanceDue,
  payments: payments,
  createdBy: 'Owner',
);

final now = DateTime(2026, 12, 22, 12);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('shop contact model', () {
    test('fromMap reads contact; old docs default empty', () {
      final withContact = Shop.fromMap('s1', {
        'name': 'Shop',
        'phone': '98765 43210',
        'phoneNormalized': '9876543210',
        'email': 'shop@example.com',
      });
      expect(withContact.phone, '98765 43210');
      expect(withContact.email, 'shop@example.com');
      expect(withContact.hasPhone, isTrue);

      final old = Shop.fromMap('s1', {'name': 'Old Shop'});
      expect(old.phone, '');
      expect(old.email, '');
      expect(old.hasPhone, isFalse);
    });

    test('equality includes contact fields', () {
      expect(shop(phone: '9876543210') == shop(phone: '9876543210'), isTrue);
      expect(shop(phone: '9876543210') == shop(), isFalse);
      expect(shop(email: 'a@b.com') == shop(), isFalse);
    });
  });

  group('invoice shop details', () {
    test('header carries formatted mobile and email', () {
      final invoice = buildInvoice(
        rental: rental(),
        shop: shop(phone: '9876543210', email: 'shop@example.com'),
        supportEmail: 'support@toolrent.example',
        generatedAt: now,
      );
      expect(invoice.shopPhone, '+91 98765 43210');
      expect(invoice.shopEmail, 'shop@example.com');
    });

    test('old shop without contact omits header lines', () {
      final invoice = buildInvoice(
        rental: rental(),
        shop: shop(),
        supportEmail: '',
        generatedAt: now,
      );
      expect(invoice.shopPhone, '');
      expect(invoice.shopEmail, '');
    });

    test('invoice PDF generates with shop contact header', () async {
      final invoice = buildInvoice(
        rental: rental(),
        shop: shop(phone: '+91 98765 43210', email: 'shop@example.com'),
        supportEmail: '',
        generatedAt: now,
      );
      final bytes = await buildInvoicePdf(invoice);
      expect(bytes.length, greaterThan(1000));
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });

  group('custom report range', () {
    final rentals = [
      rental(
        id: 'before',
        number: 1,
        startAt: DateTime(2026, 11, 30, 23, 59),
        returnedAt: DateTime(2026, 12, 1, 10),
        payments: [RentalPayment(amount: 100, at: DateTime(2026, 11, 30, 12))],
      ),
      rental(
        id: 'first-day',
        number: 2,
        startAt: DateTime(2026, 12, 1, 0, 0),
        returnedAt: DateTime(2026, 12, 2, 10),
        payments: [RentalPayment(amount: 200, at: DateTime(2026, 12, 1, 0, 0))],
      ),
      rental(
        id: 'last-day',
        number: 3,
        startAt: DateTime(2026, 12, 22, 23, 59),
        returnedAt: DateTime(2026, 12, 22, 23, 59),
        payments: [
          RentalPayment(amount: 300, at: DateTime(2026, 12, 22, 23, 59)),
        ],
      ),
      rental(
        id: 'after',
        number: 4,
        startAt: DateTime(2026, 12, 23, 0, 0),
        returnedAt: DateTime(2026, 12, 23, 10),
        payments: [
          RentalPayment(amount: 400, at: DateTime(2026, 12, 23, 0, 0)),
        ],
      ),
    ];

    test('boundaries inclusive on both end days', () {
      final range = customReportRange(
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 22),
      );
      final report = buildReportForRange(
        rentals: rentals,
        tools: const [],
        range: range,
        now: now,
      );
      expect(report.rentalsStarted, 2); // first-day + last-day
      expect(report.collected, 500); // 200 + 300, edges included
      // 'before' started in Nov but returned 1 Dec — counts here.
      expect(report.returns, 3);
      expect(report.rentalsInRange.map((r) => r.id), ['first-day', 'last-day']);
      expect(range.fileName, 'toolrent-report-20261201-20261222.pdf');
    });

    test('reversed custom range is normalized', () {
      final range = customReportRange(
        DateTime(2026, 12, 22),
        DateTime(2026, 12, 1),
      );
      expect(range.start, DateTime(2026, 12, 1));
      expect(range.endInclusive, DateTime(2026, 12, 22));
    });

    test('preset range ends today inclusive', () {
      final range = reportRangeForPeriod(ReportPeriod.today, now);
      expect(range.contains(DateTime(2026, 12, 22, 23, 59)), isTrue);
      expect(range.contains(DateTime(2026, 12, 23)), isFalse);
      expect(range.contains(DateTime(2026, 12, 21, 23, 59)), isFalse);
    });
  });

  group('report export data + PDF', () {
    test('header, summary, rows and totals', () {
      final report = buildReport(
        rentals: [
          rental(
            payments: [
              RentalPayment(amount: 50, at: DateTime(2026, 12, 20, 10)),
              RentalPayment(amount: 700, at: DateTime(2026, 12, 22, 11)),
            ],
          ),
        ],
        tools: const [],
        period: ReportPeriod.last30Days,
        now: now,
      );
      final data = buildReportExport(
        shop: shop(phone: '9876543210', email: 'shop@example.com'),
        report: report,
        generatedAt: now,
      );
      expect(data.shopName, 'Udma Tools Rent');
      expect(data.shopPhone, '+91 98765 43210');
      expect(data.shopEmail, 'shop@example.com');
      expect(data.periodLabel, contains('30 days'));
      expect(data.fileName, 'toolrent-report-20261123-20261222.pdf');
      expect(data.rentalRows, hasLength(1));
      expect(data.rentalRows.single[0], '#000001');
      expect(data.rentalRows.single[6], '₹750');
      expect(data.totalsRow[5], 'Totals');
      expect(data.totalsRow[6], '₹750');
      expect(data.totalsRow[8], '₹0');
    });

    test('report PDF bytes generate, empty range too', () async {
      final report = buildReport(
        rentals: [rental()],
        tools: const [],
        period: ReportPeriod.last30Days,
        now: now,
      );
      final bytes = await buildReportPdf(
        buildReportExport(
          shop: shop(phone: '9876543210'),
          report: report,
          generatedAt: now,
        ),
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');

      final empty = buildReportForRange(
        rentals: const [],
        tools: const [],
        range: customReportRange(DateTime(2026, 1, 1), DateTime(2026, 1, 31)),
        now: now,
      );
      final emptyBytes = await buildReportPdf(
        buildReportExport(shop: shop(), report: empty, generatedAt: now),
      );
      expect(String.fromCharCodes(emptyBytes.take(4)), '%PDF');
    });
  });
}
