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
import 'package:toolrent_shop/features/customers/domain/customer_logic.dart';
import 'package:toolrent_shop/features/customers/presentation/providers/customer_provider.dart';
import 'package:toolrent_shop/features/customers/presentation/screens/customer_detail_screen.dart';
import 'package:toolrent_shop/features/customers/presentation/screens/customer_form_screen.dart';
import 'package:toolrent_shop/features/customers/presentation/screens/customers_screen.dart';

ShopSession session({String role = 'shop-admin'}) => ShopSession(
  user: AppUser(
    id: 'u1',
    displayName: 'A Very Long Shop Owner Name Here',
    email: 'owner@averylongshopname.example.com',
    roleValue: role,
    shopId: 'shop1',
    active: true,
  ),
  shop: const Shop(
    id: 'shop1',
    name: 'A Very Long Power Tool Rental Shop Name',
    slug: 'long-shop',
    systemName: '',
    maxUsers: 10,
    maxTools: 50,
    active: true,
    features: ShopFeature.values,
    currentUsersCount: 3,
    currentToolsCount: 3,
  ),
  settings: PlatformSettings.defaults,
);

final customers = [
  Customer(
    id: 'c1',
    name: 'Ramesh Kumar',
    phone: '+91 98765 43210',
    phoneNormalized: '9876543210',
    email: 'ramesh@example.com',
    address: 'MG Road, Thrissur, Kerala 680001',
    idType: CustomerIdType.aadhaar,
    idNumber: '1234 5678 9012',
    notes: 'Regular customer, pays on time',
    createdAt: DateTime(2026, 12, 1),
  ),
  const Customer(
    id: 'c2',
    name: 'A Very Long Customer Name For Overflow Testing',
    phone: '8765432109',
    phoneNormalized: '8765432109',
    idType: CustomerIdType.drivingLicence,
    idNumber: 'KL-08-2020-1234567',
    active: false,
  ),
  const Customer(
    id: 'c3',
    name: 'Priya Nair',
    phone: '7654321098',
    phoneNormalized: '7654321098',
  ),
];

class FakeCustomerRepository implements CustomerRepository {
  Customer? created;
  String? deletedId;

  @override
  Stream<List<Customer>> watchCustomers(String shopId) =>
      Stream.value(customers);

  @override
  Stream<List<CustomerRental>> watchCustomerRentals(
    String shopId,
    String customerId,
  ) => Stream.value(const []);

