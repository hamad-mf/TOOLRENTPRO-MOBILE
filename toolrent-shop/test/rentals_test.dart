import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/core/theme/app_theme.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/gate_logic.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/customers/data/customer_repository.dart';
import 'package:toolrent_shop/features/customers/domain/customer.dart';
import 'package:toolrent_shop/features/customers/presentation/providers/customer_provider.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:toolrent_shop/features/inventory/domain/tool_item.dart';
import 'package:toolrent_shop/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:toolrent_shop/features/rentals/data/rental_repository.dart';
import 'package:toolrent_shop/features/rentals/domain/rental.dart';
import 'package:toolrent_shop/features/rentals/domain/rental_logic.dart';
import 'package:toolrent_shop/features/rentals/presentation/providers/rental_provider.dart';
import 'package:toolrent_shop/features/rentals/presentation/screens/checkout_screen.dart';
import 'package:toolrent_shop/features/rentals/presentation/screens/rental_detail_screen.dart';
import 'package:toolrent_shop/features/rentals/presentation/screens/rentals_screen.dart';
import 'package:toolrent_shop/features/rentals/presentation/screens/return_screen.dart';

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
    systemName: '',
    maxUsers: 10,
    maxTools: 50,
    active: true,
    features: features,
    currentUsersCount: 3,
    currentToolsCount: 3,
  ),
  settings: PlatformSettings.defaults,
);

final now = DateTime(2026, 12, 22, 10, 30);

Rental rental({
  String id = 'r1',
  int number = 1,
  RentalStatus status = RentalStatus.active,
  DateTime? startAt,
  DateTime? dueAt,
  double balanceDue = 0,
  double amountPaid = 0,
  double totalCharge = 500,
  String customerName = 'Ramesh Kumar',
  String toolName = 'Bosch Rotary Hammer Drill Machine',
}) => Rental(
  id: id,
  rentalNumber: number,
  customerId: 'c1',
  customerName: customerName,
  customerPhone: '9876543210',
  toolId: 't1',
  toolName: toolName,
  toolSerial: 'SN-12345',
  dailyRate: 500,
  startAt: startAt ?? DateTime(2026, 12, 21, 10),
  dueAt: dueAt ?? DateTime(2026, 12, 23, 23, 59),
  status: status,
  deposit: 1000,
  advancePaid: amountPaid,
  totalCharge: totalCharge,
  amountPaid: amountPaid,
  balanceDue: balanceDue,
  paymentStatus: paymentStatusFor(
    totalCharge: totalCharge,
    amountPaid: amountPaid,
  ),
  createdBy: 'Owner',
  createdAt: DateTime(2026, 12, 21, 10),
);

final rentals = [
  rental(balanceDue: 500),
  rental(
    id: 'r2',
    number: 2,
    startAt: DateTime(2026, 12, 18, 9),
    dueAt: DateTime(2026, 12, 20, 23, 59),
    balanceDue: 1500,
    totalCharge: 1500,
    customerName: 'A Very Long Customer Name For Overflow',
  ),
  rental(
    id: 'r3',
    number: 3,
    status: RentalStatus.booked,
    startAt: DateTime(2026, 12, 25, 9),
    dueAt: DateTime(2026, 12, 27, 23, 59),
  ),
  rental(id: 'r4', number: 4, status: RentalStatus.returned, amountPaid: 500),
];

final tools = [
  const ToolItem(
    id: 't1',
    name: 'Bosch Rotary Hammer Drill Machine',
    serialNumber: 'SN-12345',
    brand: 'Bosch',
    model: 'GBH 2-26',
    dailyRate: 500,
  ),
  const ToolItem(
    id: 't2',
    name: 'Generator 5kVA',
    dailyRate: 1500,
    status: ToolStatus.rented,
  ),
];

final customers = [
  const Customer(
    id: 'c1',
    name: 'Ramesh Kumar',
    phone: '9876543210',
    phoneNormalized: '9876543210',
  ),
  const Customer(
    id: 'c2',
    name: 'Inactive Customer',
    phone: '8765432109',
    phoneNormalized: '8765432109',
    active: false,
  ),
];

