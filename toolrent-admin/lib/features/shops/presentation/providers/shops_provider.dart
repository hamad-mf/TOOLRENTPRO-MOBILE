import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/shops_repository.dart';
import '../../domain/shop.dart';

final shopsRepositoryProvider = Provider<ShopsRepository>(
  (ref) => MockShopsRepository(),
);

/// Holds the shop list and applies in-memory CRUD on top of the
/// repository. Swap [shopsRepositoryProvider] for a Firestore
/// implementation later and this notifier stays as-is.
class ShopsNotifier extends Notifier<List<Shop>> {
  @override
  List<Shop> build() {
    // Rebuild (and reload) if the repository implementation changes,
    // e.g. when the mock is swapped for Firestore.
    ref.watch(shopsRepositoryProvider);
    // load() assigns state only after its await, so this does not
    // set state during build.
    load();
    return const [];
  }

  ShopsRepository get _repository => ref.read(shopsRepositoryProvider);

  Future<void> load() async {
    state = await _repository.fetchShops();
  }

  Shop? byId(String id) {
    for (final shop in state) {
      if (shop.id == id) return shop;
    }
    return null;
  }

  bool isSlugTaken(String slug, {String? excludingId}) {
    final normalized = slug.trim().toLowerCase();
    return state.any(
      (shop) => shop.id != excludingId && shop.slug.toLowerCase() == normalized,
    );
  }

  Future<void> addShop(Shop shop) async {
    await _repository.createShop(shop);
    state = [shop, ...state];
  }

  Future<void> updateShop(Shop shop) async {
    await _repository.updateShop(shop);
    state = [
      for (final item in state)
        if (item.id == shop.id) shop else item,
    ];
  }

  Future<void> setActive(String shopId, bool active) async {
    final shop = byId(shopId);
    if (shop == null) return;
    await updateShop(shop.copyWith(active: active, updatedAt: DateTime.now()));
  }

  Future<void> deleteShop(String shopId) async {
    await _repository.deleteShop(shopId);
    state = state.where((shop) => shop.id != shopId).toList();
  }
}

final shopsProvider = NotifierProvider<ShopsNotifier, List<Shop>>(
  ShopsNotifier.new,
);
