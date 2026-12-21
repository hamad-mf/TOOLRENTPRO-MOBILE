import 'dart:convert';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:http/http.dart' as http;

import '../domain/service_account_key.dart';
import 'service_account_key_store.dart';

/// Hand-built Firebase Auth Admin client.
///
/// There is no Admin SDK for Dart, so this signs an RS256 JWT with the
/// imported service-account key, exchanges it for an OAuth2 access
/// token, and calls the Identity Toolkit admin REST API
/// (`identitytoolkit.googleapis.com/v1/projects/{projectId}/accounts…`)
/// — the same endpoints the Node Admin SDK uses.
///
/// Key material and tokens are never logged.
class FirebaseAdminApi {
  FirebaseAdminApi({
    required ServiceAccountKeyStore keyStore,
    http.Client? httpClient,
    DateTime Function()? clock,
  }) : _keyStore = keyStore,
       _http = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final ServiceAccountKeyStore _keyStore;
  final http.Client _http;
  final DateTime Function() _clock;

  String? _cachedToken;
  DateTime? _tokenExpiresAt;
  String? _tokenKeyEmail;

  /// Creates an Auth user and returns its uid. Custom claims are set
  /// with a follow-up update (accounts:create does not accept them).
  Future<String> createUser({
    required String email,
    required String password,
    required String displayName,
    required bool disabled,
    required Map<String, dynamic> customClaims,
  }) async {
    final response = await _post('accounts', {
      'email': email,
      'password': password,
      'displayName': displayName,
      'disabled': disabled,
      'emailVerified': false,
    });
    final uid = response['localId'] as String?;
    if (uid == null || uid.isEmpty) {
      throw const AdminApiException(
        'Firebase did not return a user id for the new account.',
      );
    }
    try {
      await updateUser(uid, customClaims: customClaims);
    } catch (e) {
      throw AdminApiException(
        'Auth user created (uid: $uid) but setting its role failed: $e '
        'Fix the role by editing the user, or delete uid $uid in the '
        'Firebase console.',
      );
    }
    return uid;
  }

  /// Updates an Auth user. Only non-null fields are sent.
  /// [customClaims] replaces all existing claims.
  Future<void> updateUser(
    String uid, {
    String? email,
    String? password,
    String? displayName,
    bool? disabled,
    Map<String, dynamic>? customClaims,
  }) async {
    final body = <String, dynamic>{'localId': uid};
    if (email != null) body['email'] = email;
    if (password != null) body['password'] = password;
    if (displayName != null) body['displayName'] = displayName;
    if (disabled != null) body['disableUser'] = disabled;
    if (customClaims != null) {
      body['customAttributes'] = jsonEncode(customClaims);
    }
    await _post('accounts:update', body);
  }

