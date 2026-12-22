import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toolrent_admin/core/theme/app_theme.dart';
import 'package:toolrent_admin/features/admin_key/domain/service_account_key.dart';
import 'package:toolrent_admin/features/admin_key/presentation/providers/admin_key_provider.dart';
import 'package:toolrent_admin/features/settings/data/notification_server_client.dart';
import 'package:toolrent_admin/features/settings/data/settings_repository.dart';
import 'package:toolrent_admin/features/settings/presentation/providers/settings_provider.dart';
import 'package:toolrent_admin/features/settings/presentation/screens/settings_screen.dart';
import 'package:toolrent_admin/features/shops/data/shops_repository.dart';
import 'package:toolrent_admin/features/shops/domain/shop.dart';
import 'package:toolrent_admin/features/shops/presentation/providers/shops_provider.dart';
import 'package:toolrent_admin/shared/widgets/feedback/status_badge.dart';

class _FakeAdminKeyNotifier extends AdminKeyNotifier {
  _FakeAdminKeyNotifier(this.key);

  final ServiceAccountKey? key;

  @override
  Future<ServiceAccountKey?> build() async => key;
}

class _FakeNotificationClient implements NotificationServerClient {
  _FakeNotificationClient({this.result, this.error});

  NotificationSendResult? result;
  Object? error;
  final calls =
      <({String title, String body, bool all, List<String>? shopIds})>[];

  @override
  Future<NotificationSendResult> send({
    required String title,
    required String body,
    bool all = false,
    List<String>? shopIds,
  }) async {
    calls.add((title: title, body: body, all: all, shopIds: shopIds));
    final failure = error;
    if (failure != null) throw failure;
    return result ??
        const NotificationSendResult(
          targetShops: 3,
          devices: 5,
          sent: 5,
          failed: 0,
          invalidRemoved: 1,
        );
  }
}

