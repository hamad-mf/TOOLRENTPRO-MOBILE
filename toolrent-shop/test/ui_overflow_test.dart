import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/core/theme/app_theme.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/auth/presentation/screens/login_screen.dart';
import 'package:toolrent_shop/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:toolrent_shop/features/dashboard/presentation/screens/main_shell.dart';
import 'package:toolrent_shop/features/dashboard/presentation/screens/more_screen.dart';

ShopSession session({String role = 'shop-admin', bool maintenance = false}) =>
    ShopSession(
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
        maxTools: 500,
        active: true,
        features: ShopFeature.values,
        currentUsersCount: 3,
        currentToolsCount: 42,
      ),
      settings: PlatformSettings(
        platformName: 'ToolRent Pro',
        supportEmail: 'support@toolrent.com',
        maintenanceMode: maintenance,
      ),
    );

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
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('login fits 360px $brightness', (tester) async {
      await pumpAt(tester, const LoginScreen(), brightness: brightness);
      expect(find.text('ToolRent'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dashboard fits 360px $brightness', (tester) async {
      await pumpAt(
        tester,
        Scaffold(body: DashboardScreen(session: session(maintenance: true))),
        brightness: brightness,
        overrides: [
          dashboardCountsProvider.overrideWith(
            (ref) async => const DashboardCounts(
              totalTools: 42,
              availableTools: 30,
              rentedTools: 12,
              customers: 128,
              activeRentals: 12,
            ),
          ),
        ],
      );
      await tester.pump();
      expect(find.text('Total Tools'), findsOneWidget);
      // Maintenance is a hard gate now: no dashboard banner.
      expect(find.text('Maintenance in progress'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('floor dashboard fits 360px $brightness', (tester) async {
      await pumpAt(
        tester,
        Scaffold(
          body: DashboardScreen(session: session(role: 'floor-staff')),
        ),
        brightness: brightness,
        overrides: [
          dashboardCountsProvider.overrideWith(
            (ref) async => const DashboardCounts(totalTools: 42),
          ),
        ],
      );
      await tester.pump();
      expect(find.text('In Maintenance'), findsOneWidget);
      expect(find.text('Customers'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shell + more fits 360px $brightness', (tester) async {
      await pumpAt(
        tester,
        MainShell(session: session()),
        brightness: brightness,
        overrides: [
          dashboardCountsProvider.overrideWith(
            (ref) async => const DashboardCounts(),
          ),
        ],
      );
      await tester.pump();
      expect(find.text('Dashboard'), findsWidgets);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Staff'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('more fits at 1.5x text scale', (tester) async {
    await pumpAt(
      tester,
      Scaffold(body: MoreScreen(session: session())),
      brightness: Brightness.dark,
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
  });
}
