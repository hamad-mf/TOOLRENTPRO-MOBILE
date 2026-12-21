import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/core/theme/app_theme.dart';
import 'package:toolrent_admin/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:toolrent_admin/features/settings/presentation/screens/settings_screen.dart';
import 'package:toolrent_admin/features/shops/presentation/screens/shop_form_screen.dart';
import 'package:toolrent_admin/shared/widgets/buttons/primary_button.dart';
import 'package:toolrent_admin/shared/widgets/buttons/secondary_button.dart';

/// Regression tests for the overflows seen on a phone-width emulator:
/// dashboard metric cards bottom-overflowed, the half-width
/// "Save Changes" button right-overflowed, and the plan
/// SegmentedButton wrapped "Standard" onto two lines.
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
      MaterialApp(
        theme: theme ?? AppTheme.darkTheme,
        builder: (context, appChild) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: appChild!,
        ),
        home: Scaffold(body: child),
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
      expect(find.text('24'), findsOneWidget);
      expect(find.text('Super Admins'), findsOneWidget);
    });

    testWidgets('settings plan segmented button fits at $size', (tester) async {
      await pumpAt(tester, const SettingsScreen(), size: size);
      // Select "Standard" — the segment that used to wrap.
      await tester.tap(find.text('Standard'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      // One line: label height stays a single text line.
      expect(tester.getSize(find.text('Standard')).height, lessThan(30));
    });

    testWidgets('shop form plan selector + buttons fit at $size', (
      tester,
    ) async {
      await pumpAt(
        tester,
        const ProviderScope(child: ShopFormScreen()),
        size: size,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.text('Standard')).height, lessThan(30));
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
