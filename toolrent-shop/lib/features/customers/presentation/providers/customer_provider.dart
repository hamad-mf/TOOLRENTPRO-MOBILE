import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer.dart';

final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => FirestoreCustomerRepository(),
);

/// Live customers for the signed-in user's shop. Depends only on
/// shopId (Phase 2 reload-loop lesson: never watch the profile).
final customersProvider = StreamProvider<List<Customer>>((ref) {
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) return Stream.value(const []);
  return ref.watch(customerRepositoryProvider).watchCustomers(shopId);
});

/// Live rental history for one customer (empty until Phase 4b).
final customerRentalsProvider =
    StreamProvider.family<List<CustomerRental>, String>((ref, customerId) {
      final shopId = ref.watch(currentShopIdProvider);
      if (shopId == null || shopId.isEmpty) return Stream.value(const []);
      return ref
          .watch(customerRepositoryProvider)
          .watchCustomerRentals(shopId, customerId);
    });
