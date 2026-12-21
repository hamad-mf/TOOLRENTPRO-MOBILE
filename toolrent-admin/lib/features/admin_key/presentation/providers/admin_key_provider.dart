import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firebase_admin_api.dart';
import '../../data/service_account_key_store.dart';
import '../../domain/service_account_key.dart';

final serviceAccountKeyStoreProvider = Provider<ServiceAccountKeyStore>(
  (ref) => ServiceAccountKeyStore(),
);

final firebaseAdminApiProvider = Provider<FirebaseAdminApi>(
  (ref) =>
      FirebaseAdminApi(keyStore: ref.watch(serviceAccountKeyStoreProvider)),
);

/// Imported service-account key, or null when none is imported.
/// Only metadata (client email / project) is shown in the UI.
class AdminKeyNotifier extends AsyncNotifier<ServiceAccountKey?> {
  @override
  Future<ServiceAccountKey?> build() {
    return ref.watch(serviceAccountKeyStoreProvider).read();
  }

  /// Validates [jsonText] and stores it in secure storage.
  /// Throws [ServiceAccountKeyException] with a clear message when
  /// the file is not a usable key for this project.
  Future<ServiceAccountKey> importFromJson(String jsonText) async {
    final key = ServiceAccountKey.parse(jsonText);
    await ref.read(serviceAccountKeyStoreProvider).save(key);
    state = AsyncData(key);
    return key;
  }

  Future<void> remove() async {
    await ref.read(serviceAccountKeyStoreProvider).clear();
    state = const AsyncData(null);
  }
}

final adminKeyProvider =
    AsyncNotifierProvider<AdminKeyNotifier, ServiceAccountKey?>(
      AdminKeyNotifier.new,
    );
