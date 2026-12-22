import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/features/auth/data/auth_repository.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/dashboard/presentation/screens/main_shell.dart';
import 'package:toolrent_shop/features/notifications/data/notification_service.dart';
import 'package:toolrent_shop/features/notifications/domain/notification_logic.dart';
import 'package:toolrent_shop/features/notifications/presentation/providers/notification_provider.dart';

class FakeNotificationService implements NotificationService {
  final List<String> calls = [];

  @override
  Future<void> initialize() async => calls.add('initialize');

  @override
  Future<void> registerDevice({
    required String uid,
    required String shopId,
    required String appVersion,
  }) async => calls.add('register:$uid:$shopId:$appVersion');

  @override
  Future<void> unregisterDevice({
    required String uid,
    required String shopId,
  }) async => calls.add('unregister:$uid:$shopId');
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository(this.events);

  final List<String> events;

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
  Future<void> signOut() async => events.add('signOut');

  @override
  Stream<AppUser?> watchProfile(String uid) => Stream.value(null);

  @override
  Stream<Shop?> watchShop(String shopId) => Stream.value(null);

  @override
  Stream<PlatformSettings> watchSettings() =>
      Stream.value(PlatformSettings.defaults);

  @override
  Future<DashboardCounts> fetchCounts(String shopId) async =>
      const DashboardCounts();
}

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

void main() {
  group('tokenHash / deviceDocId', () {
    test('stable, 16 lowercase hex chars', () {
      final hash = tokenHash('fcm-token-abc:APA91bExample');
      expect(hash, tokenHash('fcm-token-abc:APA91bExample'));
      expect(hash, matches(RegExp(r'^[0-9a-f]{16}$')));
    });

    test('different tokens hash differently', () {
      expect(tokenHash('token-a'), isNot(tokenHash('token-b')));
      expect(tokenHash(''), isNot(tokenHash('a')));
    });

    test('device doc id is uid + hash', () {
      expect(
        deviceDocId(uid: 'u1', token: 'token-a'),
        'u1_${tokenHash('token-a')}',
      );
      // Same install, different user: different document.
      expect(
        deviceDocId(uid: 'u1', token: 'token-a'),
        isNot(deviceDocId(uid: 'u2', token: 'token-a')),
      );
    });
  });

  group('deviceDocData', () {
    test('carries uid, token, platform, version, timestamp', () {
      final data = deviceDocData(
        uid: 'u1',
        token: 'token-a',
        appVersion: '1.0.0+1',
        updatedAt: 'SERVER_TS',
      );
      expect(data, {
        'uid': 'u1',
        'token': 'token-a',
        'platform': 'android',
        'appVersion': '1.0.0+1',
        'updatedAt': 'SERVER_TS',
      });
    });
  });

  group('extractNotificationContent', () {
    test('notification payload wins over data', () {
      expect(
        extractNotificationContent(
          notificationTitle: 'Rental due',
          notificationBody: 'Drill is overdue',
          data: const {'title': 'Data title', 'body': 'Data body'},
        ),
        const NotificationContent(
          title: 'Rental due',
          body: 'Drill is overdue',
        ),
      );
    });

    test('data-only message falls back to data title/body', () {
      expect(
        extractNotificationContent(
          data: const {'title': 'New rental', 'body': 'Ladder, 2 days'},
        ),
        const NotificationContent(title: 'New rental', body: 'Ladder, 2 days'),
      );
    });

    test('missing pieces fall back individually', () {
      expect(
        extractNotificationContent(
          notificationTitle: 'Title only',
          data: const {'body': 'Data body'},
        ),
        const NotificationContent(title: 'Title only', body: 'Data body'),
      );
    });

    test('body without title gets the ToolRent fallback title', () {
      expect(
        extractNotificationContent(notificationBody: 'Shop update'),
        const NotificationContent(
          title: notificationFallbackTitle,
          body: 'Shop update',
        ),
      );
    });

    test('nothing to show returns null (silent data message)', () {
      expect(extractNotificationContent(), isNull);
      expect(
        extractNotificationContent(
          notificationTitle: '  ',
          notificationBody: '',
          data: const {'type': 'sync'},
        ),
        isNull,
      );
    });

    test('trims whitespace and ignores non-string data', () {
      expect(
        extractNotificationContent(data: const {'title': '  Hi  ', 'body': 42}),
        const NotificationContent(title: 'Hi', body: ''),
      );
    });
  });

  group('localNotificationId', () {
    test('stable and positive for a message id', () {
      final id = localNotificationId('msg-123');
      expect(id, localNotificationId('msg-123'));
      expect(id, greaterThanOrEqualTo(0));
      expect(id, lessThan(0x80000000));
    });

    test('different messages get different ids', () {
      expect(localNotificationId('msg-1'), isNot(localNotificationId('msg-2')));
    });

    test('falls back to the seed when message id is missing', () {
      expect(
        localNotificationId(null, fallbackSeed: 'Title|Body'),
        localNotificationId('', fallbackSeed: 'Title|Body'),
      );
    });
  });

  group('registration + logout wiring', () {
    testWidgets('shell registers the device once with app version', (
      tester,
    ) async {
      final service = FakeNotificationService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationServiceProvider.overrideWithValue(service),
            installedAppVersionProvider.overrideWith((ref) async => '1.2.3+4'),
            dashboardCountsProvider.overrideWith(
              (ref) async => const DashboardCounts(),
            ),
          ],
          child: const MaterialApp(
            home: MainShell(
              session: ShopSession(
                user: profile,
                shop: shop,
                settings: PlatformSettings.defaults,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.calls, ['register:u1:shop1:1.2.3+4']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('signOutWithDeviceCleanup unregisters before sign-out', (
      tester,
    ) async {
      final events = <String>[];
      final service = FakeNotificationService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationServiceProvider.overrideWithValue(service),
            authRepositoryProvider.overrideWithValue(
              FakeAuthRepository(events),
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () =>
                    signOutWithDeviceCleanup(ref, uid: 'u1', shopId: 'shop1'),
                child: const Text('Sign out'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(service.calls, ['unregister:u1:shop1']);
      expect(events, ['signOut']);
    });

    testWidgets('cleanup derives uid/shop from the current profile', (
      tester,
    ) async {
      final events = <String>[];
      final service = FakeNotificationService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationServiceProvider.overrideWithValue(service),
            authRepositoryProvider.overrideWithValue(
              FakeAuthRepository(events),
            ),
            currentProfileProvider.overrideWith((ref) => Stream.value(profile)),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                // Keep the profile stream alive, as the gate does.
                ref.watch(currentProfileProvider);
                return ElevatedButton(
                  onPressed: () => signOutWithDeviceCleanup(ref),
                  child: const Text('Sign out'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(service.calls, ['unregister:u1:shop1']);
      expect(events, ['signOut']);
    });
  });
}
