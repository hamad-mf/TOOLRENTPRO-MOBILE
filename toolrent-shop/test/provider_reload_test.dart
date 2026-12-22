import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/features/auth/data/auth_repository.dart';
import 'package:toolrent_shop/features/auth/domain/app_user.dart';
import 'package:toolrent_shop/features/auth/domain/session.dart';
import 'package:toolrent_shop/features/auth/domain/shop.dart';
import 'package:toolrent_shop/features/auth/presentation/providers/auth_provider.dart';
import 'package:toolrent_shop/features/staff/presentation/providers/staff_provider.dart';

/// Regression tests for the staff-list reload loop (2026-12-22):
/// providers that only need the shopId/uid watched the whole
/// profile/auth state, so every re-emission recreated their
/// Firestore streams and flipped screens back to loading.
class _FakeUser implements User {
  _FakeUser(this.uid);

  @override
  final String uid;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingRepository implements AuthRepository {
  int watchProfileCalls = 0;
  int watchShopCalls = 0;
  int fetchCountsCalls = 0;

  static const shop = Shop(
    id: 'shop1',
    name: 'Test Shop',
    slug: 'test-shop',
    systemName: '',
    maxUsers: 5,
    maxTools: 100,
    active: true,
    features: [],
    currentUsersCount: 2,
    currentToolsCount: 0,
  );

  @override
  Stream<User?> authStateChanges() => const Stream.empty();

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> signOut() async {}

  @override
  Stream<AppUser?> watchProfile(String uid) {
    watchProfileCalls++;
    return Stream.value(_profile());
  }

  @override
  Stream<Shop?> watchShop(String shopId) {
    watchShopCalls++;
    return Stream.value(shop);
  }

  @override
  Stream<PlatformSettings> watchSettings() =>
      Stream.value(PlatformSettings.defaults);

  @override
  Future<DashboardCounts> fetchCounts(String shopId) async {
    fetchCountsCalls++;
    return const DashboardCounts(totalTools: 3);
  }
}

AppUser _profile({String name = 'Owner'}) => AppUser(
  id: 'u1',
  displayName: name,
  email: 'owner@example.com',
  roleValue: 'shop-admin',
  shopId: 'shop1',
  active: true,
);

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('model equality', () {
    test('identical AppUser/Shop instances are equal', () {
      expect(_profile(), _profile());
      expect(_profile().hashCode, _profile().hashCode);
      expect(_profile(name: 'Other'), isNot(_profile()));
      expect(_CountingRepository.shop, _CountingRepository.shop);
      const sameShop = Shop(
        id: 'shop1',
        name: 'Test Shop',
        slug: 'test-shop',
        systemName: '',
        maxUsers: 5,
        maxTools: 100,
        active: true,
        features: [],
        currentUsersCount: 2,
        currentToolsCount: 0,
      );
      expect(sameShop, _CountingRepository.shop);
      expect(sameShop.hashCode, _CountingRepository.shop.hashCode);
    });
  });

  group('provider reload regression', () {
    test('profile re-emissions with same shopId do not recreate '
        'shop/counts streams or flicker loading', () async {
      final repo = _CountingRepository();
      final profileController = StreamController<AppUser?>();
      addTearDown(profileController.close);

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          currentProfileProvider.overrideWith(
            (ref) => profileController.stream,
          ),
        ],
      );
      addTearDown(container.dispose);

      final shopStates = <AsyncValue<Shop?>>[];
      container.listen(
        currentShopProvider,
        (_, next) => shopStates.add(next),
        fireImmediately: true,
      );
      container.listen(dashboardCountsProvider, (_, _) {});

      profileController.add(_profile());
      await _settle();
      expect(container.read(currentShopProvider).value?.id, 'shop1');
      expect(repo.watchShopCalls, 1);
      expect(repo.fetchCountsCalls, 1);
      final statesAfterFirstLoad = shopStates.length;

      // Identical re-emission (cache-then-server) and a changed
      // profile that keeps the same shopId.
      profileController.add(_profile());
      await _settle();
      profileController.add(_profile(name: 'Owner Renamed'));
      await _settle();

      expect(
        repo.watchShopCalls,
        1,
        reason: 'shop stream must not be recreated for same shopId',
      );
      expect(
        repo.fetchCountsCalls,
        1,
        reason: 'counts must not refetch for same shopId',
      );
      final laterStates = shopStates.sublist(statesAfterFirstLoad);
      expect(
        laterStates.where((s) => s.isLoading),
        isEmpty,
        reason: 'no loading flicker after first load',
      );
    });

    test(
      'staff list stream is not recreated on profile re-emissions',
      () async {
        var factoryCalls = 0;
        final profileController = StreamController<AppUser?>();
        addTearDown(profileController.close);

        final container = ProviderContainer(
          overrides: [
            currentProfileProvider.overrideWith(
              (ref) => profileController.stream,
            ),
            staffStreamFactoryProvider.overrideWithValue((shopId) {
              factoryCalls++;
              return Stream.value([_profile()]);
            }),
          ],
        );
        addTearDown(container.dispose);

        final states = <AsyncValue<List<AppUser>>>[];
        container.listen(
          staffListProvider,
          (_, next) => states.add(next),
          fireImmediately: true,
        );

        profileController.add(_profile());
        await _settle();
        expect(container.read(staffListProvider).value?.length, 1);
        expect(factoryCalls, 1);
        final statesAfterFirstLoad = states.length;

        profileController.add(_profile());
        await _settle();
        profileController.add(_profile(name: 'Owner Renamed'));
        await _settle();

        expect(
          factoryCalls,
          1,
          reason:
              'staff Firestore stream must survive profile '
              're-emissions with the same shopId',
        );
        expect(
          states.sublist(statesAfterFirstLoad).where((s) => s.isLoading),
          isEmpty,
          reason: 'staff list must not flicker back to loading',
        );
      },
    );

    test(
      'auth re-emissions with same uid do not recreate profile stream',
      () async {
        final repo = _CountingRepository();
        final authController = StreamController<User?>();
        addTearDown(authController.close);

        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            authStateProvider.overrideWith((ref) => authController.stream),
          ],
        );
        addTearDown(container.dispose);

        container.listen(currentProfileProvider, (_, _) {});
        authController.add(_FakeUser('u1'));
        await _settle();
        expect(container.read(currentProfileProvider).value?.id, 'u1');
        expect(repo.watchProfileCalls, 1);

        authController.add(_FakeUser('u1'));
        await _settle();
        expect(
          repo.watchProfileCalls,
          1,
          reason: 'profile stream must not be recreated for same uid',
        );
      },
    );
  });
}
