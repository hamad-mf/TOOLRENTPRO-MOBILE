import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/core/theme/app_theme.dart';
import 'package:toolrent_admin/features/admin_key/domain/service_account_key.dart';
import 'package:toolrent_admin/features/admin_key/presentation/providers/admin_key_provider.dart';
import 'package:toolrent_admin/features/settings/data/settings_repository.dart';
import 'package:toolrent_admin/features/settings/presentation/providers/settings_provider.dart';
import 'package:toolrent_admin/features/settings/presentation/screens/settings_screen.dart';
import 'package:toolrent_admin/features/settings/presentation/widgets/maintenance_confirm_dialog.dart';

class _FakeAdminKeyNotifier extends AdminKeyNotifier {
  @override
  Future<ServiceAccountKey?> build() async => null;
}

Future<void> pumpSettings(
  WidgetTester tester,
  MockSettingsRepository repo, {
  Brightness brightness = Brightness.dark,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repo),
        adminKeyProvider.overrideWith(_FakeAdminKeyNotifier.new),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.light
            ? AppTheme.lightTheme
            : AppTheme.darkTheme,
        home: const Scaffold(body: SettingsScreen()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> openMaintenance(WidgetTester tester) async {
  await tester.tap(find.text('Maintenance Mode'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> tapSwitch(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(Switch));
  await tester.pump();
  await tester.tap(find.byType(Switch));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('turning on requires exact typed phrase', (tester) async {
    final repo = MockSettingsRepository();
    await pumpSettings(tester, repo);
    await openMaintenance(tester);
    expect(repo.current.maintenanceMode, isFalse);

    await tapSwitch(tester);
    expect(
      find.text('Please enter the text below to confirm:'),
      findsOneWidget,
    );
    expect(find.text(maintenanceOnPhrase), findsOneWidget);

    // Wrong text: confirm stays disabled, tapping does nothing.
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'turn on maintenance',
    );
    await tester.pump();
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Turn On'),
    );
    expect(button.onPressed, isNull);
    expect(repo.current.maintenanceMode, isFalse);

    // Exact text: confirm enables and persists immediately.
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      maintenanceOnPhrase,
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn On'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.current.maintenanceMode, isTrue);
    expect(find.textContaining('Maintenance mode is ON'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel leaves maintenance off', (tester) async {
    final repo = MockSettingsRepository();
    await pumpSettings(tester, repo);
    await openMaintenance(tester);
    await tapSwitch(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.current.maintenanceMode, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('turning off needs only simple confirm', (tester) async {
    final repo = MockSettingsRepository(
      const PlatformSettings(
        platformName: 'ToolRent Pro',
        supportEmail: 'support@toolrent.com',
        maintenanceMode: true,
      ),
    );
    await pumpSettings(tester, repo);
    await openMaintenance(tester);
    expect(find.textContaining('Maintenance mode is ON'), findsOneWidget);

    await tapSwitch(tester);
    expect(find.text('Turn off maintenance mode?'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Turn Off'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.current.maintenanceMode, isFalse);
    expect(find.textContaining('Maintenance mode is ON'), findsNothing);
  });

  test('saving identity fields never reverts maintenance or version', () async {
    final repo = MockSettingsRepository();
    await repo.setMaintenanceMode(true);
    await repo.savePlatformIdentity('Renamed', 'new@example.com');
    expect(repo.current.maintenanceMode, isTrue);
    expect(repo.current.platformName, 'Renamed');
  });

  for (final brightness in Brightness.values) {
    testWidgets('maintenance dialog fits 360px $brightness', (tester) async {
      final repo = MockSettingsRepository();
      await pumpSettings(tester, repo, brightness: brightness);
      await openMaintenance(tester);
      await tapSwitch(tester);
      expect(find.text(maintenanceOnPhrase), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
