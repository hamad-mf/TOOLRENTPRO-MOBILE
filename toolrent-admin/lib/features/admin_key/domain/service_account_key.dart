import 'dart:convert';

/// A Google Cloud service-account key (the JSON file downloaded from
/// the console), imported into this internal admin app so it can call
/// the Firebase Auth Admin REST API directly.
///
/// The key belongs to a dedicated, limited-role service account
/// (Firebase Authentication Admin only). It is stored exclusively in
/// the device's secure storage — never in the APK, the repo, or logs.
/// See FIREBASE_SETUP.md.
class ServiceAccountKey {
  const ServiceAccountKey({
    required this.projectId,
    required this.clientEmail,
    required this.privateKey,
    this.privateKeyId,
    required this.rawJson,
  });

  final String projectId;
  final String clientEmail;

  /// PEM-encoded RSA private key. Never log or display this.
  final String privateKey;
  final String? privateKeyId;

  /// Original JSON, kept so the exact file can be persisted as-is.
  final String rawJson;

  /// The only Firebase project this app manages.
  static const expectedProjectId = 'toolrent-pro';

  /// Parses and validates a service-account JSON file's contents.
  ///
  /// Throws [ServiceAccountKeyException] with a clear, user-facing
  /// message for every malformed case. Pure function — unit-tested.
  factory ServiceAccountKey.parse(String jsonText) {
    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException {
      throw const ServiceAccountKeyException(
        'That file is not valid JSON. Pick the service-account key '
        'file downloaded from Google Cloud Console.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ServiceAccountKeyException(
        'That file is not a service-account key (expected a JSON object).',
      );
    }

    final type = decoded['type'];
    if (type != 'service_account') {
      throw ServiceAccountKeyException(
        'That file is not a service-account key '
        '(type is "${type ?? 'missing'}", expected "service_account"). '
        'Note: google-services.json is the app config, not this key.',
      );
    }

    final projectId = decoded['project_id'];
    if (projectId is! String || projectId.isEmpty) {
      throw const ServiceAccountKeyException(
        'The key file has no project_id. Download a fresh key from '
        'Google Cloud Console.',
      );
    }
    if (projectId != expectedProjectId) {
      throw ServiceAccountKeyException(
        'This key belongs to project "$projectId", but this app manages '
        '"$expectedProjectId". Import a key from the right project.',
      );
    }

    final clientEmail = decoded['client_email'];
    if (clientEmail is! String || !clientEmail.contains('@')) {
      throw const ServiceAccountKeyException(
        'The key file has no valid client_email.',
      );
    }

    final privateKey = decoded['private_key'];
    if (privateKey is! String || !privateKey.contains('BEGIN PRIVATE KEY')) {
      throw const ServiceAccountKeyException(
        'The key file has no usable private_key. Download a fresh key '
        'from Google Cloud Console.',
      );
    }

    final privateKeyId = decoded['private_key_id'];
    return ServiceAccountKey(
      projectId: projectId,
      clientEmail: clientEmail,
      privateKey: privateKey,
      privateKeyId: privateKeyId is String ? privateKeyId : null,
      rawJson: jsonText,
    );
  }

  /// OAuth2 JWT-bearer claims used to exchange this key for an access
  /// token at https://oauth2.googleapis.com/token.
  ///
  /// [now] is injectable for tests. Pure function — unit-tested.
  Map<String, dynamic> tokenClaims(DateTime now) {
    final iat = now.toUtc().millisecondsSinceEpoch ~/ 1000;
    return {
      'iss': clientEmail,
      'sub': clientEmail,
      'aud': 'https://oauth2.googleapis.com/token',
      'iat': iat,
      'exp': iat + 3600,
      'scope':
          'https://www.googleapis.com/auth/identitytoolkit '
          'https://www.googleapis.com/auth/firebase',
    };
  }
}

class ServiceAccountKeyException implements Exception {
  const ServiceAccountKeyException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when a user-management action needs the Admin API but no
/// service-account key has been imported yet.
class MissingServiceAccountKeyException implements Exception {
  const MissingServiceAccountKeyException();

  static const message =
      'Import the service-account key in Settings first — user '
      'management needs it to talk to Firebase Auth.';

  @override
  String toString() => message;
}
