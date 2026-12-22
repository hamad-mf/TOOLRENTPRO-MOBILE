import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/core/theme/app_theme.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/gate_logic.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/dashboard/presentation/screens/more_screen.dart';
import 'package:toolrent_shop/features/inventory/domain/tool_item.dart';
import 'package:toolrent_shop/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:toolrent_shop/features/invoice/data/invoice_pdf.dart';
import 'package:toolrent_shop/features/invoice/domain/invoice_data.dart';
import 'package:toolrent_shop/features/reports/domain/report_logic.dart';
import 'package:toolrent_shop/features/reports/presentation/screens/reports_screen.dart';
import 'package:toolrent_shop/features/rentals/domain/rental.dart';
import 'package:toolrent_shop/features/rentals/presentation/providers/rental_provider.dart';
import 'package:toolrent_shop/features/rentals/presentation/screens/checkout_screen.dart';
import 'package:toolrent_shop/features/rentals/presentation/screens/rental_detail_screen.dart';
import 'package:toolrent_shop/features/shop/presentation/screens/my_shop_screen.dart';

ShopSession session({
  String role = 'shop-admin',
  List<ShopFeature> features = ShopFeature.values,
}) => ShopSession(
  user: AppUser(
    id: 'u1',
    displayName: 'A Very Long Shop Owner Name Here',
    email: 'owner@averylongshopname.example.com',
    roleValue: role,
    shopId: 'shop1',
    active: true,
  ),
  shop: Shop(
    id: 'shop1',
    name: 'A Very Long Power Tool Rental Shop Name',
    slug: 'long-shop',
    systemName: 'Long Shop Rentals',
    maxUsers: 10,
    maxTools: 50,
    active: true,
    features: features,
    currentUsersCount: 3,
    currentToolsCount: 3,
  ),
  settings: PlatformSettings.defaults,
);

final now = DateTime(2026, 12, 22, 12);

Rental rental({
  String id = 'r1',
  int number = 1,
  RentalStatus status = RentalStatus.returned,
  String customerId = 'c1',
  String customerName = 'Ramesh Kumar',
  String toolId = 't1',
  String toolName = 'Bosch Rotary Hammer Drill Machine',
  DateTime? startAt,
  DateTime? dueAt,
  DateTime? returnedAt,
  double totalCharge = 750,
  double amountPaid = 750,
  double balanceDue = 0,
  List<RentalPayment> payments = const [],
}) => Rental(
  id: id,
  rentalNumber: number,
  customerId: customerId,
  customerName: customerName,
  customerPhone: '9876543210',
  toolId: toolId,
  toolName: toolName,
  toolSerial: 'SN-12345',
  dailyRate: 250,
  startAt: startAt ?? DateTime(2026, 12, 20, 10),
  dueAt: dueAt ?? DateTime(2026, 12, 21, 23, 59),
  returnedAt:
      returnedAt ??
      (status == RentalStatus.returned ? DateTime(2026, 12, 22, 11) : null),
  status: status,
  advancePaid: 50,
  totalCharge: totalCharge,
  amountPaid: amountPaid,
  balanceDue: balanceDue,
  paymentStatus: balanceDue > 0 ? PaymentStatus.partial : PaymentStatus.paid,
  payments: payments,
  createdBy: 'Owner',
  createdAt: startAt ?? DateTime(2026, 12, 20, 10),
);

