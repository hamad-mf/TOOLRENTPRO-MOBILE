/// Pure push-notification decisions, unit-tested without Firebase.
///
/// The Android channel id here MUST stay in sync with the
/// `com.google.firebase.messaging.default_notification_channel_id`
/// meta-data in `android/app/src/main/AndroidManifest.xml`: FCM
/// delivers background/terminated notification messages into that
/// channel, and Android silently drops them if the channel does
/// not exist. The channel is created at startup by the
/// notification service (see data/notification_service.dart).
const notificationChannelId = 'toolrent_notifications';
const notificationChannelName = 'ToolRent Notifications';
const notificationChannelDescription =
    'Rental, return and shop updates from ToolRent';

/// Fallback title when a message carries a body but no title.
const notificationFallbackTitle = 'ToolRent';

/// Stable short hash of an FCM token, used in the device
/// document id so re-registering the same install overwrites the
/// same document instead of piling up duplicates.
///
/// Two independent 32-bit hashes (FNV-1a + djb2) combined into 16
/// hex chars. This is NOT cryptographic and does not need to be:
/// the token itself is stored in the document, the hash only
/// shortens the id (raw tokens are ~150+ chars and contain
/// characters that are awkward in ids). The doc id also carries
/// the uid, so a collision would need the same user on two
/// installs hashing alike — with 64 combined bits that is
/// negligible, and worst case one install's token overwrites the
/// other's until its next registration.
String tokenHash(String token) {
  var fnv = 0x811c9dc5;
  var djb2 = 5381;
  for (final unit in token.codeUnits) {
    fnv = ((fnv ^ unit) * 0x01000193) & 0xffffffff;
    djb2 = ((djb2 * 33) ^ unit) & 0xffffffff;
  }
  final a = fnv.toRadixString(16).padLeft(8, '0');
  final b = djb2.toRadixString(16).padLeft(8, '0');
  return '$a$b';
}

/// Device document id under `shops/{shopId}/devices/`.
/// One document per (user, install): the same phone used by two
/// staff accounts gets two documents, and signing out deletes
/// only that user's.
String deviceDocId({required String uid, required String token}) =>
    '${uid}_${tokenHash(token)}';

/// Firestore fields for a device document. [updatedAt] is passed
/// in (the service supplies `FieldValue.serverTimestamp()`) so
/// this stays pure and testable.
Map<String, dynamic> deviceDocData({
  required String uid,
  required String token,
  required String appVersion,
  required Object updatedAt,
}) => {
  'uid': uid,
  'token': token,
  'platform': 'android',
  'appVersion': appVersion,
  'updatedAt': updatedAt,
};

/// Title/body to display for an incoming message.
class NotificationContent {
  const NotificationContent({required this.title, required this.body});

  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      other is NotificationContent &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(title, body);

  @override
  String toString() => 'NotificationContent($title, $body)';
}

/// Extracts display text from an FCM message: the `notification`
/// payload wins, then `data['title']` / `data['body']` (data-only
/// messages). Returns null when there is nothing to show, so a
/// silent data message never pops an empty notification. A body
/// without a title falls back to [notificationFallbackTitle].
NotificationContent? extractNotificationContent({
  String? notificationTitle,
  String? notificationBody,
  Map<String, dynamic> data = const {},
}) {
  String clean(Object? value) => value is String ? value.trim() : '';
  var title = clean(notificationTitle);
  if (title.isEmpty) title = clean(data['title']);
  var body = clean(notificationBody);
  if (body.isEmpty) body = clean(data['body']);
  if (title.isEmpty && body.isEmpty) return null;
  if (title.isEmpty) title = notificationFallbackTitle;
  return NotificationContent(title: title, body: body);
}

/// Stable positive 31-bit id for a local notification, derived
/// from the FCM message id (falling back to [fallbackSeed], e.g.
/// title+body) so a redelivered message replaces its earlier
/// notification instead of stacking a duplicate.
int localNotificationId(String? messageId, {String fallbackSeed = ''}) {
  final seed = (messageId != null && messageId.isNotEmpty)
      ? messageId
      : fallbackSeed;
  var hash = 0x811c9dc5;
  for (final unit in seed.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
