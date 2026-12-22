import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/app.dart';
import 'package:toolrent_shop/core/support_contact.dart';
import 'package:toolrent_shop/core/theme/app_theme.dart';
import 'package:toolrent_shop/features/auth/data/auth_repository.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/gate_logic.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/auth/domain/subscription_logic.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/auth/presentation/screens/maintenance_screen.dart';
import 'package:toolrent_shop/features/auth/presentation/screens/payment_due_screen.dart';
import 'package:toolrent_shop/features/auth/presentation/widgets/force_update_dialog.dart';
import 'package:toolrent_shop/features/auth/presentation/widgets/subscription_banner.dart';
import 'package:toolrent_shop/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:toolrent_shop/features/rentals/presentation/providers/rental_provider.dart';

const profile = AppUser(
  id: 'u1',
  displayName: 'Owner',
  email: 'owner@example.com',
  roleValue: 'shop-admin',
  shopId: 'shop1',
  active: true,
);

Shop shopWith({int? dueDay, List<String> paid = const []}) => Shop(
  id: 'shop1',
  name: 'Test Shop',
  slug: 'test-shop',
  systemName: '',
  maxUsers: 5,
  maxTools: 50,
  active: true,
  features: ShopFeature.values,
  currentUsersCount: 1,
  currentToolsCount: 0,
  subscriptionDueDay: dueDay,
  subscriptionPaidMonths: paid,
);

PlatformSettings settings({bool maintenance = false, String version = ''}) =>
    PlatformSettings(
      platformName: 'ToolRent Pro',
      supportEmail: 'support@toolrent.com',
      maintenanceMode: maintenance,
      shopAppVersion: version,
      shopAppUpdateUrl:
          'https://play.google.com/store/apps/details?id=com.toolrent.shop',
    );

class FakeAuthRepository implements AuthRepository {
  bool signedOut = false;

  @override
  Stream<User?> authStateChanges() => Stream.value(null);

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> signOut() async => signedOut = true;

  @override
  Stream<AppUser?> watchProfile(String uid) => Stream.value(profile);

  @override
  Stream<Shop?> watchShop(String shopId) => Stream.value(shopWith());

  @override
  Stream<PlatformSettings> watchSettings() => Stream.value(settings());

  @override
  Future<DashboardCounts> fetchCounts(String shopId) async =>
      const DashboardCounts();
}

Future<void> pumpGate(
  WidgetTester tester, {
  required Stream<Shop?> shopStream,
  required DateTime today,
  Stream<PlatformSettings>? settingsStream,
  FakeAuthRepository? repo,
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
  DateTime Function()? todayFn,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo ?? FakeAuthRepository()),
        currentProfileProvider.overrideWith((ref) => Stream.value(profile)),
        currentShopProvider.overrideWith((ref) => shopStream),
        platformSettingsProvider.overrideWith(
          (ref) => settingsStream ?? Stream.value(settings()),
        ),
        installedAppVersionProvider.overrideWith((ref) async => '1.0.0+1'),
        todayFn != null
            ? todayProvider.overrideWith((ref) => todayFn())
            : todayProvider.overrideWithValue(today),
        dashboardCountsProvider.overrideWith(
          (ref) async => const DashboardCounts(),
        ),
        rentalsProvider.overrideWith((ref) => Stream.value(const [])),
        toolsProvider.overrideWith((ref) => Stream.value(const [])),
      ],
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
        home: const SignedInGate(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 300));
}

SubscriptionStatus status({
  int? dueDay = 10,
  List<String> paid = const ['2026-12'],
  required DateTime today,
}) => subscriptionStatus(dueDay: dueDay, paidMonths: paid, today: today);

