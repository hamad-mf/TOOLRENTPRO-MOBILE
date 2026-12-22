import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/image_upload_client.dart';
import '../../data/inventory_repository.dart';
import '../../domain/tool_item.dart';

final inventoryRepositoryProvider = Provider<InventoryRepository>(
  (ref) => FirestoreInventoryRepository(),
);

/// Live categories for the signed-in user's shop. Depends only on
/// shopId (Phase 2 reload-loop lesson: never watch the whole profile).
final categoriesProvider = StreamProvider<List<ToolCategory>>((ref) {
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) return Stream.value(const []);
  return ref.watch(inventoryRepositoryProvider).watchCategories(shopId);
});

/// Live tools for the signed-in user's shop.
final toolsProvider = StreamProvider<List<ToolItem>>((ref) {
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) return Stream.value(const []);
  return ref.watch(inventoryRepositoryProvider).watchTools(shopId);
});

/// Photo upload client authenticated with the user's ID token.
final imageUploadClientProvider = Provider<ImageUploadClient>(
  (ref) => ImageUploadClient(
    tokenProvider: ({bool forceRefresh = false}) async {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return null;
      return user.getIdToken(forceRefresh);
    },
  ),
);