Shop _shop(String id, String name, {bool active = true}) => Shop(
  id: id,
  name: name,
  slug: id,
  systemName: name,
  phone: '9876543210',
  maxUsers: 5,
  maxTools: 100,
  active: active,
  features: const [],
  currentUsersCount: 1,
  currentToolsCount: 10,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

List<Shop> _seedShops() => [
  _shop('shop-alpha', 'Alpha Tools'),
  _shop('shop-kochi', 'Kochi Power Rentals'),
  _shop('shop-tools-point', 'Tools Point'),
  _shop('shop-closed', 'Closed Shop', active: false),
];

Future<void> pumpMenu(
  WidgetTester tester, {
  MockSettingsRepository? repo,
  ServiceAccountKey? key,
  NotificationServerClient? client,
  Brightness brightness = Brightness.dark,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(
          repo ?? MockSettingsRepository(),
        ),
        adminKeyProvider.overrideWith(() => _FakeAdminKeyNotifier(key)),
        shopsRepositoryProvider.overrideWithValue(
          MockShopsRepository(seed: _seedShops()),
        ),
        notificationServerClientProvider.overrideWithValue(
          client ?? _FakeNotificationClient(),
        ),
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

Future<void> openMenuItem(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(find.text(label), 100);
  await tester.pump();
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> tapSendNotification(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Send Notification'));
  await tester.pump();
  await tester.tap(find.text('Send Notification'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> confirmSend(WidgetTester tester) async {
  expect(find.text('Send notification?'), findsOneWidget);
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text('Send')),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('settings menu', () {
    testWidgets('renders 5 items with status chips', (tester) async {
      final repo = MockSettingsRepository(
        const PlatformSettings(
          platformName: 'ToolRent Pro',
          supportEmail: 'support@toolrent.com',
          maintenanceMode: true,
          shopAppVersion: '1.2.3+4',
          shopAppUpdateUrl: 'https://example.com/update',
        ),
      );
      await pumpMenu(
        tester,
        repo: repo,
        key: const ServiceAccountKey(
          projectId: 'toolrent-pro',
          clientEmail: 'admin@toolrent-pro.iam.gserviceaccount.com',
          privateKey: 'unused-in-test',
          rawJson: '{}',
        ),
      );

      for (final label in [
        'Platform Identity',
        'Version Management',
        'Maintenance Mode',
        'Service Account Key',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Status chips.
      expect(find.text('ToolRent Pro'), findsOneWidget);
      expect(find.text('1.2.3+4'), findsOneWidget);
      expect(find.text('ON'), findsOneWidget);
      expect(
        find.text('admin@toolrent-pro.iam.gserviceaccount.com'),
        findsOneWidget,
      );
      final onBadge = tester.widget<StatusBadge>(
        find.widgetWithText(StatusBadge, 'ON'),
      );
      expect(onBadge.color, AppTheme.darkTheme.colorScheme.error);

      await tester.scrollUntilVisible(find.text('Send Notifications'), 100);
      await tester.pump();
      expect(find.text('Send Notifications'), findsOneWidget);
      expect(find.text('Push'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chips show Not set / OFF / Not imported by default', (
      tester,
    ) async {
      await pumpMenu(tester);
      expect(find.text('Not set'), findsOneWidget); // version
      expect(find.text('OFF'), findsOneWidget);
      expect(find.text('Not imported'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('partial saves', () {
    const seeded = PlatformSettings(
      platformName: 'ToolRent Pro',
      supportEmail: 'support@toolrent.com',
      maintenanceMode: true,
      shopAppVersion: '1.2.3+4',
      shopAppUpdateUrl: 'https://example.com/update',
    );

    test('repository saves touch only their own fields', () async {
      final repo = MockSettingsRepository(seeded);

      await repo.savePlatformIdentity('Renamed', 'new@example.com');
      expect(repo.current.platformName, 'Renamed');
      expect(repo.current.supportEmail, 'new@example.com');
      expect(repo.current.shopAppVersion, '1.2.3+4');
      expect(repo.current.shopAppUpdateUrl, 'https://example.com/update');
      expect(repo.current.maintenanceMode, isTrue);

      await repo.saveShopAppUpdate('9.9.9+99', 'https://example.com/new');
      expect(repo.current.shopAppVersion, '9.9.9+99');
      expect(repo.current.shopAppUpdateUrl, 'https://example.com/new');
      expect(repo.current.platformName, 'Renamed');
      expect(repo.current.supportEmail, 'new@example.com');
      expect(repo.current.maintenanceMode, isTrue);

      await repo.setMaintenanceMode(false);
      expect(repo.current.maintenanceMode, isFalse);
      expect(repo.current.platformName, 'Renamed');
      expect(repo.current.shopAppVersion, '9.9.9+99');
    });

    testWidgets('identity screen save leaves other sections unchanged', (
      tester,
    ) async {
      final repo = MockSettingsRepository(seeded);
      await pumpMenu(tester, repo: repo);
      await openMenuItem(tester, 'Platform Identity');

      await tester.enterText(find.byType(TextField).at(0), 'Renamed');
      await tester.enterText(find.byType(TextField).at(1), 'new@example.com');
      await tester.tap(find.text('Save Changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.current.platformName, 'Renamed');
      expect(repo.current.supportEmail, 'new@example.com');
      expect(repo.current.shopAppVersion, '1.2.3+4');
      expect(repo.current.shopAppUpdateUrl, 'https://example.com/update');
      expect(repo.current.maintenanceMode, isTrue);
      expect(find.text('Settings saved successfully!'), findsOneWidget);
    });

    testWidgets('version screen save leaves other sections unchanged', (
      tester,
    ) async {
      final repo = MockSettingsRepository(seeded);
      await pumpMenu(tester, repo: repo);
      await openMenuItem(tester, 'Version Management');

      await tester.enterText(find.byType(TextField).at(0), '9.9.9+99');
      await tester.enterText(
        find.byType(TextField).at(1),
        'https://example.com/new',
      );
      await tester.tap(find.text('Save Changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.current.shopAppVersion, '9.9.9+99');
      expect(repo.current.shopAppUpdateUrl, 'https://example.com/new');
      expect(repo.current.platformName, 'ToolRent Pro');
      expect(repo.current.supportEmail, 'support@toolrent.com');
      expect(repo.current.maintenanceMode, isTrue);
    });
  });

  group('send notifications', () {
    testWidgets('validates title, body and selection', (tester) async {
      final client = _FakeNotificationClient();
      await pumpMenu(tester, client: client);
      await openMenuItem(tester, 'Send Notifications');

      await tapSendNotification(tester);
      expect(find.text('Enter a notification title'), findsOneWidget);
      expect(find.text('Enter a notification message'), findsOneWidget);
      expect(client.calls, isEmpty);

      await tester.enterText(find.byType(TextField).at(0), 'Hello');
      await tester.enterText(find.byType(TextField).at(1), 'Message body');
      await tester.ensureVisible(find.text('Select shops'));
      await tester.tap(find.text('Select shops'));
      await tester.pump();
      await tapSendNotification(tester);
      expect(find.text('Select at least one shop'), findsOneWidget);
      expect(find.text('0 selected'), findsOneWidget);
      expect(client.calls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('search, select and send to selected shops shows result', (
      tester,
    ) async {
      final client = _FakeNotificationClient(
        result: const NotificationSendResult(
          targetShops: 1,
          devices: 2,
          sent: 2,
          failed: 0,
          invalidRemoved: 0,
        ),
      );
      await pumpMenu(tester, client: client);
      await openMenuItem(tester, 'Send Notifications');

      await tester.enterText(find.byType(TextField).at(0), ' Hello ');
      await tester.enterText(find.byType(TextField).at(1), ' Message body ');
      await tester.ensureVisible(find.text('Select shops'));
      await tester.tap(find.text('Select shops'));
      await tester.pump();

      // Inactive shops are never listed.
      expect(find.text('Closed Shop'), findsNothing);
      // Search filters the list.
      await tester.ensureVisible(find.byType(TextField).at(2));
      await tester.enterText(find.byType(TextField).at(2), 'kochi');
      await tester.pump();
      expect(find.text('Kochi Power Rentals'), findsOneWidget);
      expect(find.text('Tools Point'), findsNothing);

      await tester.ensureVisible(find.text('Kochi Power Rentals'));
      await tester.tap(find.text('Kochi Power Rentals'));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);

      // Select all / none cover active shops only.
      await tester.enterText(find.byType(TextField).at(2), '');
      await tester.pump();
      await tester.ensureVisible(find.text('Select all'));
      await tester.tap(find.text('Select all'));
      await tester.pump();
      expect(find.text('3 selected'), findsOneWidget);
      await tester.tap(find.text('Select none'));
      await tester.pump();
      expect(find.text('0 selected'), findsOneWidget);
      await tester.ensureVisible(find.text('Kochi Power Rentals'));
      await tester.tap(find.text('Kochi Power Rentals'));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);

      await tapSendNotification(tester);
      expect(find.text('Send "Hello" to 1 selected shop?'), findsOneWidget);
      await confirmSend(tester);

      expect(client.calls, hasLength(1));
      expect(client.calls.single.title, 'Hello');
      expect(client.calls.single.body, 'Message body');
      expect(client.calls.single.all, isFalse);
      expect(client.calls.single.shopIds, ['shop-kochi']);

      expect(find.text('Notification sent'), findsOneWidget);
      expect(find.text('Target shops: 1'), findsOneWidget);
      expect(find.text('Devices: 2'), findsOneWidget);
      expect(find.text('Sent: 2'), findsOneWidget);
      expect(find.text('Failed: 0'), findsOneWidget);
      expect(find.text('Invalid tokens removed: 0'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('all shops sends all:true with audience count', (tester) async {
      final client = _FakeNotificationClient();
      await pumpMenu(tester, client: client);
      await openMenuItem(tester, 'Send Notifications');

      await tester.enterText(find.byType(TextField).at(0), 'Update');
      await tester.enterText(find.byType(TextField).at(1), 'New version out');
      await tapSendNotification(tester);
      expect(find.text('Send "Update" to all 3 active shops?'), findsOneWidget);
      await confirmSend(tester);

      expect(client.calls.single.all, isTrue);
      expect(client.calls.single.shopIds, isNull);
      expect(find.text('Notification sent'), findsOneWidget);
      expect(find.text('Target shops: 3'), findsOneWidget);
      expect(find.text('Devices: 5'), findsOneWidget);
      expect(find.text('Sent: 5'), findsOneWidget);
      expect(find.text('Invalid tokens removed: 1'), findsOneWidget);
    });

    testWidgets('zero devices shows friendly explanation', (tester) async {
      final client = _FakeNotificationClient(
        result: const NotificationSendResult(
          targetShops: 3,
          devices: 0,
          sent: 0,
          failed: 0,
          invalidRemoved: 0,
        ),
      );
      await pumpMenu(tester, client: client);
      await openMenuItem(tester, 'Send Notifications');
      await tester.enterText(find.byType(TextField).at(0), 'Update');
      await tester.enterText(find.byType(TextField).at(1), 'Hello shops');
      await tapSendNotification(tester);
      await confirmSend(tester);

      expect(find.text('No devices reached'), findsOneWidget);
      expect(
        find.textContaining('open the updated Shop app once'),
        findsWidgets,
      );
      expect(find.text('Devices: 0'), findsOneWidget);
    });

    testWidgets('all failed shows Notification failed with code and hint', (
      tester,
    ) async {
      final client = _FakeNotificationClient(
        result: const NotificationSendResult(
          targetShops: 1,
          devices: 1,
          sent: 0,
          failed: 1,
          invalidRemoved: 0,
          errorSummary: [
            NotificationErrorSummary(
              code: 'messaging/third-party-auth-error',
              count: 1,
              hint: 'Enable the Firebase Cloud Messaging API.',
            ),
          ],
        ),
      );
      await pumpMenu(tester, client: client);
      await openMenuItem(tester, 'Send Notifications');
      await tester.enterText(find.byType(TextField).at(0), 'Update');
      await tester.enterText(find.byType(TextField).at(1), 'Hello shops');
      await tapSendNotification(tester);
      await confirmSend(tester);

      expect(find.text('Notification failed'), findsOneWidget);
      expect(find.text('Notification sent'), findsNothing);
      expect(find.text('messaging/third-party-auth-error ×1'), findsOneWidget);
      expect(
        find.text('Enable the Firebase Cloud Messaging API.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('partial send title and unknown code without hint', (
      tester,
    ) async {
      final client = _FakeNotificationClient(
        result: const NotificationSendResult(
          targetShops: 1,
          devices: 2,
          sent: 1,
          failed: 1,
          invalidRemoved: 0,
          errorSummary: [
            NotificationErrorSummary(code: 'messaging/new-code', count: 1),
          ],
        ),
      );
      await pumpMenu(tester, client: client);
      await openMenuItem(tester, 'Send Notifications');
      await tester.enterText(find.byType(TextField).at(0), 'Update');
      await tester.enterText(find.byType(TextField).at(1), 'Hello shops');
      await tapSendNotification(tester);
      await confirmSend(tester);

      expect(find.text('Notification partially sent'), findsOneWidget);
      expect(find.text('messaging/new-code ×1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('send failure shows mapped error, keeps form', (tester) async {
      final client = _FakeNotificationClient(
        error: const NotificationSendException(
          'Only the super admin can send notifications.',
        ),
      );
      await pumpMenu(tester, client: client);
      await openMenuItem(tester, 'Send Notifications');
      await tester.enterText(find.byType(TextField).at(0), 'Update');
      await tester.enterText(find.byType(TextField).at(1), 'Hello shops');
      await tapSendNotification(tester);
      await confirmSend(tester);

      expect(
        find.text('Only the super admin can send notifications.'),
        findsOneWidget,
      );
      expect(find.text('Update'), findsOneWidget);
    });
  });

  group('notification server client', () {
    HttpNotificationServerClient clientWith(
      http.Client httpClient, {
      Duration timeout = const Duration(seconds: 5),
    }) => HttpNotificationServerClient(
      httpClient: httpClient,
      idTokenProvider: () async => 'token-123',
      timeout: timeout,
    );

    test('posts all:true with bearer token and parses result', () async {
      http.Request? captured;
      final client = clientWith(
        MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'targetShops': 3,
              'devices': 5,
              'sent': 4,
              'failed': 1,
              'invalidRemoved': 2,
              'errorSummary': [
                {
                  'code': 'messaging/sender-id-mismatch',
                  'count': 1,
                  'hint': 'Different project.',
                },
                {'code': 42, 'count': 9},
                'junk',
              ],
            }),
            200,
          );
        }),
      );

      final result = await client.send(title: 'Hi', body: 'Body', all: true);

      expect(
        captured!.url.toString(),
        'https://toolrent-server.onrender.com/notifications/send',
      );
      expect(captured!.headers['Authorization'], 'Bearer token-123');
      expect(jsonDecode(captured!.body), {
        'title': 'Hi',
        'body': 'Body',
        'all': true,
      });
      expect(result.targetShops, 3);
      expect(result.devices, 5);
      expect(result.sent, 4);
      expect(result.failed, 1);
      expect(result.invalidRemoved, 2);
      expect(result.errorSummary, hasLength(1));
      expect(result.errorSummary.single.code, 'messaging/sender-id-mismatch');
      expect(result.errorSummary.single.count, 1);
      expect(result.errorSummary.single.hint, 'Different project.');
    });

    test('posts shopIds for selected shops', () async {
      http.Request? captured;
      final client = clientWith(
        MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'targetShops': 1,
              'devices': 1,
              'sent': 1,
              'failed': 0,
              'invalidRemoved': 0,
            }),
            200,
          );
        }),
      );

      await client.send(title: 'Hi', body: 'Body', shopIds: ['shop-1']);

      expect(jsonDecode(captured!.body), {
        'title': 'Hi',
        'body': 'Body',
        'shopIds': ['shop-1'],
      });
    });

    test('maps server {error, message} to the message', () async {
      final client = clientWith(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': 'forbidden',
              'message': 'Only the super admin can send notifications.',
            }),
            403,
          ),
        ),
      );

      await expectLater(
        client.send(title: 'Hi', body: 'Body', all: true),
        throwsA(
          isA<NotificationSendException>()
              .having(
                (e) => e.message,
                'message',
                'Only the super admin can send notifications.',
              )
              .having((e) => e.errorCode, 'errorCode', 'forbidden')
              .having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
    });

    test('maps network failure to a friendly message', () async {
      final client = clientWith(
        MockClient((_) async => throw http.ClientException('boom')),
      );

      await expectLater(
        client.send(title: 'Hi', body: 'Body', all: true),
        throwsA(
          isA<NotificationSendException>().having(
            (e) => e.message,
            'message',
            contains('Could not reach the notification server'),
          ),
        ),
      );
    });

    test('maps timeout to a friendly message', () async {
      final client = clientWith(
        MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        client.send(title: 'Hi', body: 'Body', all: true),
        throwsA(
          isA<NotificationSendException>().having(
            (e) => e.message,
            'message',
            contains('took too long to respond'),
          ),
        ),
      );
    });

    test('signed-out user never hits the network', () async {
      var called = false;
      final client = HttpNotificationServerClient(
        httpClient: MockClient((_) async {
          called = true;
          return http.Response('{}', 200);
        }),
        idTokenProvider: () async => null,
      );

      await expectLater(
        client.send(title: 'Hi', body: 'Body', all: true),
        throwsA(
          isA<NotificationSendException>().having(
            (e) => e.message,
            'message',
            contains('not signed in'),
          ),
        ),
      );
      expect(called, isFalse);
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('menu + notifications fit 360px $brightness', (tester) async {
      await pumpMenu(tester, brightness: brightness);
      await tester.scrollUntilVisible(find.text('Send Notifications'), 100);
      await tester.pump();
      expect(tester.takeException(), isNull);

      await openMenuItem(tester, 'Send Notifications');
      expect(find.text('Push Notification'), findsOneWidget);
      await tester.ensureVisible(find.text('Select shops'));
      await tester.tap(find.text('Select shops'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Send Notification'),
        100,
        // Text fields add their own Scrollables; use the page's.
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('3 selected'), findsNothing);
      expect(find.text('0 selected'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
