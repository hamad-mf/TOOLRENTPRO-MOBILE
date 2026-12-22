import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/core/theme/app_theme.dart';
import 'package:toolrent_admin/features/admin_key/domain/service_account_key.dart';
import 'package:toolrent_admin/features/admin_key/presentation/providers/admin_key_provider.dart';
import 'package:toolrent_admin/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:toolrent_admin/features/settings/data/settings_repository.dart';
import 'package:toolrent_admin/features/settings/presentation/providers/settings_provider.dart';
import 'package:toolrent_admin/features/settings/presentation/screens/settings_screen.dart';
import 'package:toolrent_admin/features/shops/data/shops_repository.dart';
import 'package:toolrent_admin/features/shops/presentation/providers/shops_provider.dart';
import 'package:toolrent_admin/features/shops/presentation/screens/shop_form_screen.dart';
import 'package:toolrent_admin/features/users/data/users_repository.dart';
import 'package:toolrent_admin/features/users/presentation/providers/users_provider.dart';
import 'package:toolrent_admin/shared/widgets/buttons/primary_button.dart';
import 'package:toolrent_admin/shared/widgets/buttons/secondary_button.dart';

/// Regression tests for the overflows seen on a phone-width emulator:
/// dashboard metric cards bottom-overflowed and the half-width
/// "Save Changes" button right-overflowed. Also covers Settings menu
/// cards shrink-wrapping narrower than their siblings, and guards
/// that no subscription-tier UI remains in Settings or the shop form.
///
/// Screens now read live Firebase-backed providers, so tests override
/// them with the in-memory mock repositories (seed: 6 shops, 5 active
/// + 1 suspended; 8 users) and a no-key admin-key state.
class _FakeAdminKeyNotifier extends AdminKeyNotifier {
  @override
  Future<ServiceAccountKey?> build() async => null;
}

void main() {
  Future<void> pumpAt(
    WidgetTester tester,
    Widget child, {
    required Size size,
    ThemeData? theme,
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shopsRepositoryProvider.overrideWithValue(MockShopsRepository()),
          usersRepositoryProvider.overrideWithValue(MockUsersRepository()),
          settingsRepositoryProvider.overrideWithValue(
            MockSettingsRepository(),
          ),
          adminKeyProvider.overrideWith(_FakeAdminKeyNotifier.new),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.darkTheme,
          builder: (context, appChild) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: appChild!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    // Let entrance animations (fade / staggered card scale) finish.
    await tester.pump(const Duration(seconds: 1));
  }

  for (final size in [const Size(390, 844), const Size(360, 800)]) {
    testWidgets('dashboard metric cards do not overflow at $size', (
      tester,
    ) async {
      await pumpAt(tester, const DashboardScreen(), size: size);
      expect(tester.takeException(), isNull);
      expect(find.text('Total Shops'), findsOneWidget);
      expect(find.text('6'), findsWidgets); // metric card + chart axis
      expect(find.text('Super Admins'), findsOneWidget);
      // Shop Status donut replaces the old tier chart.
      expect(find.text('Shop Status'), findsOneWidget);
      expect(find.text('Active (5)'), findsOneWidget);
      expect(find.text('Suspended (1)'), findsOneWidget);
    });

    testWidgets('settings menu has no tier selector and fits at $size', (
      tester,
    ) async {
      await pumpAt(tester, const SettingsScreen(), size: size);
      expect(tester.takeException(), isNull);
      expect(find.text('Platform Identity'), findsOneWidget);
      expect(find.text('Version Management'), findsOneWidget);
      expect(find.text('Maintenance Mode'), findsOneWidget);
      expect(find.text('Service Account Key'), findsOneWidget);
      // Last menu item may need a scroll at phone height.
      await tester.scrollUntilVisible(find.text('Send Notifications'), 100);
      await tester.pump();
      expect(find.text('Send Notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final label in ['Basic', 'Standard', 'Premium']) {
        expect(find.text(label), findsNothing);
      }
    });

    testWidgets('settings menu cards are all the same full width at $size', (
      tester,
    ) async {
      await pumpAt(tester, const SettingsScreen(), size: size);
      expect(tester.takeException(), isNull);
      // Five menu items; ListView builds them all at these heights
      // only if visible, so scroll the last into view first.
      await tester.scrollUntilVisible(find.text('Send Notifications'), 100);
      await tester.pump();
      final cards = find.byType(Card);
      expect(cards, findsWidgets);
      final widths = [
        for (var i = 0; i < cards.evaluate().length; i++)
          tester.getSize(cards.at(i)).width,
      ];
      for (final width in widths) {
        expect(width, widths[0]);
      }
      // Full available width (screen minus the 16px page padding).
      expect(widths[0], size.width - 32);
    });

    testWidgets('shop form limits, features + buttons fit at $size', (
      tester,
    ) async {
      await pumpAt(tester, const ShopFormScreen(), size: size);
      expect(tester.takeException(), isNull);
      for (final label in ['Basic', 'Standard', 'Premium']) {
        expect(find.text(label), findsNothing);
      }
      // Scroll the Cancel / Create Shop row into view.
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dashboard fits in light theme at 360 wide', (tester) async {
    await pumpAt(
      tester,
      const DashboardScreen(),
      size: const Size(360, 800),
      theme: AppTheme.lightTheme,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard fits at 360 wide with 1.3x text', (tester) async {
    await pumpAt(
      tester,
      const DashboardScreen(),
      size: const Size(360, 800),
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings menu fits at 360 wide with 1.3x text', (tester) async {
    await pumpAt(
      tester,
      const SettingsScreen(),
      size: const Size(360, 800),
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    for (final label in ['Basic', 'Standard', 'Premium']) {
      expect(find.text(label), findsNothing);
    }
    await tester.scrollUntilVisible(find.text('Send Notifications'), 100);
    await tester.pump();
    expect(tester.takeException(), isNull);
    final cards = find.byType(Card);
    expect(cards, findsWidgets);
    expect(
      tester.getSize(cards.at(1)).width,
      tester.getSize(cards.at(0)).width,
    );
  });

  for (final label in ['Save Changes', 'Create Shop', 'Add User']) {
    testWidgets('half-width "$label" button row does not overflow', (
      tester,
    ) async {
      await pumpAt(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: SecondaryButton(label: 'Cancel', onPressed: () {}),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: PrimaryButton(
                  label: label,
                  icon: Icons.check,
                  onPressed: () {},
                ),
              ),
            ],
          ),
        ),
        size: const Size(360, 800),
      );
      expect(tester.takeException(), isNull);
      expect(find.text(label), findsOneWidget);
    });
  }
}
