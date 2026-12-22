import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/notification_service.dart';

/// The notification service. Tests override this with a fake so
/// no Firebase/platform channel is touched.
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => FirebaseNotificationService.shared,
);

/// Who a device registration belongs to: the admitted session's
/// user + shop. A record so family instances compare by value.
typedef NotificationRegistrationTarget = ({String uid, String shopId});

/// Registers this install for push notifications for [target].
///
/// Watched by `MainShell`, which only mounts for a fully
/// admitted session (valid profile + active shop), so the
/// permission prompt never appears on the login, maintenance, or
/// access-denied screens. Returns void and never affects what
/// the gate renders — no splash/flicker. Waits for the installed
/// version to finish loading before registering, so registration
/// (and the permission prompt) happens exactly once with the
/// real `appVersion`; the service also dedupes repeat calls.
final notificationRegistrationProvider = Provider.autoDispose
    .family<void, NotificationRegistrationTarget>((ref, target) {
      final service = ref.watch(notificationServiceProvider);
      final versionState = ref.watch(installedAppVersionProvider);
      if (versionState.isLoading) return;
      final appVersion = versionState.value ?? '';
      unawaited(
        service.registerDevice(
          uid: target.uid,
          shopId: target.shopId,
          appVersion: appVersion,
        ),
      );
    });

/// Signs out, first deleting this install's device document
/// (best effort, while Firestore rules still allow it) so the
/// shop stops pushing to this phone for this user.
///
/// Pass [uid]/[shopId] when the caller knows the session (main
/// shell); otherwise they are read from the current profile
/// (maintenance / access-denied screens). Cleanup failures never
/// block sign-out.
Future<void> signOutWithDeviceCleanup(
  WidgetRef ref, {
  String? uid,
  String? shopId,
}) async {
  try {
    var effectiveUid = uid;
    var effectiveShopId = shopId;
    if (effectiveUid == null || effectiveShopId == null) {
      final profile = ref.read(currentProfileProvider).value;
      effectiveUid ??= profile?.id;
      effectiveShopId ??= profile?.shopId;
    }
    if (effectiveUid != null &&
        effectiveUid.isNotEmpty &&
        effectiveShopId != null &&
        effectiveShopId.isNotEmpty) {
      await ref
          .read(notificationServiceProvider)
          .unregisterDevice(uid: effectiveUid, shopId: effectiveShopId);
    }
  } catch (_) {
    // Best effort only; sign out regardless.
  }
  await ref.read(authRepositoryProvider).signOut();
}
