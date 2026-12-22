import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_converters.dart';
import '../../inventory/domain/tool_item.dart';
import '../domain/rental.dart';
import '../domain/rental_logic.dart';

/// User-facing rental failure with a ready-to-show message.
class RentalException implements Exception {
  const RentalException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Rentals data access: `shops/{shopId}/rentals`, sequential numbers
/// from `shops/{shopId}/counters/rentals`. Rules let any active shop
/// member read/write subcollections (counters included), so no rules
/// change is needed; role limits are enforced in the UI
/// (rental_logic).
///
/// Checkout / return / cancel / payment run in Firestore
/// transactions so a tool can never be rented twice and money never
/// double-counts when two counters act at once.
abstract class RentalRepository {
  Stream<List<Rental>> watchRentals(String shopId);

  /// Transactional checkout/booking: re-verifies the tool is still
  /// available and the customer still active, assigns the next
  /// rental number, creates the rental and flips the tool to
  /// rented (active) or reserved (booked). [draft] carries the
  /// snapshots + money inputs; totals are computed here.
  /// Returns the created rental (with id + number).
  Future<Rental> createRental(
    String shopId,
    Rental draft, {
    required String createdBy,
  });

  /// Booked → active: tool reserved → rented, start = now. A due
  /// date already past resets to tomorrow.
  Future<void> activateRental(
    String shopId,
    Rental rental, {
    required String updatedBy,
  });

  /// Cancel a booked or active rental; tool back to available.
  Future<void> cancelRental(
    String shopId,
    Rental rental, {
    required String cancelledBy,
  });

  /// Transactional return: final bill from rental_logic, collected
  /// amount appended to payments, tool to [toolNextStatus] with the
  /// updated [condition].
  Future<ChargeBreakdown> returnRental(
    String shopId,
    Rental rental, {
    required DateTime returnedAt,
    required double otherCharges,
    required double collectedNow,
    required ToolStatus toolNextStatus,
    required ToolCondition condition,
    required String returnedBy,
  });

  /// Collect money against an open balance (overpay-guarded inside
  /// the transaction against the live balance).
  Future<void> recordPayment(
    String shopId,
    Rental rental, {
    required double amount,
    String note = '',
    required String receivedBy,
  });
}

class FirestoreRentalRepository implements RentalRepository {
  FirestoreRentalRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _rentals(String shopId) =>
      _firestore.collection('shops').doc(shopId).collection('rentals');

  DocumentReference<Map<String, dynamic>> _tool(String shopId, String id) =>
      _firestore.collection('shops').doc(shopId).collection('tools').doc(id);

  DocumentReference<Map<String, dynamic>> _customer(String shopId, String id) =>
      _firestore
          .collection('shops')
          .doc(shopId)
          .collection('customers')
          .doc(id);

  DocumentReference<Map<String, dynamic>> _counter(String shopId) => _firestore
      .collection('shops')
      .doc(shopId)
      .collection('counters')
      .doc('rentals');

  @override
  Stream<List<Rental>> watchRentals(String shopId) {
    return _rentals(shopId).snapshots().map((snap) {
      final rentals = snap.docs
          .map(
            (doc) => Rental.fromMap(doc.id, decodeFirestoreDates(doc.data())),
          )
          .toList();
      rentals.sort((a, b) {
        final aDate = a.createdAt ?? a.startAt;
        final bDate = b.createdAt ?? b.startAt;
        return bDate.compareTo(aDate);
      });
      return rentals;
    });
  }

