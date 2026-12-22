import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_admin/core/theme/app_theme.dart';
import 'package:toolrent_admin/features/admin_key/domain/service_account_key.dart';
import 'package:toolrent_admin/features/admin_key/presentation/providers/admin_key_provider.dart';
import 'package:toolrent_admin/features/settings/data/settings_repository.dart';
import 'package:toolrent_admin/features/settings/domain/shop_app_update_validation.dart';
import 'package:toolrent_admin/features/settings/presentation/providers/settings_provider.dart';
import 'package:toolrent_admin/features/settings/presentation/screens/settings_screen.dart';

class _FakeAdminKeyNotifier extends AdminKeyNotifier {
  @override
  Future<ServiceAccountKey?> build() async => null;
}

Future<void> pumpSettings(
  WidgetTester tester,
  MockSettingsRepository repo, {
  Brightness brightness = Brightness.dark,
  double textScale = 1.0,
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: SettingsScreen()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> openVersionManagement(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Version Management'));
  await tester.pump();
  await tester.tap(find.text('Version Management'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

// Field order on the Version Management screen: latest shop
// app version, update link.
Finder versionField() => find.byType(TextField).at(0);
Finder urlField() => find.byType(TextField).at(1);

Future<void> tapSave(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Save Changes'));
  await tester.pump();
  await tester.tap(find.text('Save Changes'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('validation', () {
    test('version format X.Y.Z or X.Y.Z+N, empty allowed', () {
      expect(validateShopAppVersion(''), isNull);
      expect(validateShopAppVersion('1.0.0'), isNull);
      expect(validateShopAppVersion('1.0.0+1'), isNull);
      expect(validateShopAppVersion('9.9.9+99'), isNull);
      expect(validateShopAppVersion('1.0'), isNotNull);
      expect(validateShopAppVersion('v1.0.0'), isNotNull);
      expect(validateShopAppVersion('1.0.0+'), isNotNull);
      expect(validateShopAppVersion('abc'), isNotNull);
    });

    test('update link must be https, empty allowed', () {
      expect(validateShopAppUpdateUrl(''), isNull);
      expect(
        validateShopAppUpdateUrl(
          'https://play.google.com/store/apps/details?id=com.toolrent.shop',
        ),
        isNull,
      );
      expect(validateShopAppUpdateUrl('http://example.com'), isNotNull);
      expect(validateShopAppUpdateUrl('play.google.com'), isNotNull);
      expect(validateShopAppUpdateUrl('https://'), isNotNull);
    });

    test('link warning only when version set without link', () {
      expect(
        shopAppUpdateNeedsLinkWarning(version: '1.0.0+1', updateUrl: ''),
        isTrue,
      );
      expect(
        shopAppUpdateNeedsLinkWarning(
          version: '1.0.0+1',
          updateUrl: 'https://example.com',
        ),
        isFalse,
      );
      expect(
        shopAppUpdateNeedsLinkWarning(version: '', updateUrl: ''),
        isFalse,
      );
    });
  });

  group('repository', () {
    test('save stores version/link, never reverts maintenance', () async {
      final repo = MockSettingsRepository();
      await repo.setMaintenanceMode(true);
      await repo.saveShopAppUpdate('9.9.9+99', 'https://example.com/update');
      expect(repo.current.maintenanceMode, isTrue);
      expect(repo.current.shopAppVersion, '9.9.9+99');
      expect(repo.current.shopAppUpdateUrl, 'https://example.com/update');
    });

    test('maintenance toggle preserves version/link', () async {
      final repo = MockSettingsRepository(
        const PlatformSettings(
          platformName: 'ToolRent Pro',
          supportEmail: 'support@toolrent.com',
          maintenanceMode: false,
          shopAppVersion: '1.2.3+4',
          shopAppUpdateUrl: 'https://example.com/update',
        ),
      );
      await repo.setMaintenanceMode(true);
      expect(repo.current.shopAppVersion, '1.2.3+4');
      expect(repo.current.shopAppUpdateUrl, 'https://example.com/update');
    });

    test('fromMap defaults version/link to empty', () {
      final settings = PlatformSettings.fromMap({
        'platformName': 'X',
        'supportEmail': 'x@example.com',
        'maintenanceMode': false,
      });
      expect(settings.shopAppVersion, '');
      expect(settings.shopAppUpdateUrl, '');
    });
  });

  group('settings screen', () {
    testWidgets('shows stored version and link', (tester) async {
      final repo = MockSettingsRepository(
        const PlatformSettings(
          platformName: 'ToolRent Pro',
          supportEmail: 'support@toolrent.com',
          maintenanceMode: false,
          shopAppVersion: '1.2.3+4',
          shopAppUpdateUrl: 'https://example.com/update',
        ),
      );
      await pumpSettings(tester, repo);
      await openVersionManagement(tester);
      expect(find.text('Shop App Update'), findsOneWidget);
      expect(find.text('1.2.3+4'), findsOneWidget);
      expect(find.text('https://example.com/update'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('valid version + https link saves', (tester) async {
      final repo = MockSettingsRepository();
      await pumpSettings(tester, repo);
      await openVersionManagement(tester);
      await tester.ensureVisible(versionField());
      await tester.enterText(versionField(), '9.9.9+99');
      await tester.enterText(urlField(), 'https://example.com/update');
      await tester.pump();
      await tapSave(tester);
      expect(repo.current.shopAppVersion, '9.9.9+99');
      expect(repo.current.shopAppUpdateUrl, 'https://example.com/update');
      expect(find.text('Settings saved successfully!'), findsOneWidget);
    });

    testWidgets('invalid version blocks save with inline error', (
      tester,
    ) async {
      final repo = MockSettingsRepository();
      await pumpSettings(tester, repo);
      await openVersionManagement(tester);
      await tester.ensureVisible(versionField());
      await tester.enterText(versionField(), '1.0');
      await tester.pump();
      expect(find.text('Use the pubspec format, e.g. 1.0.0+1'), findsOneWidget);
      await tapSave(tester);
      expect(repo.current.shopAppVersion, '');
    });

    testWidgets('non-https link blocks save with inline error', (tester) async {
      final repo = MockSettingsRepository();
      await pumpSettings(tester, repo);
      await openVersionManagement(tester);
      await tester.ensureVisible(versionField());
      await tester.enterText(versionField(), '1.0.0+1');
      await tester.enterText(urlField(), 'http://example.com');
      await tester.pump();
      expect(
        find.text('Enter a full https link, e.g. the Play Store link'),
        findsOneWidget,
      );
      await tapSave(tester);
      expect(repo.current.shopAppVersion, '');
      expect(repo.current.shopAppUpdateUrl, '');
    });

    testWidgets('version without link warns; cancel keeps unsaved', (
      tester,
    ) async {
      final repo = MockSettingsRepository();
      await pumpSettings(tester, repo);
      await openVersionManagement(tester);
      await tester.ensureVisible(versionField());
      await tester.enterText(versionField(), '9.9.9+99');
      await tester.pump();
      await tapSave(tester);
      expect(find.text('Save without an update link?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.current.shopAppVersion, '');
    });

    testWidgets('version without link: Save Anyway stores it', (tester) async {
      final repo = MockSettingsRepository();
      await pumpSettings(tester, repo);
      await openVersionManagement(tester);
      await tester.ensureVisible(versionField());
      await tester.enterText(versionField(), '9.9.9+99');
      await tester.pump();
      await tapSave(tester);
      await tester.tap(find.text('Save Anyway'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.current.shopAppVersion, '9.9.9+99');
      expect(repo.current.shopAppUpdateUrl, '');
    });

    testWidgets('saving update fields never reverts maintenance', (
      tester,
    ) async {
      final repo = MockSettingsRepository(
        const PlatformSettings(
          platformName: 'ToolRent Pro',
          supportEmail: 'support@toolrent.com',
          maintenanceMode: true,
        ),
      );
      await pumpSettings(tester, repo);
      await openVersionManagement(tester);
      await tester.ensureVisible(versionField());
      await tester.enterText(versionField(), '9.9.9+99');
      await tester.enterText(urlField(), 'https://example.com/update');
      await tester.pump();
      await tapSave(tester);
      expect(repo.current.maintenanceMode, isTrue);
      expect(repo.current.shopAppVersion, '9.9.9+99');
    });

    for (final brightness in Brightness.values) {
      testWidgets('update card fits 360px $brightness 1.5x text', (
        tester,
      ) async {
        final repo = MockSettingsRepository();
        await pumpSettings(
          tester,
          repo,
          brightness: brightness,
          textScale: 1.5,
        );
        await openVersionManagement(tester);
        await tester.ensureVisible(find.text('Shop App Update'));
        await tester.pump();
        expect(find.text('Shop App Update'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