class FakeRentalRepository implements RentalRepository {
  Rental? createdDraft;
  String? returnedId;
  double? paymentAmount;

  @override
  Stream<List<Rental>> watchRentals(String shopId) => Stream.value(rentals);

  @override
  Future<Rental> createRental(
    String shopId,
    Rental draft, {
    required String createdBy,
  }) async {
    createdDraft = draft;
    return rental(id: 'new', number: 5);
  }

  @override
  Future<void> activateRental(
    String shopId,
    Rental rental, {
    required String updatedBy,
  }) async {}

  @override
  Future<void> cancelRental(
    String shopId,
    Rental rental, {
    required String cancelledBy,
  }) async {}

  @override
  Future<ChargeBreakdown> returnRental(
    String shopId,
    Rental rental, {
    required DateTime returnedAt,
    required double otherCharges,
    required double collectedNow,
    required ToolStatus toolNextStatus,
    required ToolCondition condition,
    required String returnedBy,
  }) async {
    returnedId = rental.id;
    return calculateCharge(
      startAt: rental.startAt,
      endAt: returnedAt,
      dailyRate: rental.dailyRate,
      otherCharges: otherCharges,
      amountPaid: rental.amountPaid + collectedNow,
    );
  }

  @override
  Future<void> recordPayment(
    String shopId,
    Rental rental, {
    required double amount,
    String note = '',
    required String receivedBy,
  }) async {
    paymentAmount = amount;
  }
}

class FakeCustomerRepository implements CustomerRepository {
  Customer? created;
  bool duplicate = false;

  @override
  Stream<List<Customer>> watchCustomers(String shopId) =>
      Stream.value(customers);

  @override
  Future<String> createCustomer(
    String shopId,
    Customer customer, {
    required String createdBy,
  }) async {
    if (duplicate) {
      throw const CustomerException(
        'This phone number is already registered to Ramesh Kumar. '
        'Open that customer instead of creating a duplicate.',
      );
    }
    created = customer;
    return 'c-new';
  }

  @override
  Future<void> updateCustomer(
    String shopId,
    Customer customer, {
    required String updatedBy,
  }) async {}

  @override
  Future<void> setCustomerActive(
    String shopId,
    String customerId, {
    required bool active,
    required String updatedBy,
  }) async {}

  @override
  Future<void> deleteCustomer(String shopId, Customer customer) async {}
}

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

List<dynamic> rentalOverrides({FakeCustomerRepository? customerRepo}) => [
  rentalRepositoryProvider.overrideWithValue(FakeRentalRepository()),
  rentalsProvider.overrideWith((ref) => Stream.value(rentals)),
  toolsProvider.overrideWith((ref) => Stream.value(tools)),
  customerRepositoryProvider.overrideWithValue(
    customerRepo ?? FakeCustomerRepository(),
  ),
  customersProvider.overrideWith((ref) => Stream.value(customers)),
];

