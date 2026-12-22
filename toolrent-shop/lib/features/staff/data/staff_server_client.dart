import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../auth/domain/app_user.dart';

/// Base URL of the ToolRent mini-server (Render free tier, kept
/// awake by UptimeRobot). Single place to change if the server
/// moves. The server holds the Firebase Admin key — this app only
/// sends the signed-in owner's ID token.
const String toolRentServerBaseUrl = 'https://toolrent-server.onrender.com';

/// Supplies the current Firebase ID token. [forceRefresh] asks
/// Firebase for a fresh token (used once after a 401).
typedef IdTokenProvider = Future<String?> Function({bool forceRefresh});

/// User-facing staff-server failure with a ready-to-show message.
class StaffServerException implements Exception {
  const StaffServerException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

class CreateStaffResult {
  const CreateStaffResult({required this.uid, required this.passwordEmailSent});

  final String uid;

  /// False means the account exists but the set-password email
  /// could not be sent — owner should use "Send password reset".
  final bool passwordEmailSent;
}

/// Client for the server's /staff endpoints. Contract:
/// toolrent-server/src/app.js. Never logs the ID token.
class StaffServerClient {
  StaffServerClient({
    required IdTokenProvider tokenProvider,
    http.Client? httpClient,
    String baseUrl = toolRentServerBaseUrl,
    // Render free tier can take a while to wake; UptimeRobot keeps
    // it awake, but allow a generous window anyway.
    Duration timeout = const Duration(seconds: 30),
  }) : _tokenProvider = tokenProvider,
       _http = httpClient ?? http.Client(),
       _baseUrl = baseUrl,
       _timeout = timeout;

  final IdTokenProvider _tokenProvider;
  final http.Client _http;
  final String _baseUrl;
  final Duration _timeout;

  Future<CreateStaffResult> createStaff({
    required String displayName,
    required String email,
    required UserRole role,
  }) async {
    final json = await _send('POST', '/staff/create', {
      'displayName': displayName.trim(),
      'email': email.trim().toLowerCase(),
      'role': role.value,
    });
    return CreateStaffResult(
      uid: json['uid'] as String? ?? '',
      passwordEmailSent: json['passwordEmailSent'] as bool? ?? false,
    );
  }

  Future<void> updateStaff(
    String uid, {
    String? displayName,
    UserRole? role,
    bool? active,
  }) async {
    final body = <String, dynamic>{};
    if (displayName != null) body['displayName'] = displayName.trim();
    if (role != null) body['role'] = role.value;
    if (active != null) body['active'] = active;
    await _send('PATCH', '/staff/$uid', body);
  }

  Future<void> deleteStaff(String uid) async {
    await _send('DELETE', '/staff/$uid', null);
  }

  Future<void> sendPasswordReset(String uid) async {
    await _send('POST', '/staff/$uid/password-reset', const {});
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path,
    Map<String, dynamic>? body, {
    bool retriedAfterRefresh = false,
  }) async {
    final token = await _tokenProvider(forceRefresh: retriedAfterRefresh);
    if (token == null || token.isEmpty) {
      throw const StaffServerException(
        'Your session has expired. Sign out and sign in again.',
        code: 'unauthenticated',
      );
    }

    final request = http.Request(method, Uri.parse('$_baseUrl$path'))
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Content-Type'] = 'application/json';
    if (body != null) request.body = jsonEncode(body);

    http.Response response;
    try {
      final streamed = await _http.send(request).timeout(_timeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const StaffServerException(
        'The server took too long to respond. Check your '
        'connection and try again.',
        code: 'timeout',
      );
    } on SocketException {
      throw const StaffServerException(
        'Network error. Check your connection and try again.',
        code: 'network',
      );
    } on http.ClientException {
      throw const StaffServerException(
        'Network error. Check your connection and try again.',
        code: 'network',
      );
    }

    Map<String, dynamic> json = const {};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        // Non-JSON body (e.g. a proxy error page) — handled below.
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return json;
    }

    final code = json['error'] as String?;
    // Expired token: refresh once and retry the same request.
    if (response.statusCode == 401 &&
        code == 'unauthenticated' &&
        !retriedAfterRefresh) {
      return _send(method, path, body, retriedAfterRefresh: true);
    }

    throw StaffServerException(
      mapStaffServerError(code, serverMessage: json['message'] as String?),
      code: code,
    );
  }
}

/// Maps server error codes (toolrent-server/src/app.js + logic.js)
/// to messages safe to show in the UI. Pure, unit-tested.
String mapStaffServerError(String? code, {String? serverMessage}) {
  switch (code) {
    case 'unauthenticated':
      return 'Your session has expired. Sign out and sign in again.';
    case 'forbidden':
      return serverMessage ?? 'You do not have permission to do that.';
    case 'account-inactive':
      return 'Your account is inactive. Contact support.';
    case 'shop-suspended':
      return 'Your shop is suspended. Contact support.';
    case 'user-limit-reached':
      return serverMessage ??
          'User limit reached. Contact support to increase it.';
    case 'email-already-exists':
      return 'An account with this email already exists.';
    case 'invalid-email':
      return 'That email address is not valid.';
    case 'invalid-display-name':
      return 'Enter a name (max 100 characters).';
    case 'invalid-role':
      return 'That role cannot be assigned.';
    case 'user-not-found':
      return 'That staff member no longer exists. Refresh the list.';
    case 'shop-not-found':
      return 'Your shop could not be found. Contact support.';
    case 'email-not-configured':
    case 'server-not-configured':
      return 'The server is not fully configured yet. Contact support.';
    case 'email-failed':
      return 'Could not send the password email. Try again.';
    case 'rate-limited':
      return 'Too many requests. Wait a minute and try again.';
    case 'timeout':
      return 'The server took too long to respond. Try again.';
    case 'network':
      return 'Network error. Check your connection and try again.';
    default:
      return serverMessage ?? 'Something went wrong. Try again.';
  }
}
