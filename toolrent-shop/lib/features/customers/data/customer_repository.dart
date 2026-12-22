import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../domain/customer.dart';
import '../domain/customer_logic.dart';

/// User-facing customer failure with a ready-to-show message.
class CustomerException implements Exception {
  const CustomerException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Customers data access: `shops/{shopId}/customers`, rental
/// history read from `shops/{shopId}/rentals` (Phase 4b writes it).
/// Rules let any active shop member read/write subcollections;
/// role limits are enforced in the UI (customer_logic).
abstract class CustomerRepository {
  Stream<List<Customer>> watchCustomers(String shopId);

  /// Live rental history for one customer; empty until Phase 4b.
  Stream<List<CustomerRental>> watchCustomerRentals(
    String shopId,
    String customerId,
  );

  /// Throws [CustomerException] when the phone is already registered.
  Future<void> createCustomer(
    String shopId,
    Customer customer, {
    required String createdBy,
  });

  /// Throws [CustomerException] when the phone belongs to another
  /// customer.
  Future<void> updateCustomer(
    String shopId,
    Customer customer, {
    required String updatedBy,
  });

  Future<void> setCustomerActive(
    String shopId,
    String customerId, {
    required bool active,
    required String updatedBy,
  });

  /// Throws [CustomerException] when rental history exists —
  /// deactivate instead so history stays meaningful.
  Future<void> deleteCustomer(String shopId, Customer customer);
}

class FirestoreCustomerRepository implements CustomerRepository {
  FirestoreCustomerRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _customers(String shopId) =>
      _firestore.collection('shops').doc(shopId).collection('customers');

  CollectionReference<Map<String, dynamic>> _rentals(String shopId) =>
      _firestore.collection('shops').doc(shopId).collection('rentals');

  @override
  Stream<List<Customer>> watchCustomers(String shopId) {
    return _customers(shopId).snapshots().map((snap) {
      final customers = snap.docs
          .map(
            (doc) => Customer.fromMap(doc.id, decodeFirestoreDates(doc.data())),
          )
          .toList();
      customers.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return customers;
    });
  }

  @override
  Stream<List<CustomerRental>> watchCustomerRentals(
    String shopId,
    String customerId,
  ) {
    // No orderBy: avoids a composite-index requirement; shop-scale
    // history is sorted client-side, newest first.
    return _rentals(
      shopId,
    ).where('customerId', isEqualTo: customerId).snapshots().map((snap) {
      final rentals = snap.docs
          .map(
            (doc) => CustomerRental.fromMap(
              doc.id,
              decodeFirestoreDates(doc.data()),
            ),
          )
          .toList();
      rentals.sort((a, b) {
        final aDate = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bDate = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bDate.compareTo(aDate);
      });
      return rentals;
    });
  }

  Map<String, dynamic> _customerData(Customer customer) => {
    'name': customer.name.trim(),
    'nameLower': customer.name.trim().toLowerCase(),
    'phone': customer.phone.trim(),
    'phoneNormalized':
        normalizeIndianPhone(customer.phone) ?? customer.phoneNormalized,
    'email': customer.email.trim(),
    'address': customer.address.trim(),
    'idType': customer.idType.value,
    'idNumber': customer.idType == CustomerIdType.none
        ? ''
        : customer.idNumber.trim(),
    'notes': customer.notes.trim(),
    'active': customer.active,
  };

  /// Duplicate-phone guard: same normalized phone, different doc.
  Future<void> _checkDuplicate(
    String shopId,
    Customer customer, {
    String? excludeId,
  }) async {
    final normalized = normalizeIndianPhone(customer.phone);
    if (normalized == null) return;
    final snap = await _guard(
      () => _customers(
        shopId,
      ).where('phoneNormalized', isEqualTo: normalized).limit(5).get(),
    );
    for (final doc in snap.docs) {
      if (doc.id == excludeId) continue;
      final existing = Customer.fromMap(
        doc.id,
        decodeFirestoreDates(doc.data()),
      );
      throw CustomerException(duplicatePhoneMessage(existing));
    }
  }

  @override
  Future<void> createCustomer(
    String shopId,
    Customer customer, {
    required String createdBy,
  }) async {
    await _checkDuplicate(shopId, customer);
    await _guard(
      () => _customers(shopId).add({
        ..._customerData(customer),
        'totalRentals': 0,
        'outstandingAmount': 0,
        'createdBy': createdBy,
        'updatedBy': createdBy,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> updateCustomer(
    String shopId,
    Customer customer, {
    required String updatedBy,
  }) async {
    await _checkDuplicate(shopId, customer, excludeId: customer.id);
    await _guard(
      () => _customers(shopId).doc(customer.id).update({
        ..._customerData(customer),
        'updatedBy': updatedBy,
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> setCustomerActive(
    String shopId,
    String customerId, {
    required bool active,
    required String updatedBy,
  }) async {
    await _guard(
      () => _customers(shopId).doc(customerId).update({
        'active': active,
        'updatedBy': updatedBy,
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  Future<void> deleteCustomer(String shopId, Customer customer) async {
    final count = await _guard(
      () => _rentals(
        shopId,
      ).where('customerId', isEqualTo: customer.id).count().get(),
    );
    if ((count.count ?? 0) > 0) {
      throw CustomerException(
        'Cannot delete ${customer.name} — they have rental history. '
        'Deactivate instead to hide them from new rentals.',
      );
    }
    await _guard(() => _customers(shopId).doc(customer.id).delete());
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on CustomerException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const CustomerException(
          'Permission denied. Check that the Customers feature is '
          'enabled for your shop and Firestore rules are published.',
        );
      }
      if (e.code == 'unavailable' || e.code == 'network-request-failed') {
        throw const CustomerException(
          'Network error. Check your connection and try again.',
        );
      }
      throw CustomerException('Something went wrong (${e.code}). Try again.');
    }
  }
}
