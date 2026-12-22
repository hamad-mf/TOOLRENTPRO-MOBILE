import 'dart:async';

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
/// Sentinel for [ShopsRepository.updateSubscription]: distinguishes
/// "leave subscriptionDueDay unchanged" (omit the argument) from
/// "set it to null" (disable the subscription).
const Object subscriptionDueDayUnset = Object();

/// Validates/normalizes an updateSubscription call into the partial
/// field map to write (without updatedAt, which each implementation
/// adds). Throws [ArgumentError] on an invalid due day or a
/// malformed paid-month key, so bad data never reaches Firestore.
Map<String, dynamic> subscriptionUpdateFields({
  Object? dueDay = subscriptionDueDayUnset,
  List<String>? paidMonths,
}) {
  final fields = <String, dynamic>{};
  if (!identical(dueDay, subscriptionDueDayUnset)) {
    if (dueDay != null && (dueDay is! int || dueDay < 1 || dueDay > 31)) {
      throw ArgumentError.value(
        dueDay,
        'dueDay',
        'Must be null (disabled) or an int from 1 to 31',
      );
    }
    fields['subscriptionDueDay'] = dueDay;
  }
  if (paidMonths != null) {
    final pattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');
    for (final month in paidMonths) {
      if (!pattern.hasMatch(month)) {
        throw ArgumentError.value(
          month,
          'paidMonths',
          'Entries must be "YYYY-MM" strings',
        );
      }
    }
    fields['subscriptionPaidMonths'] = paidMonths.toSet().toList()..sort();
  }
  return fields;
}

abstract class ShopsRepository {
  Stream<List<Shop>> watchShops();
  Future<List<Shop>> fetchShops();

  /// Creates a shop and returns it with its real Firestore id
  /// (the incoming [Shop.id] is a temporary client-side id).
  Future<Shop> createShop(Shop shop);
  Future<void> updateShop(Shop shop);

  /// Partial subscription update: writes only the given
  /// subscription field(s) plus `updatedAt`, never the whole shop
  /// document. Omit [dueDay] to leave it unchanged, pass null to
  /// disable the subscription, or 1-31 to set it. Omit
  /// [paidMonths] to leave it unchanged. A call with neither is a
  /// no-op.
  Future<void> updateSubscription(
    String shopId, {
    Object? dueDay = subscriptionDueDayUnset,
    List<String>? paidMonths,
  });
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
      subscriptionDueDay: shop.subscriptionDueDay,
      subscriptionPaidMonths: shop.subscriptionPaidMonths,
    );
  }

  @override
  Future<void> updateShop(Shop shop) {
    // Merge so fields maintained elsewhere (counts) are not clobbered
    // by a stale copy held by the form. Subscription fields are
    // stripped entirely: they are written only by
    // updateSubscription, so saving the shop form (even from a
    // stale copy) can never wipe the due day / paid months.
    final map = encodeFirestoreDates(shop.toMap())
      ..remove('subscriptionDueDay')
      ..remove('subscriptionPaidMonths');
    return _shops.doc(shop.id).set(map, SetOptions(merge: true));
  }

  @override
  Future<void> updateSubscription(
    String shopId, {
    Object? dueDay = subscriptionDueDayUnset,
    List<String>? paidMonths,
  }) {
    final fields = subscriptionUpdateFields(
      dueDay: dueDay,
      paidMonths: paidMonths,
    );
    if (fields.isEmpty) return Future.value();
    // update() (not set/merge): partial write of just these fields
    // + updatedAt, and it fails rather than creating a ghost shop
    // document if the shop was deleted.
    return _shops.doc(shopId).update({
      ...fields,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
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
  final _changes = StreamController<List<Shop>>.broadcast();

  void _emit() => _changes.add(List.unmodifiable(_shops));

  @override
  Stream<List<Shop>> watchShops() async* {
    yield List.unmodifiable(_shops);
    yield* _changes.stream;
  }

  @override
  Future<List<Shop>> fetchShops() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return List.unmodifiable(_shops);
  }

  @override
  Future<Shop> createShop(Shop shop) async {
    _shops.insert(0, shop);
    _emit();
    return shop;
  }

  @override
  Future<void> updateShop(Shop shop) async {
    final index = _shops.indexWhere((item) => item.id == shop.id);
    if (index == -1) return;
    // Mirror Firestore updateShop: subscription fields are not
    // written here, so the stored values survive a form save.
    final existing = _shops[index];
    _shops[index] = shop.copyWith(
      subscriptionDueDay: existing.subscriptionDueDay,
      subscriptionPaidMonths: existing.subscriptionPaidMonths,
    );
    _emit();
  }

  @override
  Future<void> updateSubscription(
    String shopId, {
    Object? dueDay = subscriptionDueDayUnset,
    List<String>? paidMonths,
  }) async {
    final fields = subscriptionUpdateFields(
      dueDay: dueDay,
      paidMonths: paidMonths,
    );
    if (fields.isEmpty) return;
    final index = _shops.indexWhere((item) => item.id == shopId);
    if (index == -1) return;
    final existing = _shops[index];
    _shops[index] = existing.copyWith(
      // copyWith treats omission as "keep" and null as "disable",
      // matching the sentinel handling validated above.
      subscriptionDueDay: fields.containsKey('subscriptionDueDay')
          ? fields['subscriptionDueDay'] as int?
          : existing.subscriptionDueDay,
      subscriptionPaidMonths: fields.containsKey('subscriptionPaidMonths')
          ? fields['subscriptionPaidMonths'] as List<String>
          : existing.subscriptionPaidMonths,
      updatedAt: DateTime.now(),
    );
    _emit();
  }

  @override
  Future<void> deleteShop(String shopId) async {
    _shops.removeWhere((item) => item.id == shopId);
    _emit();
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
