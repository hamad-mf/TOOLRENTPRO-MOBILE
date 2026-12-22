import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../firebase_options.dart';
import '../domain/notification_logic.dart';

/// Push notifications for the Shop app.
///
/// Behind an interface + provider (see
/// presentation/providers/notification_provider.dart) so widget
/// tests can substitute a fake and never touch Firebase.
///
/// Every method is best-effort and never throws: notifications
/// must never block login, logout, or the UI.
abstract class NotificationService {
  /// Creates the Android notification channel and wires up
  /// foreground display + tap handling. Idempotent. Called from
  /// `main()` at startup so the channel exists before any
  /// background notification can arrive.
  Future<void> initialize();

  /// Requests notification permission, gets the FCM token and
  /// saves it to `shops/{shopId}/devices/{uid}_{tokenHash}`.
  /// Deduped per (uid, shopId, appVersion); token refreshes
  /// re-save automatically while registered.
  Future<void> registerDevice({
    required String uid,
    required String shopId,
    required String appVersion,
  });

  /// Deletes this install's device document for the user.
  /// Call BEFORE sign-out, while Firestore rules still allow it.
  Future<void> unregisterDevice({required String uid, required String shopId});
}

/// Local-notification icon. The app has no `@mipmap/ic_launcher`;
/// the launcher icon is the vector `@drawable/ic_launcher`
/// (also the manifest `android:icon`). A dedicated monochrome
/// small icon would render crisper in the status bar — swap the
/// resource here and in the manifest meta-data when one exists.
const _notificationIcon = '@drawable/ic_launcher';

/// Initializes flutter_local_notifications and creates the
/// high-importance ToolRent channel. Shared by the foreground
/// service and the background-message isolate.
Future<void> initializeLocalNotifications(
  FlutterLocalNotificationsPlugin plugin,
) async {
  await plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings(_notificationIcon),
    ),
    // Tapping a notification just opens the app (no deep link yet).
    onDidReceiveNotificationResponse: (_) {},
  );
  await plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(
        const AndroidNotificationChannel(
          notificationChannelId,
          notificationChannelName,
          description: notificationChannelDescription,
          importance: Importance.high,
        ),
      );
}

/// Shows [content] as a local notification on the ToolRent
/// channel. Used for foreground FCM messages (Android does not
/// display those itself) and data-only background messages.
Future<void> showLocalNotification(
  FlutterLocalNotificationsPlugin plugin,
  RemoteMessage message,
  NotificationContent content,
) {
  return plugin.show(
    id: localNotificationId(
      message.messageId,
      fallbackSeed: '${content.title}|${content.body}',
    ),
    title: content.title,
    body: content.body.isEmpty ? null : content.body,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        notificationChannelId,
        notificationChannelName,
        channelDescription: notificationChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        icon: _notificationIcon,
      ),
    ),
  );
}

/// FCM background/terminated handler. Registered in `main()` via
/// `FirebaseMessaging.onBackgroundMessage`; runs in its own
/// isolate, so Firebase must be initialized here again.
///
/// Messages with a `notification` payload are displayed by the
/// system into the manifest's default channel — nothing to do.
/// Data-only messages with `data['title']`/`data['body']` are
/// shown as local notifications so they are not silently lost.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Already initialized, or unavailable: display below does
    // not depend on it.
  }
  if (message.notification != null) return;
  final content = extractNotificationContent(data: message.data);
  if (content == null) return;
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    await initializeLocalNotifications(plugin);
    await showLocalNotification(plugin, message, content);
  } catch (_) {
    // Best effort only.
  }
}

class _Registration {
  const _Registration({
    required this.uid,
    required this.shopId,
    required this.appVersion,
    required this.token,
  });

  final String uid;
  final String shopId;
  final String appVersion;
  final String token;

  _Registration copyWith({String? token}) => _Registration(
    uid: uid,
    shopId: shopId,
    appVersion: appVersion,
    token: token ?? this.token,
  );
}

class FirebaseNotificationService implements NotificationService {
  FirebaseNotificationService({
    FirebaseMessaging? messaging,
    FirebaseFirestore? firestore,
    FlutterLocalNotificationsPlugin? localNotifications,
  }) : _messagingOverride = messaging,
       _firestoreOverride = firestore,
       _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  /// The one instance used by `main()` (startup init) and by
  /// `notificationServiceProvider` (registration/logout), so
  /// registration state is shared between them.
  static final shared = FirebaseNotificationService();

  final FirebaseMessaging? _messagingOverride;
  final FirebaseFirestore? _firestoreOverride;
  final FlutterLocalNotificationsPlugin _localNotifications;

  // Lazy: touching `.instance` before Firebase.initializeApp
  // throws. Every caller below is wrapped in try/catch, which
  // also keeps widget tests (no Firebase app) safe.
  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  Future<void>? _initializeFuture;
  _Registration? _registration;
  String? _registeredKey;
  String? _registeringKey;
  StreamSubscription<String>? _tokenRefreshSubscription;

  @override
  Future<void> initialize() {
    // Bounded so a hung platform call can never stall startup;
    // _initialize itself already swallows every error.
    return _initializeFuture ??= _initialize().timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
  }