final rentals = [
  // Hamad's Phase 4b test shape: 3 days x ₹250 = 750, 50 advance.
  rental(
    payments: [
      RentalPayment(
        amount: 50,
        at: DateTime(2026, 12, 20, 10),
        note: 'Advance',
      ),
      RentalPayment(amount: 700, at: DateTime(2026, 12, 22, 11)),
    ],
  ),
  rental(
    id: 'r2',
    number: 2,
    status: RentalStatus.active,
    startAt: DateTime(2026, 12, 18, 9),
    dueAt: DateTime(2026, 12, 20, 23, 59),
    totalCharge: 1000,
    amountPaid: 200,
    balanceDue: 800,
    payments: [RentalPayment(amount: 200, at: DateTime(2026, 12, 18, 9))],
  ),
  rental(
    id: 'r3',
    number: 3,
    status: RentalStatus.cancelled,
    totalCharge: 9999,
    amountPaid: 9999,
    payments: [RentalPayment(amount: 9999, at: DateTime(2026, 12, 22, 9))],
  ),
  rental(
    id: 'r4',
    number: 4,
    customerId: 'c2',
    customerName: 'A Very Long Customer Name For Overflow Testing',
    toolId: 't2',
    toolName: 'Generator 5kVA Silent Diesel',
    startAt: DateTime(2026, 11, 1, 9),
    dueAt: DateTime(2026, 11, 3, 23, 59),
    returnedAt: DateTime(2026, 11, 3, 12),
    totalCharge: 3000,
    amountPaid: 3000,
    payments: [RentalPayment(amount: 3000, at: DateTime(2026, 11, 3, 12))],
  ),
];

final tools = [
  const ToolItem(id: 't1', name: 'Drill', dailyRate: 250),
  const ToolItem(
    id: 't2',
    name: 'Generator',
    dailyRate: 1500,
    status: ToolStatus.rented,
  ),
  const ToolItem(id: 't3', name: 'Ladder', dailyRate: 100),
  const ToolItem(
    id: 't4',
    name: 'Mixer',
    dailyRate: 800,
    status: ToolStatus.rented,
  ),
];

