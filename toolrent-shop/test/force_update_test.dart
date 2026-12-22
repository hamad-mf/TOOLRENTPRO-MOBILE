import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/app.dart';
import 'package:toolrent_shop/core/theme/app_theme.dart';
import 'package:toolrent_shop/features/auth/data/auth_repository.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/gate_logic.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/auth/domain/version_logic.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/auth/presentation/screens/maintenance_screen.dart';
import 'package:toolrent_shop/features/auth/presentation/widgets/force_update_dialog.dart';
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

PlatformSettings settings({
  bool maintenance = false,
  String version = '',
  String url =
      'https://play.google.com/store/apps/details?id=com.toolrent.shop',
}) => PlatformSettings(
  platformName: 'ToolRent Pro',
  supportEmail: 'support@toolrent.com',
  maintenanceMode: maintenance,
  shopAppVersion: version,
  shopAppUpdateUrl: url,
);

class FakeAuthRepository implements AuthRepository {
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
  Future<void> signOut() async {}

  @override
  Stream<AppUser?> watchProfile(String uid) => Stream.value(profile);

  @override
  Stream<Shop?> watchShop(String shopId) => Stream.value(shop);

  @override
  Stream<PlatformSettings> watchSettings() => Stream.value(settings());

  @override
  Future<DashboardCounts> fetchCounts(String shopId) async =>
      const DashboardCounts();
}

