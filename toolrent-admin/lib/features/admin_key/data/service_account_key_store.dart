import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/service_account_key.dart';

/// Persists the imported service-account key in platform secure
/// storage (Android Keystore-backed). The key never touches
/// SharedPreferences, files in app documents, or logs.
class ServiceAccountKeyStore {
  ServiceAccountKeyStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _storageKey = 'toolrent_service_account_key_json';

  Future<ServiceAccountKey?> read() async {
    final raw = await _storage.read(key: _storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ServiceAccountKey.parse(raw);
    } on ServiceAccountKeyException {
      // Stored value no longer validates (e.g. project changed).
      // Treat as "no key" rather than crashing; Settings will show
      // the import prompt again.
      return null;
    }
  }

  Future<void> save(ServiceAccountKey key) {
    return _storage.write(key: _storageKey, value: key.rawJson);
  }

  Future<void> clear() {
    return _storage.delete(key: _storageKey);
  }
}