  Future<void> _initialize() async {
    try {
      await initializeLocalNotifications(_localNotifications);
    } catch (_) {}
    try {
      // Foreground messages are not displayed by Android/FCM;
      // show them as local notifications on our channel.
      FirebaseMessaging.onMessage.listen(_showForeground, onError: (_) {});
      // Tap on a background/terminated notification: just open
      // the app for now (no deep link).
      FirebaseMessaging.onMessageOpenedApp.listen((_) {}, onError: (_) {});
      unawaited(_messaging.getInitialMessage().then((_) {}, onError: (_) {}));
    } catch (_) {}
  }

  Future<void> _showForeground(RemoteMessage message) async {
    final content = extractNotificationContent(
      notificationTitle: message.notification?.title,
      notificationBody: message.notification?.body,
      data: message.data,
    );
    if (content == null) return;
    try {
      await showLocalNotification(_localNotifications, message, content);
    } catch (_) {}
  }

  @override
  Future<void> registerDevice({
    required String uid,
    required String shopId,
    required String appVersion,
  }) async {
    if (uid.isEmpty || shopId.isEmpty) return;
    final key = '$uid|$shopId|$appVersion';
    if (_registeredKey == key || _registeringKey == key) return;
    _registeringKey = key;
    try {
      await initialize();
      try {
        await _messaging.requestPermission();
      } catch (_) {}
      // Permission denied (Android 13+): the token still exists
      // and is saved anyway. Notifications will not display
      // until the user grants permission in system settings,
      // but the device doc is ready the moment they do — no
      // re-registration needed.
      final token = await _messaging.getToken().timeout(
        const Duration(seconds: 15),
      );
      if (token == null || token.isEmpty) return;
      final previous = _registration;
      if (previous != null &&
          (previous.uid != uid || previous.shopId != shopId)) {
        // Same install, different user/shop (shared phone):
        // remove the old user's device doc so they stop
        // receiving this shop's notifications here.
        await _deleteDeviceDoc(
          shopId: previous.shopId,
          uid: previous.uid,
          token: previous.token,
        );
      }
      await _saveDeviceDoc(
        uid: uid,
        shopId: shopId,
        appVersion: appVersion,
        token: token,
      );
      _registration = _Registration(
        uid: uid,
        shopId: shopId,
        appVersion: appVersion,
        token: token,
      );
      _registeredKey = key;
      _listenTokenRefresh();
    } catch (_) {
      // Best effort: offline / no Play services / rules not yet
      // allowing devices writes. _registeredKey stays unset, so
      // a later rebuild or app launch retries.
    } finally {
      if (_registeringKey == key) _registeringKey = null;
    }
  }

  void _listenTokenRefresh() {
    if (_tokenRefreshSubscription != null) return;
    try {
      _tokenRefreshSubscription = _messaging.onTokenRefresh.listen((
        newToken,
      ) async {
        final current = _registration;
        if (current == null || newToken.isEmpty || newToken == current.token) {
          return;
        }
        try {
          await _saveDeviceDoc(
            uid: current.uid,
            shopId: current.shopId,
            appVersion: current.appVersion,
            token: newToken,
          );
          _registration = current.copyWith(token: newToken);
          await _deleteDeviceDoc(
            shopId: current.shopId,
            uid: current.uid,
            token: current.token,
          );
        } catch (_) {}
      }, onError: (_) {});
    } catch (_) {}
  }

  @override
  Future<void> unregisterDevice({
    required String uid,
    required String shopId,
  }) async {
    try {
      String? token;
      final current = _registration;
      if (current != null && current.uid == uid && current.shopId == shopId) {
        token = current.token;
      } else {
        // No registration this session (e.g. launched straight
        // into maintenance/access-denied): derive the doc id
        // from the current token so a previous session's device
        // doc is still removed.
        try {
          token = await _messaging.getToken().timeout(
            const Duration(seconds: 3),
          );
        } catch (_) {
          token = null;
        }
      }
      if (token != null && token.isNotEmpty) {
        // Bounded: an offline Firestore delete can hang, and
        // logout must never wait on it. The queued delete may
        // still sync later; if rules reject it after sign-out,
        // the stale doc is overwritten on next registration.
        await _deleteDeviceDoc(
          shopId: shopId,
          uid: uid,
          token: token,
        ).timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Best effort only.
    } finally {
      if (_registration?.uid == uid && _registration?.shopId == shopId) {
        _registration = null;
        _registeredKey = null;
      }
      // Stop listening so a token refresh while signed out can
      // never re-save a device doc. registerDevice re-subscribes.
      await _tokenRefreshSubscription?.cancel();
      _tokenRefreshSubscription = null;
    }
  }

  Future<void> _saveDeviceDoc({
    required String uid,
    required String shopId,
    required String appVersion,
    required String token,
  }) {
    return _firestore
        .collection('shops')
        .doc(shopId)
        .collection('devices')
        .doc(deviceDocId(uid: uid, token: token))
        .set(
          deviceDocData(
            uid: uid,
            token: token,
            appVersion: appVersion,
            updatedAt: FieldValue.serverTimestamp(),
          ),
          SetOptions(merge: true),
        );
  }

  Future<void> _deleteDeviceDoc({
    required String shopId,
    required String uid,
    required String token,
  }) {
    return _firestore
        .collection('shops')
        .doc(shopId)
        .collection('devices')
        .doc(deviceDocId(uid: uid, token: token))
        .delete();
  }
}