Future<void> pumpGate(
  WidgetTester tester, {
  required Stream<PlatformSettings> settingsStream,
  String installedVersion = '1.0.0+1',
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        currentProfileProvider.overrideWith((ref) => Stream.value(profile)),
        currentShopProvider.overrideWith((ref) => Stream.value(shop)),
        platformSettingsProvider.overrideWith((ref) => settingsStream),
        installedAppVersionProvider.overrideWith(
          (ref) async => installedVersion,
        ),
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
  await tester.pump(const Duration(milliseconds: 300));
}

/// Stream event -> gate rebuild -> post-frame dialog sync ->
/// dialog route build: needs a few frames to settle.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('version comparison', () {
    bool required(String installed, String stored) =>
        isUpdateRequired(installedVersion: installed, storedVersion: stored);

    test('equal versions do not block', () {
      expect(required('1.0.0+1', '1.0.0+1'), isFalse);
      expect(required('1.0.0', '1.0.0'), isFalse);
      expect(required('1.0.0+0', '1.0.0'), isFalse);
    });

    test('greater patch/minor/major blocks', () {
      expect(required('1.0.0+1', '1.0.1+1'), isTrue);
      expect(required('1.0.9+9', '1.1.0+1'), isTrue);
      expect(required('1.9.9+99', '2.0.0+1'), isTrue);
      expect(required('1.0.0+1', '9.9.9+99'), isTrue);
    });

    test('build-only greater blocks', () {
      expect(required('1.0.0+1', '1.0.0+2'), isTrue);
      expect(required('1.0.0', '1.0.0+1'), isTrue);
    });

    test('stored lower does not block', () {
      expect(required('2.0.0+5', '1.9.9+99'), isFalse);
      expect(required('1.0.0+2', '1.0.0+1'), isFalse);
    });

    test('malformed stored fails open', () {
      for (final stored in ['abc', '1.0', '1.0.0+', 'v1.0.1', '1.0.0.1']) {
        expect(required('1.0.0+1', stored), isFalse, reason: stored);
      }
    });

    test('empty stored disables the check', () {
      expect(required('1.0.0+1', ''), isFalse);
      expect(required('1.0.0+1', '  '), isFalse);
    });

    test('malformed/empty installed fails open', () {
      expect(required('', '9.9.9+99'), isFalse);
      expect(required('unknown', '9.9.9+99'), isFalse);
    });

    test('compareAppVersions signs and null on malformed', () {
      expect(compareAppVersions('1.0.0+1', '1.0.0+2'), isNegative);
      expect(compareAppVersions('1.0.0+2', '1.0.0+1'), isPositive);
      expect(compareAppVersions('1.2.3', '1.2.3+0'), 0);
      expect(compareAppVersions('x', '1.0.0'), isNull);
    });

    test('update URL must be https with a host', () {
      expect(isValidUpdateUrl('https://play.google.com/store'), isTrue);
      expect(isValidUpdateUrl('http://play.google.com/store'), isFalse);
      expect(isValidUpdateUrl(''), isFalse);
      expect(isValidUpdateUrl('not a url'), isFalse);
    });
  });

  group('gate precedence', () {
    GateDestination dest({
      String? profileDenial,
      String? shopDenial,
      bool settingsKnown = true,
      bool maintenance = false,
      bool updateRequired = false,
      bool updateCheckPending = false,
    }) => signedInGateDestination(
      profileDenial: profileDenial,
      shopDenial: shopDenial,
      settingsKnown: settingsKnown,
      maintenanceMode: maintenance,
      updateRequired: updateRequired,
      updateCheckPending: updateCheckPending,
    );

    test('update required = forceUpdate', () {
      expect(dest(updateRequired: true), GateDestination.forceUpdate);
    });

    test('maintenance beats force update', () {
      expect(
        dest(maintenance: true, updateRequired: true),
        GateDestination.maintenance,
      );
    });

    test('denials beat force update', () {
      expect(
        dest(profileDenial: 'deactivated', updateRequired: true),
        GateDestination.denied,
      );
      expect(
        dest(shopDenial: 'suspended', updateRequired: true),
        GateDestination.denied,
      );
    });

    test('pending version read = splash, no home flash', () {
      expect(dest(updateCheckPending: true), GateDestination.splash);
    });
  });

  group('ForceUpdateDialog', () {
    Future<void> pumpDialog(
      WidgetTester tester, {
      String url = 'https://play.google.com/store/apps/details?id=x',
      Future<bool> Function(String)? onUpdate,
      VoidCallback? onExit,
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForceUpdateDialog(
              info: ForceUpdateInfo(
                currentVersion: '1.0.0+1',
                newVersion: '9.9.9+99',
                updateUrl: url,
              ),
              onUpdate: onUpdate,
              onExit: onExit,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows versions and both buttons, no close icon', (
      tester,
    ) async {
      await pumpDialog(tester);
      expect(find.text('Update Required'), findsOneWidget);
      expect(find.text('Please update ToolRent to continue.'), findsOneWidget);
      expect(find.text('Current version: 1.0.0+1'), findsOneWidget);
      expect(find.text('New version: 9.9.9+99'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Exit'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Update opens the link, Exit closes', (tester) async {
      String? opened;
      var exited = false;
      await pumpDialog(
        tester,
        onUpdate: (url) async {
          opened = url;
          return true;
        },
        onExit: () => exited = true,
      );
      await tester.tap(find.text('Update'));
      await tester.pump();
      expect(opened, 'https://play.google.com/store/apps/details?id=x');
      await tester.tap(find.text('Exit'));
      await tester.pump();
      expect(exited, isTrue);
    });

    testWidgets('empty link disables Update and shows support contact', (
      tester,
    ) async {
      await pumpDialog(tester, url: '');
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Update'),
      );
      expect(button.onPressed, isNull);
      expect(find.textContaining('contact support'), findsOneWidget);
    });

    testWidgets('failed launch shows inline error, dialog stays', (
      tester,
    ) async {
      await pumpDialog(tester, onUpdate: (_) async => false);
      await tester.tap(find.text('Update'));
      await tester.pump();
      expect(find.textContaining('Could not open'), findsOneWidget);
      expect(find.text('Update Required'), findsOneWidget);
    });
  });

  group('gate integration', () {
    testWidgets('stored greater: popup over home, barrier/back blocked', (
      tester,
    ) async {
      await pumpGate(
        tester,
        settingsStream: Stream.value(settings(version: '9.9.9+99')),
      );
      expect(find.byType(ForceUpdateDialog), findsOneWidget);
      expect(find.text('Current version: 1.0.0+1'), findsOneWidget);
      expect(find.text('New version: 9.9.9+99'), findsOneWidget);
      // Shell is mounted underneath the popup.
      expect(find.byType(NavigationBar), findsOneWidget);

      // Barrier tap does not dismiss.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ForceUpdateDialog), findsOneWidget);

      // System back does not dismiss.
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ForceUpdateDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('live: raise blocks, lower back to installed frees', (
      tester,
    ) async {
      final controller = StreamController<PlatformSettings>();
      addTearDown(controller.close);
      await pumpGate(tester, settingsStream: controller.stream);
      controller.add(settings(version: '1.0.0+1'));
      await settle(tester);
      expect(find.byType(ForceUpdateDialog), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);

      controller.add(settings(version: '9.9.9+99'));
      await settle(tester);
      expect(find.byType(ForceUpdateDialog), findsOneWidget);

      controller.add(settings(version: '1.0.0+1'));
      await settle(tester);
      expect(find.byType(ForceUpdateDialog), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('maintenance beats update popup, then update shows', (
      tester,
    ) async {
      final controller = StreamController<PlatformSettings>();
      addTearDown(controller.close);
      await pumpGate(tester, settingsStream: controller.stream);
      controller.add(settings(maintenance: true, version: '9.9.9+99'));
      await settle(tester);
      expect(find.byType(MaintenanceScreen), findsOneWidget);
      expect(find.byType(ForceUpdateDialog), findsNothing);

      controller.add(settings(version: '9.9.9+99'));
      await settle(tester);
      expect(find.byType(MaintenanceScreen), findsNothing);
      expect(find.byType(ForceUpdateDialog), findsOneWidget);

      // Maintenance back on while popup is up: popup must go.
      controller.add(settings(maintenance: true, version: '9.9.9+99'));
      await settle(tester);
      expect(find.byType(MaintenanceScreen), findsOneWidget);
      expect(find.byType(ForceUpdateDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('malformed stored version fails open to shell', (tester) async {
      await pumpGate(
        tester,
        settingsStream: Stream.value(settings(version: 'not-a-version')),
      );
      expect(find.byType(ForceUpdateDialog), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('settings error fails open to shell', (tester) async {
      await pumpGate(
        tester,
        settingsStream: Stream<PlatformSettings>.error(StateError('boom')),
      );
      expect(find.byType(ForceUpdateDialog), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      testWidgets('popup fits 360px $brightness 1.5x text', (tester) async {
        await pumpGate(
          tester,
          settingsStream: Stream.value(settings(version: '9.9.9+99')),
          brightness: brightness,
          textScale: 1.5,
        );
        expect(find.text('Update Required'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
