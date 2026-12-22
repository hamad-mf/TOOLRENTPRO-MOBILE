import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../domain/shop.dart';

/// Data layer for shops (`shops/{shopId}` in Firestore).
///
/// The UI only talks to this interface (through [ShopsNotifier]).
/// [FirestoreShopsRepository] is the real implementation;
/// [MockShopsRepository] remains for widget tests.
///
/// Counts: `currentUsersCount` is maintained by the users repository
/// (incremented/decremented in the same batch as the user document
/// write). `currentToolsCount` stays 0 until the Shop app maintains
/// it. Neither is recomputed on read.
abstract class ShopsRepository {
  Stream<List<Shop>> watchShops();
  Future<List<Shop>> fetchShops();

  /// Creates a shop and returns it with its real Firestore id
  /// (the incoming [Shop.id] is a temporary client-side id).
  Future<Shop> createShop(Shop shop);
  Future<void> updateShop(Shop shop);
  Future<void> deleteShop(String shopId);
}

class FirestoreShopsRepository implements ShopsRepository {
  FirestoreShopsRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _shops =>
      _firestore.collection('shops');

  @override
  Stream<List<Shop>> watchShops() {
    return _shops
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => Shop.fromMap(doc.id, decodeFirestoreDates(doc.data())),
              )
              .toList(),
        );
  }

  @override
  Future<List<Shop>> fetchShops() async {
    final snapshot = await _shops.orderBy('createdAt', descending: true).get();
    return snapshot.docs
        .map((doc) => Shop.fromMap(doc.id, decodeFirestoreDates(doc.data())))
        .toList();
  }

  @override
  Future<Shop> createShop(Shop shop) async {
    final doc = _shops.doc();
    await doc.set(encodeFirestoreDates(shop.toMap()));
    return Shop(
      id: doc.id,
      name: shop.name,
      slug: shop.slug,
      systemName: shop.systemName,
      phone: shop.phone,
      phoneNormalized: shop.phoneNormalized,
      email: shop.email,
      maxUsers: shop.maxUsers,
      maxTools: shop.maxTools,
      active: shop.active,
      features: shop.features,
      currentUsersCount: shop.currentUsersCount,
      currentToolsCount: shop.currentToolsCount,
      createdAt: shop.createdAt,
      updatedAt: shop.updatedAt,
    );
  }

  @override
  Future<void> updateShop(Shop shop) {
    // Merge so fields maintained elsewhere (counts) are not clobbered
    // by a stale copy held by the form.
    return _shops
        .doc(shop.id)
        .set(encodeFirestoreDates(shop.toMap()), SetOptions(merge: true));
  }

  @override
  Future<void> deleteShop(String shopId) {
    return _shops.doc(shopId).delete();
  }
}

/// In-memory mock implementation with realistic demo data.
/// Changes live for the app session only — nothing is persisted yet.
class MockShopsRepository implements ShopsRepository {
  MockShopsRepository({List<Shop>? seed})
    : _shops = List.of(seed ?? _seedShops);

  final List<Shop> _shops;

  @override
  Stream<List<Shop>> watchShops() async* {
    yield List.unmodifiable(_shops);
  }

  @override
  Future<List<Shop>> fetchShops() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return List.unmodifiable(_shops);
  }

  @override
  Future<Shop> createShop(Shop shop) async {
    _shops.insert(0, shop);
    return shop;
  }

  @override
  Future<void> updateShop(Shop shop) async {
    final index = _shops.indexWhere((item) => item.id == shop.id);
    if (index != -1) _shops[index] = shop;
  }

  @override
  Future<void> deleteShop(String shopId) async {
    _shops.removeWhere((item) => item.id == shopId);
  }
}

final List<Shop> _seedShops = [
  Shop(
    id: 'shop-1',
    name: 'Udma Tools Rent',
    slug: 'udma-tools-rent',
    systemName: 'Udma Tools Rent',
    maxUsers: 10,
    maxTools: 200,
    active: true,
    features: ShopFeature.values,
    currentUsersCount: 4,
    currentToolsCount: 86,
    createdAt: DateTime(2026, 7, 4),
    updatedAt: DateTime(2026, 12, 10),
  ),
  Shop(
    id: 'shop-2',
    name: 'Tools Point',
    slug: 'tools-point',
    systemName: 'Tools Point',
    maxUsers: 5,
    maxTools: 100,
    active: true,
    features: const [
      ShopFeature.categories,
      ShopFeature.toolsInventory,
      ShopFeature.customers,
      ShopFeature.rentals,
      ShopFeature.reports,
    ],
    currentUsersCount: 3,
    currentToolsCount: 54,
    createdAt: DateTime(2026, 8, 12),
    updatedAt: DateTime(2026, 12, 8),
  ),
  Shop(
    id: 'shop-3',
    name: 'Kochi Power Rentals',
    slug: 'kochi-power-rentals',
    systemName: 'Kochi Power Rentals',
    maxUsers: 5,
    maxTools: 100,
    active: true,
    features: const [
      ShopFeature.toolsInventory,
      ShopFeature.customers,
      ShopFeature.rentals,
    ],
    currentUsersCount: 2,
    currentToolsCount: 41,
    createdAt: DateTime(2026, 9, 2),
    updatedAt: DateTime(2026, 11, 28),
  ),
  Shop(
    id: 'shop-4',
    name: 'Thrissur Tool House',
    slug: 'thrissur-tool-house',
    systemName: 'Thrissur Tool House',
    maxUsers: 2,
    maxTools: 40,
    active: true,
    features: const [ShopFeature.toolsInventory, ShopFeature.rentals],
    currentUsersCount: 2,
    currentToolsCount: 27,
    createdAt: DateTime(2026, 10, 15),
    updatedAt: DateTime(2026, 12, 1),
  ),
  Shop(
    id: 'shop-5',
    name: 'Malabar Equipments',
    slug: 'malabar-equipments',
    systemName: 'Malabar Equipments',
    maxUsers: 2,
    maxTools: 40,
    active: false,
    features: const [
      ShopFeature.toolsInventory,
      ShopFeature.customers,
      ShopFeature.rentals,
    ],
    currentUsersCount: 1,
    currentToolsCount: 18,
    createdAt: DateTime(2026, 10, 30),
    updatedAt: DateTime(2026, 11, 20),
  ),
  Shop(
    id: 'shop-6',
    name: 'Lagos Generator Hire',
    slug: 'lagos-generator-hire',
    systemName: 'Lagos Generator Hire',
    maxUsers: 10,
    maxTools: 200,
    active: true,
    features: ShopFeature.values,
    currentUsersCount: 6,
    currentToolsCount: 112,
    createdAt: DateTime(2026, 11, 18),
    updatedAt: DateTime(2026, 12, 15),
  ),
];
