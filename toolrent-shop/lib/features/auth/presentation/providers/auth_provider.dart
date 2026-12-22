import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../data/auth_repository.dart';
import '../../domain/app_user.dart';
import '../../domain/session.dart';
import '../../domain/shop.dart';
import '../../domain/subscription_logic.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(),
);

/// Signed-in Firebase user, or null when signed out. Session
/// persists across app restarts (Firebase Auth default).
final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// Profile document of the signed-in user.
///
/// Selects only the uid: auth re-emissions for the same user
/// (token refresh, cache-then-server) must not tear down and
/// recreate the profile stream, which would flip every dependent
/// screen back to its loading state.
final currentProfileProvider = StreamProvider<AppUser?>((ref) {
  final uid = ref.watch(authStateProvider.select((state) => state.value?.uid));
  if (uid == null) return Stream.value(null);
  return ref.watch(authRepositoryProvider).watchProfile(uid);
});

/// Shop id of the signed-in user, or null. Dependents select this
/// instead of watching the whole profile, so a profile re-emission
/// with the same shopId never recreates their streams.
final currentShopIdProvider = Provider<String?>(
  (ref) =>
      ref.watch(currentProfileProvider.select((state) => state.value?.shopId)),
);

/// The signed-in user's shop document.
final currentShopProvider = StreamProvider<Shop?>((ref) {
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) return Stream.value(null);
  return ref.watch(authRepositoryProvider).watchShop(shopId);
});

/// Installed app version in pubspec format (`1.0.0+1`), read
/// from the platform package info. Empty string when it cannot
/// be read — the force-update check fails open on empty, and
/// My Shop shows a placeholder instead of a wrong version.
final installedAppVersionProvider = FutureProvider<String>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    if (info.version.isEmpty) return '';
    return info.buildNumber.isEmpty
        ? info.version
        : '${info.version}+${info.buildNumber}';
  } catch (_) {
    return '';
  }
});

/// Platform settings (hard maintenance block, force-update
/// version/link, support email).
final platformSettingsProvider = StreamProvider<PlatformSettings>(
  (ref) => ref.watch(authRepositoryProvider).watchSettings(),
);

/// Dashboard counters for the current shop.
final dashboardCountsProvider = FutureProvider<DashboardCounts>((ref) {
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) {
    return Future.value(const DashboardCounts());
  }
  return ref.watch(authRepositoryProvider).fetchCounts(shopId);
});

/// Today, date-only, for subscription evaluation. The signed-in
/// gate invalidates this on app resume, so leaving the app open
/// (or backgrounded) across midnight re-evaluates the banner /
/// payment block against the new day without a restart.
/// autoDispose: once nobody watches it (signed out), the next
/// sign-in computes a fresh date instead of reusing a stale one.
final todayProvider = Provider.autoDispose<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

/// Subscription status of [shop] as of [today]. A missing shop
/// (still loading / denied) is disabled — the gate's denial and
/// splash paths handle those states, never the payment block.
SubscriptionStatus subscriptionStatusFor(Shop? shop, DateTime today) {
  if (shop == null) return SubscriptionStatus.disabled;
  return subscriptionStatus(
    dueDay: shop.subscriptionDueDay,
    paidMonths: shop.subscriptionPaidMonths,
    today: today,
  );
}
