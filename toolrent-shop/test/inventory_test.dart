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
import 'package:toolrent_shop/features/inventory/data/image_upload_client.dart';
import 'package:toolrent_shop/features/inventory/data/inventory_repository.dart';
import 'package:toolrent_shop/features/inventory/domain/inventory_logic.dart';
import 'package:toolrent_shop/features/inventory/domain/tool_item.dart';
import 'package:toolrent_shop/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:toolrent_shop/features/inventory/presentation/screens/categories_screen.dart';
import 'package:toolrent_shop/features/inventory/presentation/screens/tool_detail_screen.dart';
import 'package:toolrent_shop/features/inventory/presentation/screens/tool_form_screen.dart';
import 'package:toolrent_shop/features/inventory/presentation/screens/tools_screen.dart';

ShopSession session({String role = 'shop-admin'}) => ShopSession(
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
    maxTools: 5,
    active: true,
    features: ShopFeature.values,
    currentUsersCount: 3,
    currentToolsCount: 3,
  ),
  settings: PlatformSettings.defaults,
);

const categories = [
  ToolCategory(
    id: 'cat1',
    name: 'Power Drills And Drivers',
    slug: 'power-drills-and-drivers',
    iconKey: 'drill',
    colorValue: 0xFF0D6EFD,
  ),
  ToolCategory(
    id: 'cat2',
    name: 'Generators',
    slug: 'generators',
    iconKey: 'generator',
    colorValue: 0xFFF59E0B,
  ),
];

final tools = [
  const ToolItem(
    id: 't1',
    name: 'Angle Grinder 4 inch Heavy Duty',
    serialNumber: 'SN-1001',
    brand: 'Bosch',
    model: 'GWS 600',
    categoryId: 'cat1',
    categoryName: 'Power Drills And Drivers',
    dailyRate: 300,
    status: ToolStatus.available,
  ),
  const ToolItem(
    id: 't2',
    name: 'Generator 5kVA Silent',
    serialNumber: 'SN-2002',
    brand: 'Honda',
    model: 'EU70',
    categoryId: 'cat2',
    categoryName: 'Generators',
    dailyRate: 1500,
    condition: ToolCondition.fair,
    status: ToolStatus.rented,
  ),
  const ToolItem(
    id: 't3',
    name: 'Rotary Hammer Drill',
    brand: 'Makita',
    dailyRate: 450,
    status: ToolStatus.maintenance,
  ),
];

class FakeInventoryRepository implements InventoryRepository {
  ToolItem? createdTool;
  String? deletedCategoryId;

  @override
  Stream<List<ToolCategory>> watchCategories(String shopId) =>
      Stream.value(categories);

  @override
  Stream<List<ToolItem>> watchTools(String shopId) => Stream.value(tools);