void main() {
  group('billed days', () {
    test('same-day return bills 1 day', () {
      expect(
        billedDays(DateTime(2026, 12, 22, 9), DateTime(2026, 12, 22, 18)),
        1,
      );
    });

    test('today to tomorrow bills 1, multi-day counts calendar days', () {
      expect(
        billedDays(DateTime(2026, 12, 22, 23), DateTime(2026, 12, 23, 1)),
        1,
      );
      expect(
        billedDays(DateTime(2026, 12, 22, 10), DateTime(2026, 12, 25, 10)),
        3,
      );
      expect(billedDays(DateTime(2026, 12, 30), DateTime(2027, 1, 2)), 3);
    });

    test('end before start still floors at 1', () {
      expect(billedDays(DateTime(2026, 12, 25), DateTime(2026, 12, 22)), 1);
    });
  });

  group('charge calculation', () {
    test('days x rate, no discount', () {
      final bill = calculateCharge(
        startAt: DateTime(2026, 12, 20),
        endAt: DateTime(2026, 12, 23),
        dailyRate: 500,
      );
      expect(bill.days, 3);
      expect(bill.baseCharge, 1500);
      expect(bill.totalCharge, 1500);
      expect(bill.balanceDue, 1500);
      expect(bill.paymentStatus, PaymentStatus.unpaid);
    });

    test('discount and other charges', () {
      final bill = calculateCharge(
        startAt: DateTime(2026, 12, 20),
        endAt: DateTime(2026, 12, 22),
        dailyRate: 500,
        discount: 200,
        otherCharges: 350,
      );
      expect(bill.totalCharge, 1150); // 1000 - 200 + 350
    });

    test('discount larger than charge floors at zero', () {
      final bill = calculateCharge(
        startAt: DateTime(2026, 12, 22),
        endAt: DateTime(2026, 12, 22),
        dailyRate: 300,
        discount: 500,
      );
      expect(bill.totalCharge, 0);
      expect(bill.balanceDue, 0);
      expect(bill.paymentStatus, PaymentStatus.paid);
    });

    test('advance partial payment', () {
      final bill = calculateCharge(
        startAt: DateTime(2026, 12, 20),
        endAt: DateTime(2026, 12, 22),
        dailyRate: 500,
        amountPaid: 400,
      );
      expect(bill.balanceDue, 600);
      expect(bill.paymentStatus, PaymentStatus.partial);
    });

    test('full payment and excess paid', () {
      final paid = calculateCharge(
        startAt: DateTime(2026, 12, 22),
        endAt: DateTime(2026, 12, 23),
        dailyRate: 500,
        amountPaid: 500,
      );
      expect(paid.paymentStatus, PaymentStatus.paid);
      expect(paid.balanceDue, 0);
      expect(paid.excessPaid, 0);

      final excess = calculateCharge(
        startAt: DateTime(2026, 12, 22),
        endAt: DateTime(2026, 12, 23),
        dailyRate: 500,
        amountPaid: 800,
      );
      expect(excess.balanceDue, 0);
      expect(excess.excessPaid, 300);
    });

    test('paise rounding', () {
      final bill = calculateCharge(
        startAt: DateTime(2026, 12, 22),
        endAt: DateTime(2026, 12, 25),
        dailyRate: 333.33,
        discount: 0.005,
      );
      expect(bill.baseCharge, 999.99);
      expect(bill.totalCharge, 999.98);
      expect(roundMoney(10.124), 10.12);
      expect(roundMoney(10.126), 10.13);
    });

    test('overpay guard', () {
      expect(validateCollection(500, 500), isNull);
      expect(validateCollection(499.99, 500), isNull);
      expect(validateCollection(500.01, 500), isNotNull);
      expect(validateCollection(0, 500), isNotNull);
      expect(validateCollection(-10, 500), isNotNull);
      expect(validateCollection(100, 0), isNotNull);
    });

    test('money parsing', () {
      expect(parseMoney('500'), 500);
      expect(parseMoney('1,500.50'), 1500.50);
      expect(parseMoney('₹500'), 500);
      expect(parseMoney(''), 0);
      expect(parseMoney('', emptyAsZero: false), isNull);
      expect(parseMoney('abc'), isNull);
      expect(parseMoney('-5'), isNull);
    });
  });

  group('status, overdue, filter', () {
    test('overdue derived from active + past due', () {
      expect(rentals[1].isOverdueAt(now), isTrue);
      expect(rentals[1].overdueDaysAt(now), 2);
      expect(rentalStatusLabel(rentals[1], now), 'Overdue');
      expect(dueBadgeLabel(rentals[1], now), 'Overdue 2d');
      expect(rentals[0].isOverdueAt(now), isFalse);
      expect(dueBadgeLabel(rentals[0], now), 'Due 23 Dec 2026');
      final dueToday = rental(dueAt: DateTime(2026, 12, 22, 23, 59));
      expect(dueBadgeLabel(dueToday, now), 'Due today');
      // Booked/returned are never overdue.
      expect(rentals[2].isOverdueAt(now), isFalse);
      expect(dueBadgeLabel(rentals[3], now), isNull);
    });

    test('filters and search', () {
      List<String> ids(RentalFilter f, [String q = '']) => filterRentals(
        rentals,
        filter: f,
        query: q,
        now: now,
      ).map((r) => r.id).toList();
      expect(ids(RentalFilter.active), containsAll(['r1', 'r2']));
      expect(ids(RentalFilter.overdue), ['r2']);
      expect(ids(RentalFilter.booked), ['r3']);
      expect(ids(RentalFilter.returned), ['r4']);
      expect(ids(RentalFilter.all).length, 4);
      expect(ids(RentalFilter.all, 'ramesh'), contains('r1'));
      expect(ids(RentalFilter.all, '#000002'), ['r2']);
      expect(ids(RentalFilter.all, '98765').length, 4);
      expect(ids(RentalFilter.all, 'generator'), isEmpty);
    });

    test('outstanding excludes cancelled', () {
      final withCancelled = [
        ...rentals,
        rental(
          id: 'r5',
          number: 5,
          status: RentalStatus.cancelled,
          balanceDue: 999,
        ),
      ];
      expect(totalOutstanding(withCancelled), 2000);
      expect(overdueCount(rentals, now), 1);
    });

    test('display number pads to 6', () {
      expect(rental(number: 42).displayNumber, '#000042');
      expect(rental(number: 1234567).displayNumber, '#1234567');
    });
  });

  group('role matrix', () {
    test('owner/manager/counter process, floor never', () {
      for (final role in [
        UserRole.shopAdmin,
        UserRole.manager,
        UserRole.counterStaff,
      ]) {
        expect(canProcessRentals(role), isTrue);
      }
      expect(canProcessRentals(UserRole.floorStaff), isFalse);
      expect(canProcessRentals(UserRole.superAdmin), isFalse);
    });

    test('discount and cancel-active are owner/manager only', () {
      expect(canGiveDiscount(UserRole.shopAdmin), isTrue);
      expect(canGiveDiscount(UserRole.manager), isTrue);
      expect(canGiveDiscount(UserRole.counterStaff), isFalse);
      expect(canCancelActiveRental(UserRole.counterStaff), isFalse);
      expect(canCancelBooking(UserRole.counterStaff), isTrue);
      expect(canCancelBooking(UserRole.floorStaff), isFalse);
    });

    test('nav: rentals tab needs feature, floor excluded', () {
      expect(
        visibleTabs(role: UserRole.counterStaff, features: ShopFeature.values),
        contains(ShopTab.rentals),
      );
      expect(
        visibleTabs(role: UserRole.floorStaff, features: ShopFeature.values),
        isNot(contains(ShopTab.rentals)),
      );
      // Customers OFF + Rentals ON: rentals tab still there.
      final noCustomers = visibleTabs(
        role: UserRole.shopAdmin,
        features: const [ShopFeature.toolsInventory, ShopFeature.rentals],
      );
      expect(noCustomers, contains(ShopTab.rentals));
      expect(noCustomers, isNot(contains(ShopTab.customers)));
    });
  });

  group('rental screens overflow', () {
    for (final brightness in Brightness.values) {
      testWidgets('rentals list 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          Scaffold(body: RentalsScreen(session: session())),
          brightness: brightness,
          overrides: rentalOverrides(),
        );
        expect(find.text('New Rental'), findsOneWidget);
        expect(find.textContaining('active'), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('checkout 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          CheckoutScreen(session: session(), initialTool: tools.first),
          brightness: brightness,
          overrides: rentalOverrides(),
        );
        expect(find.text('New Rental'), findsOneWidget);
        expect(find.text('Bosch Rotary Hammer Drill Machine'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pump();
        expect(find.text('Estimate'), findsOneWidget);
        expect(find.text('Rent Out Tool'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('rental detail 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          RentalDetailScreen(session: session(), rentalId: 'r2'),
          brightness: brightness,
          overrides: rentalOverrides(),
        );
        expect(find.textContaining('#000002'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -700));
        await tester.pump();
        expect(find.text('Return Tool'), findsOneWidget);
        expect(find.textContaining('Record Payment'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('return screen 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          ReturnScreen(session: session(), rental: rentals.first),
          brightness: brightness,
          overrides: rentalOverrides(),
        );
        expect(find.textContaining('Return #000001'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -700));
        await tester.pump();
        expect(find.text('Bill summary'), findsOneWidget);
        expect(find.text('Confirm Return'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('rentals list large text 1.5x', (tester) async {
      await pumpAt(
        tester,
        Scaffold(body: RentalsScreen(session: session())),
        brightness: Brightness.light,
        textScale: 1.5,
        overrides: rentalOverrides(),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('counter staff: no discount field at checkout', (tester) async {
      await pumpAt(
        tester,
        CheckoutScreen(
          session: session(role: 'counter-staff'),
          initialTool: tools.first,
        ),
        brightness: Brightness.light,
        overrides: rentalOverrides(),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pump();
      expect(find.text('Discount (₹)'), findsNothing);
      expect(find.text('Rent Out Tool'), findsOneWidget);
    });

    testWidgets('add-customer popup: name+mobile only, validation', (
      tester,
    ) async {
      final repo = FakeCustomerRepository();
      await pumpAt(
        tester,
        Scaffold(body: AddCustomerDialog(session: session())),
        brightness: Brightness.light,
        overrides: rentalOverrides(customerRepo: repo),
      );
      expect(find.text('Full name *'), findsOneWidget);
      expect(find.text('Mobile number *'), findsOneWidget);
      expect(find.textContaining('Aadhaar'), findsNothing);
      // Empty save shows validation, creates nothing.
      await tester.tap(find.text('Add & Select'));
      await tester.pump();
      expect(find.text('Enter the customer name'), findsOneWidget);
      expect(repo.created, isNull);
      // Valid save creates with only name+mobile.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name *'),
        'New Person',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mobile number *'),
        '98765 00000',
      );
      await tester.tap(find.text('Add & Select'));
      await tester.pump();
      expect(repo.created?.name, 'New Person');
      expect(repo.created?.phoneNormalized, '9876500000');
      expect(repo.created?.email, '');
      expect(tester.takeException(), isNull);
    });

    testWidgets('add-customer popup: duplicate phone error stays open', (
      tester,
    ) async {
      final repo = FakeCustomerRepository()..duplicate = true;
      await pumpAt(
        tester,
        Scaffold(body: AddCustomerDialog(session: session())),
        brightness: Brightness.dark,
        overrides: rentalOverrides(customerRepo: repo),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name *'),
        'Copy Cat',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mobile number *'),
        '9876543210',
      );
      await tester.tap(find.text('Add & Select'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.textContaining('already registered to Ramesh'),
        findsOneWidget,
      );
      expect(find.text('Add Customer'), findsOneWidget);
    });

    testWidgets('dashboard: customers card hidden when feature OFF', (
      tester,
    ) async {
      final noCustomers = session(
        features: const [ShopFeature.toolsInventory, ShopFeature.rentals],
      );
      await pumpAt(
        tester,
        Scaffold(body: DashboardScreen(session: noCustomers)),
        brightness: Brightness.light,
        overrides: [
          ...rentalOverrides(),
          dashboardCountsProvider.overrideWith(
            (ref) async => const DashboardCounts(
              totalTools: 2,
              availableTools: 1,
              rentedTools: 1,
              customers: 2,
              activeRentals: 2,
            ),
          ),
        ],
      );
      expect(find.text('Customers'), findsNothing);
      expect(find.text('Recent Rentals'), findsOneWidget);
      expect(find.textContaining('overdue'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
