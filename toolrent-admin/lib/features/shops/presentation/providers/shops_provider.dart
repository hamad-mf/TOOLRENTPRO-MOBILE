import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/shops_repository.dart';
import '../../domain/shop.dart';

final shopsRepositoryProvider = Provider<ShopsRepository>(
  (ref) => FirestoreShopsRepository(),
);

/// Holds the shop list, driven live by the repository stream
/// (Firestore snapshots in the real app).
class ShopsNotifier extends Notifier<List<Shop>> {
  StreamSubscription<List<Shop>>? _subscription;

  @override
  List<Shop> build() {
    final repository = ref.watch(shopsRepositoryProvider);
    _subscription?.cancel();
    _subscription = repository.watchShops().listen(
      (shops) => state = shops,
      // Keep the last known list on stream errors (e.g. rules not
      // deployed yet); pull-to-refresh surfaces the error instead.
      onError: (_) {},
    );
    ref.onDispose(() => _subscription?.cancel());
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
    final created = await _repository.createShop(shop);
    if (!state.any((item) => item.id == created.id)) {
      state = [created, ...state];
    }
  }

  Future<void> updateShop(Shop shop) async {
    await _repository.updateShop(shop);
    state = [
      for (final item in state)
        if (item.id == shop.id) shop else item,
    ];
  }

  /// Partial subscription update (see
  /// ShopsRepository.updateSubscription for the sentinel rules).
  /// Applies the same partial change to local state so the detail /
  /// subscription screens reflect it immediately; the live stream
  /// then confirms it.
  Future<void> updateSubscription(
    String shopId, {
    Object? dueDay = subscriptionDueDayUnset,
    List<String>? paidMonths,
  }) async {
    await _repository.updateSubscription(
      shopId,
      dueDay: dueDay,
      paidMonths: paidMonths,
    );
    state = [
      for (final item in state)
        if (item.id == shopId)
          item.copyWith(
            // copyWith: omitting keeps, null disables. Passing the
            // current value when dueDay was omitted is equivalent.
            subscriptionDueDay: identical(dueDay, subscriptionDueDayUnset)
                ? item.subscriptionDueDay
                : dueDay as int?,
            subscriptionPaidMonths: paidMonths == null
                ? item.subscriptionPaidMonths
                : (paidMonths.toSet().toList()..sort()),
            updatedAt: DateTime.now(),
          )
        else
          item,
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