  @override
  Future<Rental> createRental(
    String shopId,
    Rental draft, {
    required String createdBy,
  }) async {
    final rentalRef = _rentals(shopId).doc();
    final toolRef = _tool(shopId, draft.toolId);
    final customerRef = _customer(shopId, draft.customerId);
    final counterRef = _counter(shopId);
    final estimate = calculateCharge(
      startAt: draft.startAt,
      endAt: draft.dueAt,
      dailyRate: draft.dailyRate,
      discount: draft.discount,
      amountPaid: draft.advancePaid,
    );

    final number = await _guard(
      () => _firestore.runTransaction<int>((tx) async {
        final toolSnap = await tx.get(toolRef);
        if (!toolSnap.exists) {
          throw const RentalException(
            'This tool no longer exists. Pick another tool.',
          );
        }
        final toolStatus = toolSnap.data()!['status'] as String?;
        if (toolStatus != ToolStatus.available.value) {
          throw RentalException(
            '"${draft.toolName}" is no longer available '
            '(status: ${ToolStatus.fromValue(toolStatus).label}). '
            'Pick another tool.',
          );
        }
        final customerSnap = await tx.get(customerRef);
        if (!customerSnap.exists) {
          throw const RentalException(
            'This customer no longer exists. Pick another customer.',
          );
        }
        if (customerSnap.data()!['active'] == false) {
          throw RentalException(
            '${draft.customerName} is inactive and cannot take '
            'new rentals. Activate them first.',
          );
        }
        final counterSnap = await tx.get(counterRef);
        final last = (counterSnap.data()?['lastNumber'] as num?)?.toInt() ?? 0;
        final next = last + 1;

        tx.set(rentalRef, {
          'rentalNumber': next,
          'customerId': draft.customerId,
          'customerName': draft.customerName,
          'customerPhone': draft.customerPhone,
          'toolId': draft.toolId,
          'toolName': draft.toolName,
          'toolSerial': draft.toolSerial,
          'toolPhotoUrl': draft.toolPhotoUrl,
          'dailyRate': draft.dailyRate,
          'startAt': Timestamp.fromDate(draft.startAt),
          'dueAt': Timestamp.fromDate(draft.dueAt),
          'returnedAt': null,
          'status': draft.status.value,
          'deposit': roundMoney(draft.deposit),
          'discount': estimate.discount,
          'advancePaid': roundMoney(draft.advancePaid),
          'otherCharges': 0,
          'totalCharge': estimate.totalCharge,
          'amountPaid': estimate.amountPaid,
          'balanceDue': estimate.balanceDue,
          'paymentStatus': estimate.paymentStatus.value,
          'notes': draft.notes.trim(),
          'payments': [
            if (draft.advancePaid > 0)
              RentalPayment(
                amount: roundMoney(draft.advancePaid),
                at: DateTime.now(),
                by: createdBy,
                note: 'Advance',
              ).toMap(),
          ],
          'createdBy': createdBy,
          'returnedBy': '',
          'cancelledBy': '',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(toolRef, {
          'status': draft.status == RentalStatus.booked
              ? ToolStatus.reserved.value
              : ToolStatus.rented.value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.set(counterRef, {
          'lastNumber': next,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        return next;
      }),
    );

    return Rental(
      id: rentalRef.id,
      rentalNumber: number,
      customerId: draft.customerId,
      customerName: draft.customerName,
      customerPhone: draft.customerPhone,
      toolId: draft.toolId,
      toolName: draft.toolName,
      toolSerial: draft.toolSerial,
      toolPhotoUrl: draft.toolPhotoUrl,
      dailyRate: draft.dailyRate,
      startAt: draft.startAt,
      dueAt: draft.dueAt,
      status: draft.status,
      deposit: draft.deposit,
      discount: estimate.discount,
      advancePaid: draft.advancePaid,
      totalCharge: estimate.totalCharge,
      amountPaid: estimate.amountPaid,
      balanceDue: estimate.balanceDue,
      paymentStatus: estimate.paymentStatus,
      notes: draft.notes,
      createdBy: createdBy,
    );
  }

  @override
  Future<void> activateRental(
    String shopId,
    Rental rental, {
    required String updatedBy,
  }) async {
    final rentalRef = _rentals(shopId).doc(rental.id);
    final toolRef = _tool(shopId, rental.toolId);
    await _guard(
      () => _firestore.runTransaction((tx) async {
        final rentalSnap = await tx.get(rentalRef);
        final live = _liveRental(rentalSnap);
        if (live.status != RentalStatus.booked) {
          throw RentalException(
            'Rental ${live.displayNumber} is ${live.status.label}, '
            'not Booked — it cannot be checked out again.',
          );
        }
        final toolSnap = await tx.get(toolRef);
        final toolStatus = toolSnap.data()?['status'] as String?;
        if (!toolSnap.exists ||
            (toolStatus != ToolStatus.reserved.value &&
                toolStatus != ToolStatus.available.value)) {
          throw RentalException(
            '"${live.toolName}" is not available for checkout '
            '(status: ${ToolStatus.fromValue(toolStatus).label}).',
          );
        }
        final now = DateTime.now();
        // Due date already past (late pickup): reset to tomorrow
        // end-of-day so the rental does not start life overdue.
        final dueAt = live.dueAt.isBefore(now)
            ? DateTime(now.year, now.month, now.day + 1, 23, 59)
            : live.dueAt;
        final estimate = calculateCharge(
          startAt: now,
          endAt: dueAt,
          dailyRate: live.dailyRate,
          discount: live.discount,
          amountPaid: live.amountPaid,
        );
        tx.update(rentalRef, {
          'status': RentalStatus.active.value,
          'startAt': Timestamp.fromDate(now),
          'dueAt': Timestamp.fromDate(dueAt),
          'totalCharge': estimate.totalCharge,
          'balanceDue': estimate.balanceDue,
          'paymentStatus': estimate.paymentStatus.value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(toolRef, {
          'status': ToolStatus.rented.value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }),
    );
  }

  @override
  Future<void> cancelRental(
    String shopId,
    Rental rental, {
    required String cancelledBy,
  }) async {
    final rentalRef = _rentals(shopId).doc(rental.id);
    final toolRef = _tool(shopId, rental.toolId);
    await _guard(
      () => _firestore.runTransaction((tx) async {
        final rentalSnap = await tx.get(rentalRef);
        final live = _liveRental(rentalSnap);
        if (live.status == RentalStatus.returned ||
            live.status == RentalStatus.cancelled) {
          throw RentalException(
            'Rental ${live.displayNumber} is already '
            '${live.status.label} and cannot be cancelled.',
          );
        }
        final toolSnap = await tx.get(toolRef);
        tx.update(rentalRef, {
          'status': RentalStatus.cancelled.value,
          'cancelledBy': cancelledBy,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (toolSnap.exists) {
          tx.update(toolRef, {
            'status': ToolStatus.available.value,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }),
    );
  }

  @override
  Future<ChargeBreakdown> returnRental(
    String shopId,
    Rental rental, {
    required DateTime returnedAt,
    required double otherCharges,
    required double collectedNow,
    required ToolStatus toolNextStatus,
    required ToolCondition condition,
    required String returnedBy,
  }) async {
    final rentalRef = _rentals(shopId).doc(rental.id);
    final toolRef = _tool(shopId, rental.toolId);
    return _guard(
      () => _firestore.runTransaction<ChargeBreakdown>((tx) async {
        final rentalSnap = await tx.get(rentalRef);
        final live = _liveRental(rentalSnap);
        if (live.status != RentalStatus.active) {
          throw RentalException(
            'Rental ${live.displayNumber} is ${live.status.label}, '
            'not Active — it cannot be returned.',
          );
        }
        if (returnedAt.isBefore(
          DateTime(live.startAt.year, live.startAt.month, live.startAt.day),
        )) {
          throw const RentalException(
            'Return date cannot be before the checkout date.',
          );
        }
        final toolSnap = await tx.get(toolRef);

        // Bill first without the new collection, so the overpay
        // guard compares against the true balance.
        final bill = calculateCharge(
          startAt: live.startAt,
          endAt: returnedAt,
          dailyRate: live.dailyRate,
          discount: live.discount,
          otherCharges: otherCharges,
          amountPaid: live.amountPaid,
        );
        if (collectedNow > 0) {
          final error = validateCollection(collectedNow, bill.balanceDue);
          if (error != null) throw RentalException(error);
        }
        final settled = calculateCharge(
          startAt: live.startAt,
          endAt: returnedAt,
          dailyRate: live.dailyRate,
          discount: live.discount,
          otherCharges: otherCharges,
          amountPaid: live.amountPaid + collectedNow,
        );

        tx.update(rentalRef, {
          'status': RentalStatus.returned.value,
          'returnedAt': Timestamp.fromDate(returnedAt),
          'returnedBy': returnedBy,
          'otherCharges': settled.otherCharges,
          'totalCharge': settled.totalCharge,
          'amountPaid': settled.amountPaid,
          'balanceDue': settled.balanceDue,
          'paymentStatus': settled.paymentStatus.value,
          'payments': [
            for (final payment in live.payments) payment.toMap(),
            if (collectedNow > 0)
              RentalPayment(
                amount: roundMoney(collectedNow),
                at: DateTime.now(),
                by: returnedBy,
                note: 'On return',
              ).toMap(),
          ],
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (toolSnap.exists) {
          tx.update(toolRef, {
            'status': toolNextStatus.value,
            'condition': condition.value,
            'conditionUpdatedBy': returnedBy,
            'conditionUpdatedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
        return settled;
      }),
    );
  }

  @override
  Future<void> recordPayment(
    String shopId,
    Rental rental, {
    required double amount,
    String note = '',
    required String receivedBy,
  }) async {
    final rentalRef = _rentals(shopId).doc(rental.id);
    await _guard(
      () => _firestore.runTransaction((tx) async {
        final rentalSnap = await tx.get(rentalRef);
        final live = _liveRental(rentalSnap);
        if (live.status == RentalStatus.cancelled) {
          throw RentalException(
            'Rental ${live.displayNumber} is cancelled — '
            'no payment can be recorded.',
          );
        }
        final error = validateCollection(amount, live.balanceDue);
        if (error != null) throw RentalException(error);
        final amountPaid = roundMoney(live.amountPaid + amount);
        final balance = roundMoney(live.totalCharge - amountPaid);
        tx.update(rentalRef, {
          'amountPaid': amountPaid,
          'balanceDue': balance < 0 ? 0 : balance,
          'paymentStatus': paymentStatusFor(
            totalCharge: live.totalCharge,
            amountPaid: amountPaid,
          ).value,
          'payments': [
            for (final payment in live.payments) payment.toMap(),
            RentalPayment(
              amount: roundMoney(amount),
              at: DateTime.now(),
              by: receivedBy,
              note: note.trim(),
            ).toMap(),
          ],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }),
    );
  }

  Rental _liveRental(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists) {
      throw const RentalException('This rental no longer exists.');
    }
    return Rental.fromMap(snap.id, decodeFirestoreDates(snap.data()!));
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on RentalException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const RentalException(
          'Permission denied. Check that the Rentals feature is '
          'enabled for your shop and Firestore rules are published.',
        );
      }
      if (e.code == 'unavailable' || e.code == 'network-request-failed') {
        throw const RentalException(
          'Network error. Check your connection and try again.',
        );
      }
      throw RentalException('Something went wrong (${e.code}). Try again.');
    }
  }
}
