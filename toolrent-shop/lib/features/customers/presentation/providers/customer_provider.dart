import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../rentals/domain/rental.dart';
import '../../../rentals/presentation/providers/rental_provider.dart';
import '../../data/customer_repository.dart';
import '../../domain/customer.dart';

final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => FirestoreCustomerRepository(),
);

/// Live customers for the signed-in user's shop. Depends only on
/// shopId (Phase 2 reload-loop lesson: never watch the profile).
/// Also feeds the checkout customer picker when the Customers
/// feature is OFF — the switch hides the tab, not the data.
final customersProvider = StreamProvider<List<Customer>>((ref) {
  final shopId = ref.watch(currentShopIdProvider);
  if (shopId == null || shopId.isEmpty) return Stream.value(const []);
  return ref.watch(customerRepositoryProvider).watchCustomers(shopId);
});

/// Live rental history for one customer, derived from the rentals
/// stream (newest first, same ordering as the Rentals tab).
final customerRentalsProvider =
    Provider.family<AsyncValue<List<Rental>>, String>((ref, customerId) {
      return ref
          .watch(rentalsProvider)
          .whenData(
            (rentals) =>
                rentals.where((r) => r.customerId == customerId).toList(),
          );
    });
