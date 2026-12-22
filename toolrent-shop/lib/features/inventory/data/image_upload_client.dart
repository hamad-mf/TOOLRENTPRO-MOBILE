import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../staff/data/staff_server_client.dart';

/// Result of a successful photo upload (ImgBB URLs).
class UploadedImage {
  const UploadedImage({
    required this.url,
    required this.displayUrl,
    required this.thumbUrl,
  });

  final String url;
  final String displayUrl;
  final String thumbUrl;
}

/// User-facing upload failure with a ready-to-show message.
class ImageUploadException implements Exception {
  const ImageUploadException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Client for the server's POST /upload/image. The app never talks to
/// ImgBB directly and never holds the ImgBB key — the ToolRent server
/// verifies the ID token and proxies the upload. Never logs the token.
class ImageUploadClient {
  ImageUploadClient({
    required IdTokenProvider tokenProvider,
    http.Client? httpClient,
    String baseUrl = toolRentServerBaseUrl,
    // Photo + Render wake can be slow; allow a generous window.
    Duration timeout = const Duration(seconds: 60),
  }) : _tokenProvider = tokenProvider,
       _http = httpClient ?? http.Client(),
       _baseUrl = baseUrl,
       _timeout = timeout;

  final IdTokenProvider _tokenProvider;
  final http.Client _http;
  final String _baseUrl;
  final Duration _timeout;

  Future<UploadedImage> uploadImage({
    required String imageBase64,
    String? name,
  }) async {
    final json = await _send({
      'imageBase64': imageBase64,
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
    });
    final url = json['url'] as String? ?? '';
    if (url.isEmpty) {
      throw const ImageUploadException(
        'Photo upload failed. Try again.',
        code: 'image-upload-failed',
      );
    }
    return UploadedImage(
      url: url,
      displayUrl: json['displayUrl'] as String? ?? url,
      thumbUrl: json['thumbUrl'] as String? ?? url,
    );
  }

  Future<Map<String, dynamic>> _send(
    Map<String, dynamic> body, {
    bool retriedAfterRefresh = false,
  }) async {
    final token = await _tokenProvider(forceRefresh: retriedAfterRefresh);
    if (token == null || token.isEmpty) {
      throw const ImageUploadException(
        'Your session has expired. Sign out and sign in again.',
        code: 'unauthenticated',
      );
    }

    final request = http.Request('POST', Uri.parse('$_baseUrl/upload/image'))
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body);

    http.Response response;
    try {
      final streamed = await _http.send(request).timeout(_timeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ImageUploadException(
        'Photo upload took too long. Check your connection and try again.',
        code: 'timeout',
      );
    } on SocketException {
      throw const ImageUploadException(
        'Network error. Check your connection and try again.',
        code: 'network',
      );
    } on http.ClientException {
      throw const ImageUploadException(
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
        // Non-JSON body (proxy error page) — handled below.
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return json;
    }

    final code = json['error'] as String?;
    if (response.statusCode == 401 &&
        code == 'unauthenticated' &&
        !retriedAfterRefresh) {
      return _send(body, retriedAfterRefresh: true);
    }

    throw ImageUploadException(
      mapImageUploadError(code, serverMessage: json['message'] as String?),
      code: code,
    );
  }
}

/// Maps server upload error codes to UI messages. Pure, unit-tested.
String mapImageUploadError(String? code, {String? serverMessage}) {
  switch (code) {
    case 'unauthenticated':
      return 'Your session has expired. Sign out and sign in again.';
    case 'image-upload-not-configured':
    case 'server-not-configured':
      return 'Photo upload is not set up yet. You can save the tool '
          'without a photo, or ask the platform owner to finish the '
          'ImgBB setup.';
    case 'image-too-large':
    case 'body-too-large':
      return 'That photo is too large. Pick a smaller photo.';
    case 'invalid-image':
      return 'That file is not a valid JPEG/PNG/WebP photo.';
    case 'image-upload-failed':
      return 'Photo upload failed. Try again.';
    case 'forbidden':
    case 'account-inactive':
    case 'shop-suspended':
      return serverMessage ?? 'You do not have permission to upload photos.';
    case 'rate-limited':
      return 'Too many uploads. Wait a minute and try again.';
    case 'timeout':
      return 'Photo upload took too long. Try again.';
    case 'network':
      return 'Network error. Check your connection and try again.';
    default:
      return serverMessage ?? 'Photo upload failed. Try again.';
  }
}
