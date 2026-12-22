/// Rental status. Values are stored in Firestore; 'active' MUST
/// match the dashboard count query in auth_repository.dart, and the
/// tool side uses 'rented'/'reserved' (see ToolStatus).
enum RentalStatus {
  booked('booked', 'Booked'),
  active('active', 'Active'),
  returned('returned', 'Returned'),
  cancelled('cancelled', 'Cancelled');

  const RentalStatus(this.value, this.label);

  final String value;
  final String label;

  static RentalStatus fromValue(String? value) {
    for (final status in RentalStatus.values) {
      if (status.value == value) return status;
    }
    return RentalStatus.active;
  }
}

enum PaymentStatus {
  unpaid('unpaid', 'Unpaid'),
  partial('partial', 'Partially paid'),
  paid('paid', 'Paid');

  const PaymentStatus(this.value, this.label);

  final String value;
  final String label;

  static PaymentStatus fromValue(String? value) {
    for (final status in PaymentStatus.values) {
      if (status.value == value) return status;
    }
    return PaymentStatus.unpaid;
  }
}

DateTime? parseRentalDate(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// One money collection against a rental, embedded in the rental
/// document's `payments` array. `at` is stored as an ISO-8601 string
/// so the array needs no nested Timestamp conversion.
class RentalPayment {
  const RentalPayment({
    required this.amount,
    required this.at,
    this.by = '',
    this.note = '',
  });

  final double amount;
  final DateTime at;
  final String by;
  final String note;

  Map<String, dynamic> toMap() => {
    'amount': amount,
    'at': at.toIso8601String(),
    'by': by,
    'note': note,
  };

  factory RentalPayment.fromMap(Map<String, dynamic> map) {
    return RentalPayment(
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      at: parseRentalDate(map['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      by: map['by'] as String? ?? '',
      note: map['note'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RentalPayment &&
      other.amount == amount &&
      other.at == at &&
      other.by == by &&
      other.note == note;

  @override
  int get hashCode => Object.hash(amount, at, by, note);
}

/// A rental transaction. Mirrors `shops/{shopId}/rentals/{id}`.
///
/// Customer and tool fields are snapshots taken at checkout, so the
/// record stays meaningful even if the customer/tool is later edited
/// or deleted. Money is in rupees (2dp); see rental_logic for the
/// charge calculation. `totalCharge` is the estimate at checkout and
/// the final bill after return.
class Rental {
  const Rental({
    required this.id,
    this.rentalNumber = 0,
    required this.customerId,
    this.customerName = '',
    this.customerPhone = '',
    required this.toolId,
    this.toolName = '',
    this.toolSerial = '',
    this.toolPhotoUrl,
    this.dailyRate = 0,
    required this.startAt,
    required this.dueAt,
    this.returnedAt,
    this.status = RentalStatus.active,
    this.deposit = 0,
    this.discount = 0,
    this.advancePaid = 0,
    this.otherCharges = 0,
    this.totalCharge = 0,
    this.amountPaid = 0,
    this.balanceDue = 0,
    this.paymentStatus = PaymentStatus.unpaid,
    this.notes = '',
    this.payments = const [],
    this.createdBy = '',
    this.returnedBy = '',
    this.cancelledBy = '',
    this.createdAt,
    this.updatedAt,
  });

  final String id;

  /// Sequential per shop (counters/rentals), shown as #000001.
  final int rentalNumber;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String toolId;
  final String toolName;
  final String toolSerial;
  final String? toolPhotoUrl;

  /// Rate snapshot at checkout (editable there, not after).
  final double dailyRate;
  final DateTime startAt;
  final DateTime dueAt;
  final DateTime? returnedAt;
  final RentalStatus status;

  /// Refundable security deposit, held separately from the charge.
  final double deposit;
  final double discount;

  /// Collected at checkout; also the first entry in [payments].
  final double advancePaid;

  /// Damage / extra charges added at return.
  final double otherCharges;
  final double totalCharge;
  final double amountPaid;
  final double balanceDue;
  final PaymentStatus paymentStatus;
  final String notes;
  final List<RentalPayment> payments;
  final String createdBy;
  final String returnedBy;
  final String cancelledBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get displayNumber => '#${rentalNumber.toString().padLeft(6, '0')}';

  bool isOverdueAt(DateTime now) =>
      status == RentalStatus.active && dueAt.isBefore(now);

  /// Whole calendar days past the due date (0 when not overdue).
  int overdueDaysAt(DateTime now) {
    if (!isOverdueAt(now)) return 0;
    final dueDay = DateTime(dueAt.year, dueAt.month, dueAt.day);
    final today = DateTime(now.year, now.month, now.day);
    final days = today.difference(dueDay).inDays;
    return days < 0 ? 0 : days;
  }

  bool isDueTodayAt(DateTime now) =>
      status == RentalStatus.active &&
      dueAt.year == now.year &&
      dueAt.month == now.month &&
      dueAt.day == now.day;

  @override
  bool operator ==(Object other) =>
      other is Rental &&
      other.id == id &&
      other.rentalNumber == rentalNumber &&
      other.customerId == customerId &&
      other.customerName == customerName &&
      other.customerPhone == customerPhone &&
      other.toolId == toolId &&
      other.toolName == toolName &&
      other.toolSerial == toolSerial &&
      other.toolPhotoUrl == toolPhotoUrl &&
      other.dailyRate == dailyRate &&
      other.startAt == startAt &&
      other.dueAt == dueAt &&
      other.returnedAt == returnedAt &&
      other.status == status &&
      other.deposit == deposit &&
      other.discount == discount &&
      other.advancePaid == advancePaid &&
      other.otherCharges == otherCharges &&
      other.totalCharge == totalCharge &&
      other.amountPaid == amountPaid &&
      other.balanceDue == balanceDue &&
      other.paymentStatus == paymentStatus &&
      other.notes == notes &&
      _paymentsEqual(other.payments, payments) &&
      other.createdBy == createdBy &&
      other.returnedBy == returnedBy &&
      other.cancelledBy == cancelledBy &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  static bool _paymentsEqual(List<RentalPayment> a, List<RentalPayment> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    rentalNumber,
    customerId,
    customerName,
    customerPhone,
    toolId,
    toolName,
    toolSerial,
    toolPhotoUrl,
    dailyRate,
    startAt,
    dueAt,
    returnedAt,
    status,
    deposit,
    discount,
    advancePaid,
    otherCharges,
    totalCharge,
    amountPaid,
    balanceDue,
    paymentStatus,
    notes,
    Object.hashAll(payments),
    createdBy,
    returnedBy,
    cancelledBy,
    createdAt,
    updatedAt,
  ]);

  factory Rental.fromMap(String id, Map<String, dynamic> map) {
    final rawPayments = map['payments'] as List<dynamic>? ?? const [];
    return Rental(
      id: id,
      rentalNumber: (map['rentalNumber'] as num?)?.toInt() ?? 0,
      customerId: map['customerId'] as String? ?? '',
      customerName: map['customerName'] as String? ?? '',
      customerPhone: map['customerPhone'] as String? ?? '',
      toolId: map['toolId'] as String? ?? '',
      toolName: map['toolName'] as String? ?? '',
      toolSerial: map['toolSerial'] as String? ?? '',
      toolPhotoUrl: map['toolPhotoUrl'] as String?,
      dailyRate: (map['dailyRate'] as num?)?.toDouble() ?? 0,
      startAt:
          parseRentalDate(map['startAt']) ??
          parseRentalDate(map['createdAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      dueAt:
          parseRentalDate(map['dueAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      returnedAt: parseRentalDate(map['returnedAt']),
      status: RentalStatus.fromValue(map['status'] as String?),
      deposit: (map['deposit'] as num?)?.toDouble() ?? 0,
      discount: (map['discount'] as num?)?.toDouble() ?? 0,
      advancePaid: (map['advancePaid'] as num?)?.toDouble() ?? 0,
      otherCharges: (map['otherCharges'] as num?)?.toDouble() ?? 0,
      totalCharge: (map['totalCharge'] as num?)?.toDouble() ?? 0,
      amountPaid: (map['amountPaid'] as num?)?.toDouble() ?? 0,
      balanceDue: (map['balanceDue'] as num?)?.toDouble() ?? 0,
      paymentStatus: PaymentStatus.fromValue(map['paymentStatus'] as String?),
      notes: map['notes'] as String? ?? '',
      payments: rawPayments
          .whereType<Map>()
          .map(
            (entry) => RentalPayment.fromMap(
              entry.map((key, value) => MapEntry(key.toString(), value)),
            ),
          )
          .toList(),
      createdBy: map['createdBy'] as String? ?? '',
      returnedBy: map['returnedBy'] as String? ?? '',
      cancelledBy: map['cancelledBy'] as String? ?? '',
      createdAt: parseRentalDate(map['createdAt']),
      updatedAt: parseRentalDate(map['updatedAt']),
    );
  }
}