Future<void> pumpAt(
  WidgetTester tester,
  Widget child, {
  required Brightness brightness,
  double textScale = 1.0,
  List<dynamic> overrides = const [],
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        theme: brightness == Brightness.light
            ? AppTheme.lightTheme
            : AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

List<dynamic> overrides() => [
  rentalsProvider.overrideWith((ref) => Stream.value(rentals)),
  toolsProvider.overrideWith((ref) => Stream.value(tools)),
  currentShopProvider.overrideWith((ref) => Stream.value(session().shop)),
  platformSettingsProvider.overrideWith(
    (ref) => Stream.value(PlatformSettings.defaults),
  ),
  installedAppVersionProvider.overrideWith((ref) async => '1.0.0+1'),
];

void main() {
  group('report aggregation', () {
    test('today: collected by payment date, billed by return date', () {
      final report = buildReport(
        rentals: rentals,
        tools: tools,
        period: ReportPeriod.today,
        now: now,
      );
      expect(report.collected, 700); // cancelled 9999 excluded
      expect(report.billed, 750);
      expect(report.returns, 1);
      expect(report.rentalsStarted, 0);
    });

    test('30 days includes advance, excludes November', () {
      final report = buildReport(
        rentals: rentals,
        tools: tools,
        period: ReportPeriod.last30Days,
        now: now,
      );
      expect(report.collected, 950); // 50 + 700 + 200
      expect(report.billed, 750);
      expect(report.rentalsStarted, 2);
      expect(report.last30Days.length, 30);
      expect(report.last30Days.last.collected, 700);
      expect(report.last30Days.fold<double>(0, (s, d) => s + d.collected), 950);
    });

    test('this month start and 7-day start', () {
      expect(
        reportPeriodStart(ReportPeriod.thisMonth, now),
        DateTime(2026, 12),
      );
      expect(
        reportPeriodStart(ReportPeriod.last7Days, now),
        DateTime(2026, 12, 16),
      );
      expect(
        reportPeriodStart(ReportPeriod.today, now),
        DateTime(2026, 12, 22),
      );
    });

    test('now figures: active, overdue, pending, utilization', () {
      final report = buildReport(
        rentals: rentals,
        tools: tools,
        period: ReportPeriod.today,
        now: now,
      );
      expect(report.activeNow, 1);
      expect(report.overdueNow, 1);
      expect(report.overdueRentals.single.id, 'r2');
      expect(report.pendingBalance, 800);
      expect(report.pendingRentals.single.id, 'r2');
      expect(report.rentedTools, 2);
      expect(report.totalTools, 4);
      expect(report.utilizationPercent, 50);
    });

    test('top tools/customers by rentals started in period', () {
      final report = buildReport(
        rentals: rentals,
        tools: tools,
        period: ReportPeriod.last30Days,
        now: now,
      );
      expect(report.topTools.first.toolName, contains('Drill'));
      expect(report.topTools.first.rentalCount, 2);
      expect(report.topTools.first.billed, 750);
      expect(report.topCustomers.first.rentalCount, 2);
    });

    test('empty shop reports honest zeros', () {
      final report = buildReport(
        rentals: const [],
        tools: const [],
        period: ReportPeriod.today,
        now: now,
      );
      expect(report.collected, 0);
      expect(report.billed, 0);
      expect(report.utilizationPercent, 0);
      expect(report.topTools, isEmpty);
      expect(report.last30Days.every((d) => d.collected == 0), isTrue);
    });
  });

  group('invoice builder', () {
    test('returned rental invoice lines and filename', () {
      final invoice = buildInvoice(
        rental: rentals.first,
        shop: session().shop,
        supportEmail: 'support@toolrent.com',
        generatedAt: now,
      );
      expect(invoice.title, 'Rental Invoice');
      expect(invoice.isEstimate, isFalse);
      expect(invoice.fileName, 'invoice-000001.pdf');
      final charges = {
        for (final line in invoice.chargeLines) line.label: line.value,
      };
      expect(charges.values, contains('₹750'));
      expect(charges['Balance due'], '₹0');
      expect(invoice.paymentLines.length, 2);
      expect(invoice.footerLines.join(), contains('support@toolrent.com'));
    });

    test('active rental is an estimate', () {
      final invoice = buildInvoice(
        rental: rentals[1],
        shop: session().shop,
        supportEmail: '',
        generatedAt: now,
      );
      expect(invoice.title, 'Rental Estimate');
      expect(invoice.isEstimate, isTrue);
    });

    test('₹ formatting uses Indian grouping', () {
      expect(formatInvoiceAmount(750), '₹750');
      expect(formatInvoiceAmount(100000), '₹1,00,000');
      expect(formatInvoiceAmount(1234.5), '₹1,234.50');
      expect(formatInvoiceAmount(0), '₹0');
    });

    test('PDF renders ₹, •, — and Malayalam without crashing', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const invoice = InvoiceData(
        shopName: 'കേരള ടൂൾസ് • Rentals — Kochi',
        systemName: 'ToolRent',
        title: 'Rental Invoice',
        isEstimate: false,
        fileName: 'invoice-000007.pdf',
        metaLines: [InvoiceLine('Invoice #', '000007', bold: true)],
        customerLines: [
          InvoiceLine('Customer', 'അനീഷ് കുമാർ', bold: true),
          InvoiceLine('Phone', '+91 98765 43210'),
        ],
        toolLines: [InvoiceLine('Tool', 'ഡ്രിൽ മെഷീൻ — Bosch • 13mm')],
        chargeLines: [
          InvoiceLine('Total charge', '₹750', bold: true),
          InvoiceLine('Balance due', '₹0', bold: true),
        ],
        paymentLines: [],
        footerLines: ['Thank you — visit again • ₹'],
      );
      final bytes = await buildInvoicePdf(invoice);
      expect(bytes.length, greaterThan(2000));
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('PDF bytes generate with %PDF header', () async {
      final invoice = buildInvoice(
        rental: rentals.first,
        shop: session().shop,
        supportEmail: 'support@toolrent.com',
        generatedAt: now,
      );
      final bytes = await buildInvoicePdf(invoice);
      expect(bytes.length, greaterThan(500));
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });

  group('gating', () {
    test('reports owner/manager + feature only', () {
      expect(canViewReports(UserRole.shopAdmin, ShopFeature.values), isTrue);
      expect(canViewReports(UserRole.manager, ShopFeature.values), isTrue);
      expect(
        canViewReports(UserRole.counterStaff, ShopFeature.values),
        isFalse,
      );
      expect(canViewReports(UserRole.floorStaff, ShopFeature.values), isFalse);
      expect(
        canViewReports(UserRole.shopAdmin, const [ShopFeature.rentals]),
        isFalse,
      );
    });

    test('invoice needs feature, non-cancelled, rental role', () {
      expect(
        canGenerateInvoice(
          role: UserRole.counterStaff,
          features: ShopFeature.values,
          status: RentalStatus.returned,
        ),
        isTrue,
      );
      expect(
        canGenerateInvoice(
          role: UserRole.floorStaff,
          features: ShopFeature.values,
          status: RentalStatus.returned,
        ),
        isFalse,
      );
      expect(
        canGenerateInvoice(
          role: UserRole.shopAdmin,
          features: const [ShopFeature.rentals],
          status: RentalStatus.returned,
        ),
        isFalse,
      );
      expect(
        canGenerateInvoice(
          role: UserRole.shopAdmin,
          features: ShopFeature.values,
          status: RentalStatus.cancelled,
        ),
        isFalse,
      );
    });
  });

  group('deposit removal', () {
    test('old deposit field in Firestore map is ignored', () {
      final parsed = Rental.fromMap('r9', {
        'customerId': 'c1',
        'toolId': 't1',
        'deposit': 5000,
        'startAt': DateTime(2026, 12, 20),
        'dueAt': DateTime(2026, 12, 21),
        'status': 'active',
      });
      expect(parsed.id, 'r9');
      expect(parsed.balanceDue, 0);
    });

    testWidgets('checkout has advance, no deposit field', (tester) async {
      await pumpAt(
        tester,
        CheckoutScreen(session: session()),
        brightness: Brightness.light,
        overrides: overrides(),
      );
      expect(find.textContaining('Deposit'), findsNothing);
      // Advance field is below the fold in the form; scroll to it.
      await tester.scrollUntilVisible(
        find.text('Advance paid (₹)').first,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Advance paid (₹)'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('screens overflow 360px', () {
    for (final brightness in Brightness.values) {
      testWidgets('reports $brightness', (tester) async {
        await pumpAt(
          tester,
          ReportsScreen(session: session()),
          brightness: brightness,
          overrides: overrides(),
        );
        expect(find.text('Collected'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Pending balances'), 300);
        expect(find.text('Pending balances'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('my shop $brightness', (tester) async {
        await pumpAt(
          tester,
          MyShopScreen(session: session()),
          brightness: brightness,
          overrides: overrides(),
        );
        expect(find.text('Usage & limits'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('App version'), 300);
        expect(find.text('1.0.0+1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('rental detail invoice buttons $brightness', (tester) async {
        await pumpAt(
          tester,
          RentalDetailScreen(session: session(), rentalId: 'r1'),
          brightness: brightness,
          overrides: overrides(),
        );
        await tester.scrollUntilVisible(find.text('Share Invoice'), 300);
        expect(find.text('Share Invoice'), findsOneWidget);
        expect(find.text('Print / Save PDF'), findsOneWidget);
        expect(find.textContaining('Deposit'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('reports + my shop at 1.5x text', (tester) async {
      await pumpAt(
        tester,
        ReportsScreen(session: session()),
        brightness: Brightness.dark,
        textScale: 1.5,
        overrides: overrides(),
      );
      expect(tester.takeException(), isNull);
      await pumpAt(
        tester,
        MyShopScreen(session: session()),
        brightness: Brightness.dark,
        textScale: 1.5,
        overrides: overrides(),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('more screen reports entry gated by role', (tester) async {
      await pumpAt(
        tester,
        Scaffold(body: MoreScreen(session: session())),
        brightness: Brightness.light,
        overrides: overrides(),
      );
      expect(find.text('Reports'), findsOneWidget);
      expect(find.text('My Shop'), findsOneWidget);

      await pumpAt(
        tester,
        Scaffold(
          body: MoreScreen(session: session(role: 'counter-staff')),
        ),
        brightness: Brightness.light,
        overrides: overrides(),
      );
      expect(find.text('Reports'), findsNothing);
      expect(find.text('My Shop'), findsOneWidget);
    });

    testWidgets('invoice button hidden when pdf feature off', (tester) async {
      await pumpAt(
        tester,
        RentalDetailScreen(
          session: session(
            features: const [ShopFeature.rentals, ShopFeature.toolsInventory],
          ),
          rentalId: 'r1',
        ),
        brightness: Brightness.light,
        overrides: overrides(),
      );
      expect(find.text('Share Invoice'), findsNothing);
    });
  });
}