void main() {
  group('subscriptionStatus', () {
    test('monthKey formats YYYY-MM with zero padding', () {
      expect(monthKey(DateTime(2027, 1, 15)), '2027-01');
      expect(monthKey(DateTime(2026, 12, 31)), '2026-12');
    });

    test('disabled when due day null or out of range (fail open)', () {
      for (final dueDay in <int?>[null, 0, -1, 32, 99]) {
        final s = status(
          dueDay: dueDay,
          paid: const [],
          today: DateTime(2027, 1, 20),
        );
        expect(s.phase, SubscriptionPhase.disabled, reason: '$dueDay');
        expect(s.dueDate, isNull);
        expect(s.blockDate, isNull);
        expect(s.monthKey, isNull);
        expect(s.isBlocked, isFalse);
        expect(s.showsBanner, isFalse);
      }
    });

    test('before banner window is ok', () {
      // Due 10 Jan; banner starts 5 Jan.
      final s = status(today: DateTime(2027, 1, 4));
      expect(s.phase, SubscriptionPhase.ok);
      expect(s.dueDate, DateTime(2027, 1, 10));
      expect(s.blockDate, DateTime(2027, 1, 14));
      expect(s.monthKey, '2027-01');
    });

    test('banner window is due-5 through due date inclusive', () {
      for (final day in [5, 6, 9, 10]) {
        final s = status(today: DateTime(2027, 1, day));
        expect(s.phase, SubscriptionPhase.bannerDue, reason: 'Jan $day');
        expect(s.dueDate, DateTime(2027, 1, 10));
        expect(s.showsBanner, isTrue);
      }
    });

    test('grace window is due+1 through due+3', () {
      for (final day in [11, 12, 13]) {
        final s = status(today: DateTime(2027, 1, day));
        expect(
          s.phase,
          SubscriptionPhase.bannerOverdueGrace,
          reason: 'Jan $day',
        );
        expect(s.blockDate, DateTime(2027, 1, 14));
        expect(s.showsBanner, isTrue);
        expect(s.isBlocked, isFalse);
      }
    });

    test('blocked from due+4: due 2nd blocks on the 6th', () {
      final grace = status(dueDay: 2, today: DateTime(2027, 1, 5));
      expect(grace.phase, SubscriptionPhase.bannerOverdueGrace);
      final blocked = status(dueDay: 2, today: DateTime(2027, 1, 6));
      expect(blocked.phase, SubscriptionPhase.blocked);
      expect(blocked.dueDate, DateTime(2027, 1, 2));
      expect(blocked.blockDate, DateTime(2027, 1, 6));
      expect(blocked.monthKey, '2027-01');
      expect(blocked.isBlocked, isTrue);
      // Still blocked later in the month.
      expect(
        status(dueDay: 2, today: DateTime(2027, 1, 20)).phase,
        SubscriptionPhase.blocked,
      );
    });

    test('paid month never warns or blocks', () {
      for (final day in [5, 10, 11, 14, 31]) {
        final s = status(
          paid: const ['2026-12', '2027-01'],
          today: DateTime(2027, 1, day),
        );
        expect(s.phase, SubscriptionPhase.ok, reason: 'Jan $day');
      }
    });

    test('previous month unpaid blocks early this month', () {
      // Due 31 Dec unpaid; January cycle is not due until 31 Jan.
      final s = status(dueDay: 31, paid: const [], today: DateTime(2027, 1, 4));
      expect(s.phase, SubscriptionPhase.blocked);
      expect(s.monthKey, '2026-12');
      expect(s.dueDate, DateTime(2026, 12, 31));
      expect(s.blockDate, DateTime(2027, 1, 4));
      // Grace days of the previous cycle, across the year boundary.
      for (final day in [1, 2, 3]) {
        final grace = status(
          dueDay: 31,
          paid: const [],
          today: DateTime(2027, 1, day),
        );
        expect(
          grace.phase,
          SubscriptionPhase.bannerOverdueGrace,
          reason: 'Jan $day',
        );
        expect(grace.monthKey, '2026-12');
      }
    });

    test('worst cycle wins: previous blocked beats current banner', () {
      // Jan 30 unpaid (blocked from 3 Feb), Feb due 28th in banner.
      final s = status(
        dueDay: 30,
        paid: const [],
        today: DateTime(2027, 2, 25),
      );
      expect(s.phase, SubscriptionPhase.blocked);
      expect(s.monthKey, '2027-01');
    });

    test('paying current month does not erase previous unpaid', () {
      final s = status(
        dueDay: 31,
        paid: const ['2027-01'],
        today: DateTime(2027, 1, 10),
      );
      expect(s.phase, SubscriptionPhase.blocked);
      expect(s.monthKey, '2026-12');
    });

    test('due day 31 clamps to Feb 28 (non-leap), blocks 4 Mar', () {
      final banner = status(
        dueDay: 31,
        paid: const ['2027-01'],
        today: DateTime(2027, 2, 23),
      );
      expect(banner.phase, SubscriptionPhase.bannerDue);
      expect(banner.dueDate, DateTime(2027, 2, 28));
      expect(banner.blockDate, DateTime(2027, 3, 4));
      expect(
        status(
          dueDay: 31,
          paid: const ['2027-01'],
          today: DateTime(2027, 2, 22),
        ).phase,
        SubscriptionPhase.ok,
      );
      for (final day in [1, 2, 3]) {
        expect(
          status(
            dueDay: 31,
            paid: const ['2027-01'],
            today: DateTime(2027, 3, day),
          ).phase,
          SubscriptionPhase.bannerOverdueGrace,
          reason: 'Mar $day',
        );
      }
      final blocked = status(
        dueDay: 31,
        paid: const ['2027-01'],
        today: DateTime(2027, 3, 4),
      );
      expect(blocked.phase, SubscriptionPhase.blocked);
      expect(blocked.monthKey, '2027-02');
    });

    test('due day 31 clamps to Feb 29 in a leap year', () {
      final s = status(
        dueDay: 31,
        paid: const ['2028-01'],
        today: DateTime(2028, 2, 29),
      );
      expect(s.phase, SubscriptionPhase.bannerDue);
      expect(s.dueDate, DateTime(2028, 2, 29));
      expect(s.blockDate, DateTime(2028, 3, 4));
    });

    test('early due day gets full banner window across month start', () {
      // Due 2 Feb: banner starts 28 Jan even though February has
      // not begun; December/January are paid.
      final s = status(
        dueDay: 2,
        paid: const ['2026-12', '2027-01'],
        today: DateTime(2027, 1, 28),
      );
      expect(s.phase, SubscriptionPhase.bannerDue);
      expect(s.dueDate, DateTime(2027, 2, 2));
      expect(s.monthKey, '2027-02');
      expect(
        status(
          dueDay: 2,
          paid: const ['2026-12', '2027-01'],
          today: DateTime(2027, 1, 27),
        ).phase,
        SubscriptionPhase.ok,
      );
    });

    test('year boundary: December cycle, January today', () {
      final s = status(
        dueDay: 28,
        paid: const ['2026-11'],
        today: DateTime(2027, 1, 1),
      );
      expect(s.phase, SubscriptionPhase.blocked);
      expect(s.monthKey, '2026-12');
      expect(s.dueDate, DateTime(2026, 12, 28));
      expect(s.blockDate, DateTime(2027, 1, 1));
    });

    test('time of day never matters (date-only)', () {
      final late = status(today: DateTime(2027, 1, 13, 23, 59));
      final early = status(today: DateTime(2027, 1, 14, 0, 1));
      expect(late.phase, SubscriptionPhase.bannerOverdueGrace);
      expect(early.phase, SubscriptionPhase.blocked);
      expect(early.dueDate, DateTime(2027, 1, 10));
    });

    test('malformed paid entries are ignored, valid ones still count', () {
      final s = status(
        paid: const ['garbage', '2027-13', '2026-12', '2027-01'],
        today: DateTime(2027, 1, 20),
      );
      expect(s.phase, SubscriptionPhase.ok);
    });

    test('formatSubscriptionDate matches app date style', () {
      expect(formatSubscriptionDate(DateTime(2027, 1, 2)), '2 Jan 2027');
      expect(formatSubscriptionDate(DateTime(2026, 12, 31)), '31 Dec 2026');
      expect(formatSubscriptionDate(null), '—');
    });
  });

  group('Shop subscription fields', () {
    test('fromMap reads due day and paid months', () {
      final shop = Shop.fromMap('shop1', {
        'name': 'Test',
        'subscriptionDueDay': 2,
        'subscriptionPaidMonths': ['2026-12', '2027-01'],
      });
      expect(shop.subscriptionDueDay, 2);
      expect(shop.subscriptionPaidMonths, ['2026-12', '2027-01']);
    });

    test('fromMap absent/invalid fields fail open', () {
      final absent = Shop.fromMap('shop1', {'name': 'Test'});
      expect(absent.subscriptionDueDay, isNull);
      expect(absent.subscriptionPaidMonths, isEmpty);
      final invalid = Shop.fromMap('shop1', {
        'subscriptionDueDay': 'second',
        'subscriptionPaidMonths': '2027-01',
      });
      expect(invalid.subscriptionDueDay, isNull);
      expect(invalid.subscriptionPaidMonths, isEmpty);
      final mixed = Shop.fromMap('shop1', {
        'subscriptionDueDay': 10,
        'subscriptionPaidMonths': ['2027-01', 42, null],
      });
      expect(mixed.subscriptionPaidMonths, ['2027-01']);
    });

    test('equality and copyWith cover subscription fields', () {
      final a = shopWith(dueDay: 2, paid: const ['2027-01']);
      final b = shopWith(dueDay: 2, paid: const ['2027-01']);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == shopWith(dueDay: 3, paid: const ['2027-01']), isFalse);
      expect(a == shopWith(dueDay: 2, paid: const []), isFalse);
      expect(
        a
            .copyWith(subscriptionPaidMonths: const ['2027-02'])
            .subscriptionPaidMonths,
        ['2027-02'],
      );
      // Explicitly clearing the due day disables tracking.
      expect(a.copyWith(subscriptionDueDay: null).subscriptionDueDay, isNull);
      expect(a.copyWith().subscriptionDueDay, 2);
    });
  });

  group('gate precedence with payment block', () {
    GateDestination dest({
      String? profileDenial,
      String? shopDenial,
      bool settingsKnown = true,
      bool maintenance = false,
      bool paymentBlocked = false,
      bool updateRequired = false,
      bool updateCheckPending = false,
    }) => signedInGateDestination(
      profileDenial: profileDenial,
      shopDenial: shopDenial,
      settingsKnown: settingsKnown,
      maintenanceMode: maintenance,
      paymentBlocked: paymentBlocked,
      updateRequired: updateRequired,
      updateCheckPending: updateCheckPending,
    );

    test('payment blocked alone = paymentBlocked', () {
      expect(dest(paymentBlocked: true), GateDestination.paymentBlocked);
    });

    test('denied beats payment blocked', () {
      expect(
        dest(profileDenial: 'deactivated', paymentBlocked: true),
        GateDestination.denied,
      );
      expect(
        dest(shopDenial: 'suspended', paymentBlocked: true),
        GateDestination.denied,
      );
    });

    test('maintenance beats payment blocked beats force update', () {
      expect(
        dest(maintenance: true, paymentBlocked: true, updateRequired: true),
        GateDestination.maintenance,
      );
      expect(
        dest(paymentBlocked: true, updateRequired: true),
        GateDestination.paymentBlocked,
      );
      // Payment screen shows instead of splash while the
      // installed-version read is still pending.
      expect(
        dest(paymentBlocked: true, updateCheckPending: true),
        GateDestination.paymentBlocked,
      );
      expect(dest(updateRequired: true), GateDestination.forceUpdate);
      expect(dest(), GateDestination.shell);
    });

    test('settings unknown still splashes (maintenance may win)', () {
      expect(
        dest(settingsKnown: false, paymentBlocked: true),
        GateDestination.splash,
      );
    });
  });

  group('gate + banner widgets', () {
    // Due 10th, December paid: 5 Jan banner, 12 Jan grace,
    // 14 Jan blocked.
    Shop unpaid() => shopWith(dueDay: 10, paid: const ['2026-12']);
    Shop paidUp() => shopWith(dueDay: 10, paid: const ['2026-12', '2027-01']);

    testWidgets('banner-due shows at dashboard top, no amount, '
        'non-dismissible', (tester) async {
      await pumpGate(
        tester,
        shopStream: Stream.value(unpaid()),
        today: DateTime(2027, 1, 5),
      );
      expect(find.byType(SubscriptionBanner), findsOneWidget);
      expect(
        find.text(
          'Subscription payment due on 10 Jan 2027. '
          'Please make the payment to avoid interruption.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(PaymentDueScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('grace banner warns of block date', (tester) async {
      await pumpGate(
        tester,
        shopStream: Stream.value(unpaid()),
        today: DateTime(2027, 1, 12),
      );
      expect(
        find.text(
          'Subscription payment overdue. App will be blocked '
          'from 14 Jan 2027 if payment is not made.',
        ),
        findsOneWidget,
      );
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no banner before window, when paid, or when disabled', (
      tester,
    ) async {
      await pumpGate(
        tester,
        shopStream: Stream.value(unpaid()),
        today: DateTime(2027, 1, 4),
      );
      expect(find.byType(SubscriptionBanner), findsNothing);

      // Unmount so the next pump gets a fresh ProviderScope
      // (re-pumping in place would keep the old providers).
      await tester.pumpWidget(const SizedBox());
      await pumpGate(
        tester,
        shopStream: Stream.value(paidUp()),
        today: DateTime(2027, 1, 12),
      );
      expect(find.byType(SubscriptionBanner), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await pumpGate(
        tester,
        shopStream: Stream.value(shopWith()),
        today: DateTime(2027, 1, 12),
      );
      expect(find.byType(SubscriptionBanner), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('blocked on login: payment screen with contact, '
        'email, sign out', (tester) async {
      final repo = FakeAuthRepository();
      await pumpGate(
        tester,
        shopStream: Stream.value(unpaid()),
        today: DateTime(2027, 1, 14),
        repo: repo,
      );
      expect(find.byType(PaymentDueScreen), findsOneWidget);
      expect(find.text('Payment Due'), findsOneWidget);
      expect(
        find.textContaining('subscription payment is pending'),
        findsOneWidget,
      );
      expect(find.text('Payment was due on 10 Jan 2027.'), findsOneWidget);
      expect(find.text('Contact Customer Service'), findsOneWidget);
      expect(find.text(supportPhoneDisplay), findsWidgets);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text(supportEmailAddress), findsOneWidget);
      expect(find.text('Signed in as owner@example.com'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Sign Out'));
      await tester.tap(find.text('Sign Out'));
      await tester.pump();
      expect(repo.signedOut, isTrue);
    });

    testWidgets('live unblock: admin marks paid, returns home; '
        'live block and banner clear too', (tester) async {
      final controller = StreamController<Shop?>();
      addTearDown(controller.close);
      await pumpGate(
        tester,
        shopStream: controller.stream,
        today: DateTime(2027, 1, 12),
      );
      controller.add(unpaid());
      await settle(tester);
      expect(find.byType(SubscriptionBanner), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // Paid while banner showing: banner disappears live.
      controller.add(paidUp());
      await settle(tester);
      expect(find.byType(SubscriptionBanner), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);

      // Unpaid again past grace would need a later day; simulate
      // the block by removing December too (previous cycle).
      controller.add(shopWith(dueDay: 10, paid: const []));
      await settle(tester);
      expect(find.byType(PaymentDueScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      // Admin marks both months paid: straight back home.
      controller.add(paidUp());
      await settle(tester);
      expect(find.byType(PaymentDueScreen), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('maintenance beats payment, then payment shows', (
      tester,
    ) async {
      final controller = StreamController<PlatformSettings>();
      addTearDown(controller.close);
      await pumpGate(
        tester,
        shopStream: Stream.value(unpaid()),
        today: DateTime(2027, 1, 14),
        settingsStream: controller.stream,
      );
      controller.add(settings(maintenance: true));
      await settle(tester);
      expect(find.byType(MaintenanceScreen), findsOneWidget);
      expect(find.byType(PaymentDueScreen), findsNothing);

      controller.add(settings());
      await settle(tester);
      expect(find.byType(MaintenanceScreen), findsNothing);
      expect(find.byType(PaymentDueScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('payment beats force update; popup after unblock', (
      tester,
    ) async {
      final shopController = StreamController<Shop?>();
      addTearDown(shopController.close);
      await pumpGate(
        tester,
        shopStream: shopController.stream,
        today: DateTime(2027, 1, 14),
        settingsStream: Stream.value(settings(version: '9.9.9+99')),
      );
      shopController.add(unpaid());
      await settle(tester);
      expect(find.byType(PaymentDueScreen), findsOneWidget);
      expect(find.byType(ForceUpdateDialog), findsNothing);

      shopController.add(paidUp());
      await settle(tester);
      expect(find.byType(PaymentDueScreen), findsNothing);
      expect(find.byType(ForceUpdateDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('live block pops detail screens pushed over shell', (
      tester,
    ) async {
      final shopController = StreamController<Shop?>();
      final settingsController = StreamController<PlatformSettings>();
      addTearDown(shopController.close);
      addTearDown(settingsController.close);
      await pumpGate(
        tester,
        shopStream: shopController.stream,
        today: DateTime(2027, 1, 14),
        settingsStream: settingsController.stream,
      );
      shopController.add(paidUp());
      settingsController.add(settings());
      await settle(tester);
      expect(find.byType(NavigationBar), findsOneWidget);

      Future<void> pushDeep() async {
        final context = tester.element(find.byType(NavigationBar));
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const Scaffold(body: Center(child: Text('Deep screen'))),
          ),
        );
        await settle(tester);
        expect(find.text('Deep screen'), findsOneWidget);
      }

      // Block flips live under a pushed detail screen: the
      // detail route must not stay usable above the block.
      await pushDeep();
      shopController.add(unpaid());
      await tester.pumpAndSettle();
      expect(find.text('Deep screen'), findsNothing);
      expect(find.byType(PaymentDueScreen), findsOneWidget);

      // Same for maintenance flipping live.
      shopController.add(paidUp());
      await settle(tester);
      expect(find.byType(NavigationBar), findsOneWidget);
      await pushDeep();
      settingsController.add(settings(maintenance: true));
      await tester.pumpAndSettle();
      expect(find.text('Deep screen'), findsNothing);
      expect(find.byType(MaintenanceScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('app resume re-evaluates the day (grace -> blocked)', (
      tester,
    ) async {
      var currentToday = DateTime(2027, 1, 13);
      await pumpGate(
        tester,
        shopStream: Stream.value(unpaid()),
        today: currentToday,
        todayFn: () => currentToday,
      );
      expect(find.byType(SubscriptionBanner), findsOneWidget);
      expect(find.byType(PaymentDueScreen), findsNothing);

      // Midnight passes while backgrounded; resume must flip
      // grace (13 Jan) to blocked (14 Jan) without a restart.
      currentToday = DateTime(2027, 1, 14);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(find.byType(PaymentDueScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final brightness in Brightness.values) {
      testWidgets('grace banner fits 360px $brightness 1.5x text', (
        tester,
      ) async {
        await pumpGate(
          tester,
          shopStream: Stream.value(unpaid()),
          today: DateTime(2027, 1, 12),
          brightness: brightness,
          textScale: 1.5,
        );
        expect(find.byType(SubscriptionBanner), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('payment screen fits 360px $brightness 1.5x text', (
        tester,
      ) async {
        await pumpGate(
          tester,
          shopStream: Stream.value(unpaid()),
          today: DateTime(2027, 1, 14),
          brightness: brightness,
          textScale: 1.5,
        );
        expect(find.text('Payment Due'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
