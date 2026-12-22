import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth_repository.dart';
import '../../domain/app_user.dart';
import '../../domain/session.dart';
import '../../domain/shop.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(),
);

/// Signed-in Firebase user, or null when signed out. Session
/// persists across app restarts (Firebase Auth default).
final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// Profile document of the signed-in user.
final currentProfileProvider = StreamProvider<AppUser?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(null);
  return ref.watch(authRepositoryProvider).watchProfile(user.uid);
});

/// The signed-in user's shop document.
final currentShopProvider = StreamProvider<Shop?>((ref) {
  final shopId = ref.watch(currentProfileProvider).value?.shopId;
  if (shopId == null || shopId.isEmpty) return Stream.value(null);
  return ref.watch(authRepositoryProvider).watchShop(shopId);
});

/// Platform settings (maintenance banner, support email).
final platformSettingsProvider = StreamProvider<PlatformSettings>(
  (ref) => ref.watch(authRepositoryProvider).watchSettings(),
);

/// Dashboard counters for the current shop.
final dashboardCountsProvider = FutureProvider<DashboardCounts>((ref) {
  final shopId = ref.watch(currentProfileProvider).value?.shopId;
  if (shopId == null || shopId.isEmpty) {
    return Future.value(const DashboardCounts());
  }
  return ref.watch(authRepositoryProvider).fetchCounts(shopId);
});
