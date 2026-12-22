import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/rental_repository.dart';
import '../../domain/rental.dart';

final rentalRepositoryProvider = Provider<RentalRepository>(
  (ref) => FirestoreRentalRepository(),
);

/// Live rentals for the signed-in user's shop. Depends only on
/// shopId (Phase 2 reload-loop lesson: never watch the profile).
final rentalsProvider = StreamProvider<List<Rental>>((ref) {
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) return Stream.value(const []);
  return ref.watch(rentalRepositoryProvider).watchRentals(shopId);
});