  @override
  Future<void> createCustomer(
    String shopId,
    Customer customer, {
    required String createdBy,
  }) async {
    created = customer;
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
  Future<void> deleteCustomer(String shopId, Customer customer) async {
    deletedId = customer.id;
  }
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

List<dynamic> customerOverrides() => [
  customerRepositoryProvider.overrideWithValue(FakeCustomerRepository()),
  customersProvider.overrideWith((ref) => Stream.value(customers)),
  customerRentalsProvider.overrideWith(
    (ref, customerId) => Stream.value(const <CustomerRental>[]),
  ),
];

void main() {
  group('role matrix', () {
    test('owner/manager/counter view and edit, floor never', () {
      for (final role in [
        UserRole.shopAdmin,
        UserRole.manager,
        UserRole.counterStaff,
      ]) {
        expect(canViewCustomers(role), isTrue);
        expect(canEditCustomers(role), isTrue);
      }
      expect(canViewCustomers(UserRole.floorStaff), isFalse);
      expect(canEditCustomers(UserRole.floorStaff), isFalse);
      expect(canViewCustomers(UserRole.superAdmin), isFalse);
    });

    test('only owner/manager delete; counter deactivates', () {
      expect(canDeleteCustomers(UserRole.shopAdmin), isTrue);
      expect(canDeleteCustomers(UserRole.manager), isTrue);
      expect(canDeleteCustomers(UserRole.counterStaff), isFalse);
      expect(canDeleteCustomers(UserRole.floorStaff), isFalse);
    });

    test('nav hides customers tab from floor staff', () {
      final floor = visibleTabs(
        role: UserRole.floorStaff,
        features: ShopFeature.values,
      );
      expect(floor, isNot(contains(ShopTab.customers)));
      final counter = visibleTabs(
        role: UserRole.counterStaff,
        features: ShopFeature.values,
      );
      expect(counter, contains(ShopTab.customers));
    });
  });

  group('phone handling', () {
    test('normalizes Indian formats to 10 digits', () {
      expect(normalizeIndianPhone('9876543210'), '9876543210');
      expect(normalizeIndianPhone('+91 98765 43210'), '9876543210');
      expect(normalizeIndianPhone('919876543210'), '9876543210');
      expect(normalizeIndianPhone('098765 43210'), '9876543210');
      expect(normalizeIndianPhone('+91-98765-43210'), '9876543210');
    });

    test('rejects invalid numbers', () {
      expect(normalizeIndianPhone('1234567890'), isNull); // starts 1
      expect(normalizeIndianPhone('5876543210'), isNull); // starts 5
      expect(normalizeIndianPhone('987654321'), isNull); // 9 digits
      expect(normalizeIndianPhone('98765432109'), isNull); // 11, no 0
      expect(normalizeIndianPhone(''), isNull);
      expect(normalizeIndianPhone(null), isNull);
      expect(normalizeIndianPhone('abcdefghij'), isNull);
    });

    test('formats for display', () {
      expect(formatIndianPhone('9876543210'), '+91 98765 43210');
      expect(formatIndianPhone('+919876543210'), '+91 98765 43210');
    });

    test('validation messages', () {
      expect(validateCustomerPhone(''), isNotNull);
      expect(validateCustomerPhone('12345'), isNotNull);
      expect(validateCustomerPhone('98765 43210'), isNull);
      expect(validateCustomerName(''), isNotNull);
      expect(validateCustomerName('Ramesh'), isNull);
      expect(validateCustomerEmail(''), isNull); // optional
      expect(validateCustomerEmail('not-an-email'), isNotNull);
      expect(validateCustomerEmail('a@b.com'), isNull);
    });
  });

  group('masking, duplicate, filter', () {
    test('ID number masked to last 4', () {
      expect(maskIdNumber('1234 5678 9012'), '•••• •••• 9012');
      expect(maskIdNumber('KL-08-2020-1234567'), '•••• •••• 4567');
      expect(maskIdNumber('1234'), '••••');
      expect(maskIdNumber(''), '');
    });

    test('duplicate found by normalized phone, self excluded', () {
      final dup = findDuplicateByPhone(customers, '9876543210');
      expect(dup?.id, 'c1');
      expect(
        findDuplicateByPhone(customers, '9876543210', excludeId: 'c1'),
        isNull,
      );
      expect(findDuplicateByPhone(customers, '9999999999'), isNull);
      expect(duplicatePhoneMessage(customers.first), contains('Ramesh Kumar'));
    });

    test('search by name, phone digits, email; status filter', () {
      expect(filterCustomers(customers, query: 'ramesh').single.id, 'c1');
      expect(filterCustomers(customers, query: '98765').single.id, 'c1');
      expect(filterCustomers(customers, query: 'priya').single.id, 'c3');
      expect(
        filterCustomers(
          customers,
          status: CustomerStatusFilter.active,
        ).map((c) => c.id),
        ['c3', 'c1'], // name-sorted
      );
      expect(
        filterCustomers(
          customers,
          status: CustomerStatusFilter.inactive,
        ).single.id,
        'c2',
      );
      expect(filterCustomers(customers, query: 'zzz'), isEmpty);
    });
  });

  group('customer screens overflow', () {
    for (final brightness in Brightness.values) {
      testWidgets('customers list 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          Scaffold(body: CustomersScreen(session: session())),
          brightness: brightness,
          overrides: customerOverrides(),
        );
        expect(find.text('Ramesh Kumar'), findsOneWidget);
        expect(find.text('Customers 3 (2 active)'), findsOneWidget);
        expect(find.textContaining('•••• 9012'), findsOneWidget);
        // Full ID number must never show in the list.
        expect(find.textContaining('1234 5678'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('customer form 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          CustomerFormScreen(session: session(), customer: customers.first),
          brightness: brightness,
          overrides: customerOverrides(),
        );
        expect(find.text('Full name *'), findsOneWidget);
        expect(find.text('Phone (mobile) *'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pump();
        expect(find.text('Active customer'), findsOneWidget);
        expect(find.text('Save Customer'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('customer detail 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          CustomerDetailScreen(session: session(), customerId: 'c1'),
          brightness: brightness,
          overrides: customerOverrides(),
        );
        expect(find.text('Ramesh Kumar'), findsOneWidget);
        expect(find.text('Call'), findsOneWidget);
        expect(find.text('WhatsApp'), findsOneWidget);
        expect(find.textContaining('•••• 9012'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pump();
        expect(find.text('Rental history'), findsOneWidget);
        expect(find.text('No rentals yet'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('customers list large text 1.5x', (tester) async {
      await pumpAt(
        tester,
        Scaffold(body: CustomersScreen(session: session())),
        brightness: Brightness.light,
        textScale: 1.5,
        overrides: customerOverrides(),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('counter staff: add/edit yes, delete no', (tester) async {
      final counter = session(role: 'counter-staff');
      await pumpAt(
        tester,
        Scaffold(body: CustomersScreen(session: counter)),
        brightness: Brightness.light,
        overrides: customerOverrides(),
      );
      expect(find.text('Add Customer'), findsOneWidget);

      await pumpAt(
        tester,
        CustomerDetailScreen(session: counter, customerId: 'c1'),
        brightness: Brightness.light,
        overrides: customerOverrides(),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pump();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Deactivate'), findsOneWidget);
      expect(find.text('Delete customer'), findsNothing);
    });

    testWidgets('floor staff sees no Add Customer', (tester) async {
      final floor = session(role: 'floor-staff');
      await pumpAt(
        tester,
        Scaffold(body: CustomersScreen(session: floor)),
        brightness: Brightness.light,
        overrides: customerOverrides(),
      );
      expect(find.text('Add Customer'), findsNothing);
    });
  });
}