  Future<void> deleteUser(String uid) async {
    try {
      await _post('accounts:delete', {'localId': uid});
    } on AdminApiException catch (e) {
      // Already gone (e.g. retry after a partial failure) — deleting
      // again is a no-op so the caller can finish cleaning up the
      // Firestore document.
      if (e.code == 'USER_NOT_FOUND') return;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final key = await _requireKey();
    final token = await _accessToken(key);
    final uri = Uri.parse(
      'https://identitytoolkit.googleapis.com/v1/projects/'
      '${key.projectId}/$path',
    );
    final http.Response response;
    try {
      response = await _http.post(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
    } catch (_) {
      throw const AdminApiException(
        'Network error talking to Firebase Auth. Check your connection '
        'and try again.',
      );
    }
    return _decode(response);
  }

  Future<ServiceAccountKey> _requireKey() async {
    final key = await _keyStore.read();
    if (key == null) throw const MissingServiceAccountKeyException();
    return key;
  }

  /// Returns a cached access token, exchanging a fresh signed JWT
  /// when the cache is empty, expired, or for a different key.
  Future<String> _accessToken(ServiceAccountKey key) async {
    final now = _clock();
    final cached = _cachedToken;
    final expiresAt = _tokenExpiresAt;
    if (cached != null &&
        expiresAt != null &&
        _tokenKeyEmail == key.clientEmail &&
        now.isBefore(expiresAt.subtract(const Duration(minutes: 5)))) {
      return cached;
    }

    final String assertion;
    try {
      assertion =
          JWT(
            key.tokenClaims(now),
            header: {if (key.privateKeyId != null) 'kid': key.privateKeyId},
          ).sign(
            RSAPrivateKey(key.privateKey),
            algorithm: JWTAlgorithm.RS256,
            noIssueAt: true,
          );
    } catch (_) {
      throw const AdminApiException(
        'Could not sign with the imported key. Remove it in Settings '
        'and import a fresh service-account key file.',
      );
    }

    final http.Response response;
    try {
      response = await _http.post(
        Uri.parse('https://oauth2.googleapis.com/token'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'grant_type': 'urn:ietf:params:oauth:grant-type:jwt-bearer',
          'assertion': assertion,
        },
      );
    } catch (_) {
      throw const AdminApiException(
        'Network error requesting a Firebase access token. Check your '
        'connection and try again.',
      );
    }

    final decoded = _decode(response, isTokenExchange: true);
    final token = decoded['access_token'] as String?;
    final expiresIn = (decoded['expires_in'] as num?)?.toInt() ?? 3600;
    if (token == null || token.isEmpty) {
      throw const AdminApiException(
        'Firebase did not return an access token for the imported key.',
      );
    }
    _cachedToken = token;
    _tokenExpiresAt = now.add(Duration(seconds: expiresIn));
    _tokenKeyEmail = key.clientEmail;
    return token;
  }

  Map<String, dynamic> _decode(
    http.Response response, {
    bool isTokenExchange = false,
  }) {
    Map<String, dynamic> decoded = const {};
    if (response.body.isNotEmpty) {
      try {
        final parsed = jsonDecode(response.body);
        if (parsed is Map<String, dynamic>) decoded = parsed;
      } on FormatException {
        // Fall through to the status-based error below.
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      // Cached token may have been revoked; force a fresh exchange
      // next time.
      _cachedToken = null;
      _tokenExpiresAt = null;
    }
    throw AdminApiException.fromResponse(
      decoded,
      statusCode: response.statusCode,
      isTokenExchange: isTokenExchange,
    );
  }
}

/// User-facing Admin API failure. [code] carries the Identity Toolkit
/// error code (e.g. EMAIL_EXISTS) when one was returned.
class AdminApiException implements Exception {
  const AdminApiException(this.message, {this.code});

  factory AdminApiException.fromResponse(
    Map<String, dynamic> body, {
    required int statusCode,
    bool isTokenExchange = false,
  }) {
    final error = body['error'];
    String? code;
    String? detail;
    if (error is Map<String, dynamic>) {
      detail = error['message'] as String?;
      // Identity Toolkit codes look like "EMAIL_EXISTS" or
      // "WEAK_PASSWORD : Password should be at least 6 characters".
      code = detail?.split(' ').first.split(':').first.trim();
    } else if (error is String) {
      // OAuth token endpoint: {"error": "invalid_grant", ...}
      code = error;
      detail = body['error_description'] as String?;
    }

    final String message;
    switch (code) {
      case 'EMAIL_EXISTS':
        message =
            'An Auth account with this email already exists. '
            'If a previous attempt half-finished, check Authentication '
            'in the Firebase console.';
      case 'USER_NOT_FOUND':
        message = 'That Auth account no longer exists.';
      case 'WEAK_PASSWORD':
        message = 'Password is too weak — use at least 6 characters.';
      case 'INVALID_EMAIL':
        message = 'That email address is not valid.';
      case 'invalid_grant':
        message =
            'The imported key was rejected by Google. It may have '
            'been revoked — remove it in Settings and import a fresh key.';
      default:
        message = isTokenExchange
            ? 'Could not get a Firebase access token '
                  '(HTTP $statusCode${detail != null ? ': $detail' : ''}). '
                  'Check the imported key in Settings.'
            : 'Firebase Auth request failed '
                  '(HTTP $statusCode${detail != null ? ': $detail' : ''}).';
    }
    return AdminApiException(message, code: code);
  }

  final String message;
  final String? code;

  @override
  String toString() => message;
}
