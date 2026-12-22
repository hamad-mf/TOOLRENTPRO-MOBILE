import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// One FCM error code from a send, with how many devices hit it
/// and (when the server knows one) a hint for fixing the cause.
class NotificationErrorSummary {
  const NotificationErrorSummary({
    required this.code,
    required this.count,
    this.hint,
  });

  /// FCM error code, e.g. `messaging/third-party-auth-error`.
  final String code;

  /// Devices that failed with this code.
  final int count;

  /// Server-provided fix hint, when it knows one.
  final String? hint;

  static List<NotificationErrorSummary> listFrom(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final entry in raw)
        if (entry is Map && entry['code'] is String)
          NotificationErrorSummary(
            code: entry['code'] as String,
            count: (entry['count'] as num?)?.toInt() ?? 0,
            hint:
                entry['hint'] is String && (entry['hint'] as String).isNotEmpty
                ? entry['hint'] as String
                : null,
          ),
    ];
  }
}

/// Result of a push-notification send, as reported by the
/// ToolRent server (`POST /notifications/send`).
class NotificationSendResult {
  const NotificationSendResult({
    required this.targetShops,
    required this.devices,
    required this.sent,
    required this.failed,
    required this.invalidRemoved,
    this.errorSummary = const [],
  });

  /// Shops the send targeted (active shops in the audience).
  final int targetShops;

  /// Registered shop devices found for those shops.
  final int devices;

  /// Notifications accepted by FCM.
  final int sent;

  /// Notifications that failed to send.
  final int failed;

  /// Stale/invalid device tokens the server removed.
  final int invalidRemoved;

  /// Per-code FCM errors for devices that did not receive it
  /// (including removed stale tokens). Empty on full success.
  final List<NotificationErrorSummary> errorSummary;

  factory NotificationSendResult.fromMap(Map<String, dynamic> map) {
    int read(String key) => (map[key] as num?)?.toInt() ?? 0;
    return NotificationSendResult(
      targetShops: read('targetShops'),
      devices: read('devices'),
      sent: read('sent'),
      failed: read('failed'),
      invalidRemoved: read('invalidRemoved'),
      errorSummary: NotificationErrorSummary.listFrom(map['errorSummary']),
    );
  }
}

/// A user-facing notification-send failure. [message] is safe to
/// show in the UI as-is.
class NotificationSendException implements Exception {
  const NotificationSendException(
    this.message, {
    this.errorCode,
    this.statusCode,
    this.errorSummary = const [],
  });

  final String message;

  /// Server `error` code from a `{error, message}` response, if any.
  final String? errorCode;
  final int? statusCode;

  /// FCM error codes from a whole-send failure, when reported.
  final List<NotificationErrorSummary> errorSummary;

  @override
  String toString() => message;
}

/// Sends push notifications to shop devices via the ToolRent
/// server. The server verifies the caller's Firebase ID token
/// and super-admin role, resolves shop device tokens, and talks
/// to FCM — the admin app never holds FCM credentials.
///
/// Exactly one audience form is sent: `all: true` for every
/// active shop, or `shopIds: [...]` for selected shops.
abstract class NotificationServerClient {
  Future<NotificationSendResult> send({
    required String title,
    required String body,
    bool all = false,
    List<String>? shopIds,
  });
}

/// Supplies the current user's Firebase ID token, or null when
/// signed out. Injectable so tests never touch FirebaseAuth.
typedef IdTokenProvider = Future<String?> Function();

class HttpNotificationServerClient implements NotificationServerClient {
  HttpNotificationServerClient({
    http.Client? httpClient,
    IdTokenProvider? idTokenProvider,
    this.baseUrl = defaultBaseUrl,
    this.timeout = const Duration(seconds: 60),
  }) : _http = httpClient ?? http.Client(),
       _idTokenProvider = idTokenProvider ?? _firebaseIdToken;

  /// Single source of truth for the ToolRent server origin.
  static const defaultBaseUrl = 'https://toolrent-server.onrender.com';

  final String baseUrl;

  /// Generous: the free Render instance may need to wake up.
  final Duration timeout;

  final http.Client _http;
  final IdTokenProvider _idTokenProvider;

  static Future<String?> _firebaseIdToken() =>
      FirebaseAuth.instance.currentUser?.getIdToken() ??
      Future<String?>.value(null);

  @override
  Future<NotificationSendResult> send({
    required String title,
    required String body,
    bool all = false,
    List<String>? shopIds,
  }) async {
    final String? token;
    try {
      token = await _idTokenProvider();
    } catch (_) {
      throw const NotificationSendException(
        'Could not verify your sign-in. Sign in again and retry.',
      );
    }
    if (token == null || token.isEmpty) {
      throw const NotificationSendException(
        'You are not signed in. Sign in again and retry.',
      );
    }

    final payload = <String, dynamic>{
      'title': title,
      'body': body,
      if (all) 'all': true else 'shopIds': shopIds ?? const <String>[],
    };

    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$baseUrl/notifications/send'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const NotificationSendException(
        'The notification server took too long to respond. '
        'It may be waking up — wait a moment and try again.',
      );
    } on SocketException {
      throw const NotificationSendException(
        'Could not reach the notification server. '
        'Check your internet connection and try again.',
      );
    } on http.ClientException {
      throw const NotificationSendException(
        'Could not reach the notification server. '
        'Check your internet connection and try again.',
      );
    }

    Map<String, dynamic>? decoded;
    try {
      final raw = jsonDecode(response.body);
      if (raw is Map<String, dynamic>) decoded = raw;
    } on FormatException {
      decoded = null;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Server errors arrive as {error, message}; prefer the
      // human-readable message, fall back to the code/status.
      final message = decoded?['message'];
      final error = decoded?['error'];
      throw NotificationSendException(
        message is String && message.isNotEmpty
            ? message
            : error is String && error.isNotEmpty
            ? 'Could not send notification ($error).'
            : 'Could not send notification '
                  '(server error ${response.statusCode}). Try again.',
        errorCode: error is String ? error : null,
        statusCode: response.statusCode,
        errorSummary: NotificationErrorSummary.listFrom(
          decoded?['errorSummary'],
        ),
      );
    }

    if (decoded == null) {
      throw const NotificationSendException(
        'The notification server sent an unexpected response. '
        'The notification may or may not have been sent — '
        'check with a shop before resending.',
      );
    }
    return NotificationSendResult.fromMap(decoded);
  }
}
