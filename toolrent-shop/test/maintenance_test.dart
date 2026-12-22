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
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/auth/presentation/screens/maintenance_screen.dart';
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

const shop = Shop(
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
);

PlatformSettings settings({required bool maintenance}) => PlatformSettings(
  platformName: 'ToolRent Pro',
  supportEmail: 'support@toolrent.com',
  maintenanceMode: maintenance,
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
  Stream<Shop?> watchShop(String shopId) => Stream.value(shop);

  @override
  Stream<PlatformSettings> watchSettings() =>
      Stream.value(settings(maintenance: true));

  @override
  Future<DashboardCounts> fetchCounts(String shopId) async =>
      const DashboardCounts();
}

Future<void> pumpGate(
  WidgetTester tester, {
  required Stream<PlatformSettings> settingsStream,
  FakeAuthRepository? repo,
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo ?? FakeAuthRepository()),
        currentProfileProvider.overrideWith((ref) => Stream.value(profile)),
        currentShopProvider.overrideWith((ref) => Stream.value(shop)),
        platformSettingsProvider.overrideWith((ref) => settingsStream),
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
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const SignedInGate(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('signedInGateDestination', () {
    test('valid user + maintenance on = maintenance (login or live)', () {
      expect(
        signedInGateDestination(
          profileDenial: null,
          shopDenial: null,
          settingsKnown: true,
          maintenanceMode: true,
        ),
        GateDestination.maintenance,
      );
    });

    test('valid user + maintenance off = shell', () {
      expect(
        signedInGateDestination(
          profileDenial: null,
          shopDenial: null,
          settingsKnown: true,
          maintenanceMode: false,
        ),
        GateDestination.shell,
      );
    });

    test('denials win over maintenance', () {
      expect(
        signedInGateDestination(
          profileDenial: 'deactivated',
          shopDenial: null,
          settingsKnown: true,
          maintenanceMode: true,
        ),
        GateDestination.denied,
      );
      expect(
        signedInGateDestination(
          profileDenial: null,
          shopDenial: 'suspended',
          settingsKnown: true,
          maintenanceMode: true,
        ),
        GateDestination.denied,
      );
    });

    test('settings not loaded yet = splash, no home flash', () {
      expect(
        signedInGateDestination(
          profileDenial: null,
          shopDenial: null,
          settingsKnown: false,
          maintenanceMode: false,
        ),
        GateDestination.splash,
      );
    });
  });

  testWidgets('maintenance on: full screen with hardcoded contact', (
    tester,
  ) async {
    await pumpGate(
      tester,
      settingsStream: Stream.value(settings(maintenance: true)),
    );
    expect(find.byType(MaintenanceScreen), findsOneWidget);
    expect(find.text('Under Maintenance'), findsOneWidget);
    expect(find.text(supportPhoneDisplay), findsWidgets);
    expect(supportPhoneDisplay, '+91 6235646792');
    expect(find.text(supportEmailAddress), findsOneWidget);
    expect(supportEmailAddress, 'hamadmf100@gmail.com');
    expect(find.text('Sign Out'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live toggle: on blocks, off returns home, no restart', (
    tester,
  ) async {
    final controller = StreamController<PlatformSettings>();
    addTearDown(controller.close);
    await pumpGate(tester, settingsStream: controller.stream);
    controller.add(settings(maintenance: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(MaintenanceScreen), findsNothing);

    controller.add(settings(maintenance: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MaintenanceScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    controller.add(settings(maintenance: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MaintenanceScreen), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings error fails open to shell', (tester) async {
    await pumpGate(
      tester,
      settingsStream: Stream<PlatformSettings>.error(StateError('boom')),
    );
    expect(find.byType(MaintenanceScreen), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('sign out from maintenance screen', (tester) async {
    final repo = FakeAuthRepository();
    await pumpGate(
      tester,
      settingsStream: Stream.value(settings(maintenance: true)),
      repo: repo,
    );
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.tap(find.text('Sign Out'));
    await tester.pump();
    expect(repo.signedOut, isTrue);
  });

  for (final brightness in Brightness.values) {
    testWidgets('maintenance fits 360px $brightness 1.5x text', (tester) async {
      await pumpGate(
        tester,
        settingsStream: Stream.value(settings(maintenance: true)),
        brightness: brightness,
        textScale: 1.5,
      );
      expect(find.text('Under Maintenance'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
