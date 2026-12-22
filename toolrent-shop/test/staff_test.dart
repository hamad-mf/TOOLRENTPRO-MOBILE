import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toolrent_shop/core/theme/app_theme.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/staff/data/staff_server_client.dart';
import 'package:toolrent_shop/features/staff/domain/staff_logic.dart';
import 'package:toolrent_shop/features/staff/presentation/providers/staff_provider.dart';
import 'package:toolrent_shop/features/staff/presentation/screens/staff_form_screen.dart';
import 'package:toolrent_shop/features/staff/presentation/screens/staff_screen.dart';

AppUser user({
  String id = 'u2',
  String name = 'Rahul Kumar',
  String email = 'rahul@example.com',
  String role = 'counter-staff',
  bool active = true,
}) => AppUser(
  id: id,
  displayName: name,
  email: email,
  roleValue: role,
  shopId: 'shop1',
  active: active,
);

ShopSession ownerSession({int currentUsers = 3, int maxUsers = 5}) =>
    ShopSession(
      user: user(
        id: 'u1',
        name: 'A Very Long Shop Owner Name',
        email: 'owner@averylongshopname.example.com',
        role: 'shop-admin',
      ),
      shop: Shop(
        id: 'shop1',
        name: 'A Very Long Power Tool Rental Shop Name',
        slug: 'long-shop',
        systemName: '',
        maxUsers: maxUsers,
        maxTools: 500,
        active: true,
        features: ShopFeature.values,
        currentUsersCount: currentUsers,
        currentToolsCount: 42,
      ),
      settings: PlatformSettings.defaults,
    );

StaffServerClient clientWith(
  Future<http.Response> Function(http.Request) handler, {
  List<bool>? refreshCalls,
}) {
  return StaffServerClient(
    baseUrl: 'https://server.example.com',
    tokenProvider: ({bool forceRefresh = false}) async {
      refreshCalls?.add(forceRefresh);
      return forceRefresh ? 'fresh-token' : 'token-123';
    },
    httpClient: MockClient((request) => handler(request)),
  );
}