  @override
  Future<void> createCategory(
    String shopId, {
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {}

  @override
  Future<void> updateCategory(
    String shopId,
    String categoryId, {
    required String name,
    required String iconKey,
    required int colorValue,
  }) async {}

  @override
  Future<void> deleteCategory(String shopId, ToolCategory category) async {
    deletedCategoryId = category.id;
  }

  @override
  Future<void> createTool(
    String shopId,
    ToolItem tool, {
    required String createdBy,
  }) async {
    createdTool = tool;
  }

  @override
  Future<void> updateTool(
    String shopId,
    ToolItem tool, {
    required String updatedByName,
    required bool conditionChanged,
  }) async {}

  @override
  Future<void> deleteTool(String shopId, ToolItem tool) async {}

  @override
  Future<void> updateToolStatus(
    String shopId,
    String toolId,
    ToolStatus status,
  ) async {}

  @override
  Future<void> updateToolCondition(
    String shopId,
    String toolId,
    ToolCondition condition, {
    required String updatedByName,
  }) async {}
}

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
  await tester.pump(const Duration(milliseconds: 100));
}

List<dynamic> inventoryOverrides({ShopSession? s}) {
  final sess = s ?? session();
  return [
    inventoryRepositoryProvider.overrideWithValue(FakeInventoryRepository()),
    toolsProvider.overrideWith((ref) => Stream.value(tools)),
    categoriesProvider.overrideWith((ref) => Stream.value(categories)),
    currentShopProvider.overrideWith((ref) => Stream.value(sess.shop)),
  ];
}

void main() {
  group('role matrix', () {
    test('owner and manager manage categories and tools', () {
      for (final role in [UserRole.shopAdmin, UserRole.manager]) {
        expect(canManageCategories(role), isTrue);
        expect(canManageTools(role), isTrue);
        expect(canChangeToolStatus(role), isTrue);
        expect(canUpdateToolCondition(role), isTrue);
      }
    });

    test('counter staff: status only', () {
      expect(canManageCategories(UserRole.counterStaff), isFalse);
      expect(canManageTools(UserRole.counterStaff), isFalse);
      expect(canChangeToolStatus(UserRole.counterStaff), isTrue);
      expect(canUpdateToolCondition(UserRole.counterStaff), isFalse);
    });

    test('floor staff: condition only', () {
      expect(canManageCategories(UserRole.floorStaff), isFalse);
      expect(canManageTools(UserRole.floorStaff), isFalse);
      expect(canChangeToolStatus(UserRole.floorStaff), isFalse);
      expect(canUpdateToolCondition(UserRole.floorStaff), isTrue);
    });
  });

  group('filter and validation', () {
    test('search matches name, serial, brand, category', () {
      expect(filterTools(tools, query: 'grinder').single.id, 't1');
      expect(filterTools(tools, query: 'sn-2002').single.id, 't2');
      expect(filterTools(tools, query: 'makita').single.id, 't3');
      expect(filterTools(tools, query: 'generators').single.id, 't2');
      expect(filterTools(tools, query: 'zzz'), isEmpty);
    });

    test('status and category filters combine', () {
      expect(filterTools(tools, status: ToolStatus.rented).single.id, 't2');
      expect(filterTools(tools, categoryId: 'cat1').single.id, 't1');
      expect(
        filterTools(tools, status: ToolStatus.available, categoryId: 'cat2'),
        isEmpty,
      );
    });

    test('tool counts by category', () {
      expect(toolCountsByCategory(tools), {'cat1': 1, 'cat2': 1});
    });

    test('slug, name and rate validation', () {
      expect(categorySlug('Power Drills & Drivers!'), 'power-drills-drivers');
      expect(categorySlug('  '), 'category');
      expect(validateCategoryName(''), isNotNull);
      expect(validateCategoryName('Ladders'), isNull);
      expect(validateToolName(''), isNotNull);
      expect(parseDailyRate('300'), 300);
      expect(parseDailyRate('₹1,500.50'), 1500.50);
      expect(parseDailyRate('-5'), isNull);
      expect(parseDailyRate('abc'), isNull);
      expect(validateDailyRate(''), isNotNull);
    });

    test('status values match dashboard count queries', () {
      expect(ToolStatus.available.value, 'available');
      expect(ToolStatus.reserved.value, 'reserved');
      expect(ToolStatus.rented.value, 'rented');
      expect(ToolStatus.maintenance.value, 'maintenance');
    });
  });

  group('image upload client', () {
    test('posts base64 with bearer token and parses urls', () async {
      late http.Request seen;
      final client = ImageUploadClient(
        tokenProvider: ({bool forceRefresh = false}) async => 'tok123',
        httpClient: MockClient((request) async {
          seen = request;
          return http.Response(
            jsonEncode({
              'url': 'https://i.ibb.co/a/tool.jpg',
              'displayUrl': 'https://i.ibb.co/a/tool-d.jpg',
              'thumbUrl': 'https://i.ibb.co/a/tool-t.jpg',
            }),
            201,
          );
        }),
      );
      final result = await client.uploadImage(
        imageBase64: 'aGVsbG8=',
        name: 'Angle Grinder',
      );
      expect(result.url, 'https://i.ibb.co/a/tool.jpg');
      expect(result.thumbUrl, 'https://i.ibb.co/a/tool-t.jpg');
      expect(seen.url.path, '/upload/image');
      expect(seen.headers['Authorization'], 'Bearer tok123');
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['imageBase64'], 'aGVsbG8=');
      expect(body['name'], 'Angle Grinder');
    });

    test('maps not-configured and too-large errors', () async {
      ImageUploadClient clientFor(String code, int status) => ImageUploadClient(
        tokenProvider: ({bool forceRefresh = false}) async => 'tok',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'error': code, 'message': 'server msg'}),
            status,
          ),
        ),
      );
      await expectLater(
        clientFor(
          'image-upload-not-configured',
          503,
        ).uploadImage(imageBase64: 'aGVsbG8='),
        throwsA(
          isA<ImageUploadException>().having(
            (e) => e.message,
            'message',
            contains('not set up yet'),
          ),
        ),
      );
      await expectLater(
        clientFor('image-too-large', 413).uploadImage(imageBase64: 'aGVsbG8='),
        throwsA(
          isA<ImageUploadException>().having(
            (e) => e.message,
            'message',
            contains('too large'),
          ),
        ),
      );
    });

    test('retries once with refreshed token after 401', () async {
      var calls = 0;
      final client = ImageUploadClient(
        tokenProvider: ({bool forceRefresh = false}) async =>
            forceRefresh ? 'fresh' : 'stale',
        httpClient: MockClient((request) async {
          calls++;
          if (request.headers['Authorization'] == 'Bearer stale') {
            return http.Response(jsonEncode({'error': 'unauthenticated'}), 401);
          }
          return http.Response(
            jsonEncode({'url': 'https://i.ibb.co/a/tool.jpg'}),
            201,
          );
        }),
      );
      final result = await client.uploadImage(imageBase64: 'aGVsbG8=');
      expect(result.url, contains('tool.jpg'));
      expect(calls, 2);
    });
  });

  group('inventory screens overflow', () {
    for (final brightness in Brightness.values) {
      testWidgets('tools list 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          Scaffold(body: ToolsScreen(session: session())),
          brightness: brightness,
          overrides: inventoryOverrides(),
        );
        expect(find.text('Angle Grinder 4 inch Heavy Duty'), findsOneWidget);
        expect(find.text('Tools 3 of 5'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('categories 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          CategoriesScreen(session: session()),
          brightness: brightness,
          overrides: inventoryOverrides(),
        );
        expect(find.text('Power Drills And Drivers'), findsOneWidget);
        expect(find.textContaining('1 tool'), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('tool form 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          ToolFormScreen(session: session()),
          brightness: brightness,
          overrides: inventoryOverrides(),
        );
        expect(find.text('Tool name *'), findsOneWidget);
        expect(find.text('Gallery'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('tool detail 360px $brightness', (tester) async {
        await pumpAt(
          tester,
          ToolDetailScreen(session: session(), toolId: 't1'),
          brightness: brightness,
          overrides: inventoryOverrides(),
        );
        expect(find.text('Angle Grinder 4 inch Heavy Duty'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pump();
        expect(find.text('Change status'), findsOneWidget);
        expect(find.text('Update condition'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('tools list large text 1.5x', (tester) async {
      await pumpAt(
        tester,
        Scaffold(body: ToolsScreen(session: session())),
        brightness: Brightness.light,
        textScale: 1.5,
        overrides: inventoryOverrides(),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('floor staff sees no Add Tool, counter sees no edit', (
      tester,
    ) async {
      final floor = session(role: 'floor-staff');
      await pumpAt(
        tester,
        Scaffold(body: ToolsScreen(session: floor)),
        brightness: Brightness.light,
        overrides: inventoryOverrides(s: floor),
      );
      expect(find.text('Add Tool'), findsNothing);

      final counter = session(role: 'counter-staff');
      await pumpAt(
        tester,
        ToolDetailScreen(session: counter, toolId: 't1'),
        brightness: Brightness.light,
        overrides: inventoryOverrides(s: counter),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pump();
      expect(find.text('Change status'), findsOneWidget);
      expect(find.text('Update condition'), findsNothing);
      expect(find.text('Edit'), findsNothing);
    });
  });
}