void main() {
  group('staff logic', () {
    test('owner sorts first, then name', () {
      final sorted = sortStaff([
        user(id: 'a', name: 'Zoya', role: 'manager'),
        user(id: 'b', name: 'Owner', role: 'shop-admin'),
        user(id: 'c', name: 'Amal', role: 'floor-staff'),
      ]);
      expect(sorted.map((u) => u.id), ['b', 'c', 'a']);
    });

    test('search matches name and email, case-insensitive', () {
      final staff = [user(), user(id: 'x', name: 'Meera', email: 'm@x.io')];
      expect(filterStaff(staff, 'RAHUL').length, 1);
      expect(filterStaff(staff, 'm@x').single.id, 'x');
      expect(filterStaff(staff, '').length, 2);
      expect(filterStaff(staff, 'nobody'), isEmpty);
    });

    test('owner cannot manage another shop-admin', () {
      expect(
        canManageTarget(
          currentUid: 'u1',
          target: user(id: 'u9', role: 'shop-admin'),
        ),
        isFalse,
      );
      expect(
        canManageTarget(
          currentUid: 'u1',
          target: user(id: 'u1'),
        ),
        isTrue,
      );
      expect(
        canManageTarget(
          currentUid: 'u1',
          target: user(role: 'manager'),
        ),
        isTrue,
      );
    });

    test('assignable roles exclude shop-admin and super-admin', () {
      expect(assignableStaffRoles, [
        UserRole.manager,
        UserRole.counterStaff,
        UserRole.floorStaff,
      ]);
    });
  });

  group('staff server client', () {
    test('create sends token + JSON, parses result', () async {
      late http.Request seen;
      final client = clientWith((request) async {
        seen = request;
        return http.Response(
          jsonEncode({'uid': 'new1', 'passwordEmailSent': true}),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await client.createStaff(
        displayName: ' Rahul ',
        email: 'Rahul@Example.com',
        role: UserRole.counterStaff,
      );

      expect(result.uid, 'new1');
      expect(result.passwordEmailSent, isTrue);
      expect(seen.method, 'POST');
      expect(seen.url.path, '/staff/create');
      expect(seen.headers['Authorization'], 'Bearer token-123');
      expect(jsonDecode(seen.body), {
        'displayName': 'Rahul',
        'email': 'rahul@example.com',
        'role': 'counter-staff',
      });
    });

    test('patch/delete/reset hit the right paths', () async {
      final seen = <String>[];
      final client = clientWith((request) async {
        seen.add('${request.method} ${request.url.path} ${request.body}');
        return http.Response('{"uid":"u2"}', 200);
      });

      await client.updateStaff('u2', active: false);
      await client.updateStaff(
        'u2',
        displayName: 'New',
        role: UserRole.manager,
      );
      await client.sendPasswordReset('u2');
      await client.deleteStaff('u2');

      expect(seen[0], 'PATCH /staff/u2 {"active":false}');
      expect(seen[1], 'PATCH /staff/u2 {"displayName":"New","role":"manager"}');
      expect(seen[2], startsWith('POST /staff/u2/password-reset'));
      expect(seen[3], startsWith('DELETE /staff/u2'));
    });

    test('server error codes map to friendly messages', () async {
      final client = clientWith(
        (_) async => http.Response(
          jsonEncode({
            'error': 'email-already-exists',
            'message': 'An account with this email already exists.',
          }),
          409,
        ),
      );
      await expectLater(
        client.createStaff(
          displayName: 'Rahul',
          email: 'rahul@example.com',
          role: UserRole.manager,
        ),
        throwsA(
          isA<StaffServerException>()
              .having((e) => e.code, 'code', 'email-already-exists')
              .having(
                (e) => e.message,
                'message',
                'An account with this email already exists.',
              ),
        ),
      );
      expect(
        mapStaffServerError('user-limit-reached', serverMessage: 'full (5/5)'),
        'full (5/5)',
      );
      expect(mapStaffServerError('rate-limited'), contains('Wait a minute'));
      expect(mapStaffServerError(null), contains('Something went wrong'));
    });

    test('401 refreshes token once and retries', () async {
      final refreshCalls = <bool>[];
      var attempts = 0;
      final client = clientWith((request) async {
        attempts++;
        if (attempts == 1) {
          return http.Response(
            jsonEncode({'error': 'unauthenticated', 'message': 'expired'}),
            401,
          );
        }
        expect(request.headers['Authorization'], 'Bearer fresh-token');
        return http.Response('{"uid":"u2","deleted":true}', 200);
      }, refreshCalls: refreshCalls);

      await client.deleteStaff('u2');
      expect(attempts, 2);
      expect(refreshCalls, [false, true]);
    });

    test('missing token fails before any request', () async {
      final client = StaffServerClient(
        tokenProvider: ({bool forceRefresh = false}) async => null,
        httpClient: MockClient((_) async => fail('must not be called')),
      );
      await expectLater(
        client.deleteStaff('u2'),
        throwsA(
          isA<StaffServerException>().having(
            (e) => e.message,
            'message',
            contains('session has expired'),
          ),
        ),
      );
    });

    test('network failure maps to friendly message', () async {
      final client = clientWith(
        (_) async => throw http.ClientException('connection reset'),
      );
      await expectLater(
        client.deleteStaff('u2'),
        throwsA(
          isA<StaffServerException>().having(
            (e) => e.message,
            'message',
            contains('Network error'),
          ),
        ),
      );
    });
  });

  group('staff UI overflow', () {
    Future<void> pumpAt(
      WidgetTester tester,
      Widget child, {
      required Brightness brightness,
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
            home: child,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    final staff = [
      user(
        id: 'u1',
        name: 'A Very Long Shop Owner Name',
        email: 'owner@averylongshopname.example.com',
        role: 'shop-admin',
      ),
      user(id: 'u2', name: 'Rahul Kumar With A Long Name', role: 'manager'),
      user(
        id: 'u3',
        name: 'Meera',
        email: 'meera@averylongshopname.example.com',
        role: 'floor-staff',
        active: false,
      ),
    ];

    for (final brightness in Brightness.values) {
      testWidgets('staff list fits 360px $brightness', (tester) async {
        final session = ownerSession();
        await pumpAt(
          tester,
          StaffScreen(session: session),
          brightness: brightness,
          overrides: [
            staffListProvider.overrideWith((ref) => Stream.value(staff)),
            currentShopProvider.overrideWith(
              (ref) => Stream.value(session.shop),
            ),
          ],
        );
        expect(find.text('Users 3 of 5'), findsOneWidget);
        expect(find.text('You'), findsOneWidget);
        expect(find.text('Disabled'), findsOneWidget);
        expect(find.text('Add Staff'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('staff list full state fits 360px $brightness', (
        tester,
      ) async {
        final session = ownerSession(currentUsers: 5, maxUsers: 5);
        await pumpAt(
          tester,
          StaffScreen(session: session),
          brightness: brightness,
          overrides: [
            staffListProvider.overrideWith((ref) => Stream.value(staff)),
            currentShopProvider.overrideWith(
              (ref) => Stream.value(session.shop),
            ),
          ],
        );
        expect(find.textContaining('User limit reached'), findsOneWidget);
        final fab = tester.widget<FloatingActionButton>(
          find.byType(FloatingActionButton),
        );
        expect(fab.onPressed, isNull);
        expect(tester.takeException(), isNull);
      });

      testWidgets('add staff form fits 360px $brightness', (tester) async {
        await pumpAt(tester, const StaffFormScreen(), brightness: brightness);
        expect(find.text('Add Staff'), findsWidgets);
        expect(find.text('Counter Staff'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('edit staff form fits 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          StaffFormScreen(staff: staff[1]),
          brightness: brightness,
        );
        expect(find.text('Edit Staff'), findsOneWidget);
        expect(find.textContaining('cannot be changed'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
