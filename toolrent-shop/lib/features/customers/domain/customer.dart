/// ID document types a shop may record for a customer.
/// Values are stored in Firestore; labels are shown in the UI.
enum CustomerIdType {
  none('none', 'None'),
  aadhaar('aadhaar', 'Aadhaar'),
  pan('pan', 'PAN'),
  drivingLicence('driving-licence', 'Driving Licence'),
  voterId('voter-id', 'Voter ID'),
  passport('passport', 'Passport'),
  other('other', 'Other');

  const CustomerIdType(this.value, this.label);

  final String value;
  final String label;

  static CustomerIdType fromValue(String? value) {
    for (final type in CustomerIdType.values) {
      if (type.value == value) return type;
    }
    return CustomerIdType.none;
  }
}

DateTime? parseCustomerDate(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// A registered customer. Mirrors `shops/{shopId}/customers/{id}`.
///
/// [phone] is stored as entered (trimmed); [phoneNormalized] is the
/// canonical 10-digit Indian mobile used for duplicate checks and
/// search. The full ID number is stored but only ever shown masked
/// outside the edit form.
class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.phoneNormalized = '',
    this.email = '',
    this.address = '',
    this.idType = CustomerIdType.none,
    this.idNumber = '',
    this.notes = '',
    this.active = true,
    this.totalRentals = 0,
    this.outstandingAmount = 0,
    this.createdBy = '',
    this.updatedBy = '',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String phone;
  final String phoneNormalized;
  final String email;
  final String address;
  final CustomerIdType idType;
  final String idNumber;
  final String notes;
  final bool active;

  /// Denormalized counters maintained by Rentals (Phase 4b);
  /// default 0 until then. Detail screen prefers live rental data.
  final int totalRentals;
  final double outstandingAmount;

  final String createdBy;
  final String updatedBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  bool get hasId => idType != CustomerIdType.none && idNumber.trim().isNotEmpty;

  Customer copyWith({bool? active}) {
    return Customer(
      id: id,
      name: name,
      phone: phone,
      phoneNormalized: phoneNormalized,
      email: email,
      address: address,
      idType: idType,
      idNumber: idNumber,
      notes: notes,
      active: active ?? this.active,
      totalRentals: totalRentals,
      outstandingAmount: outstandingAmount,
      createdBy: createdBy,
      updatedBy: updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Value equality, same reload-loop lesson as AppUser/ToolItem:
  /// identical Firestore re-emissions must not look like changes.
  @override
  bool operator ==(Object other) =>
      other is Customer &&
      other.id == id &&
      other.name == name &&
      other.phone == phone &&
      other.phoneNormalized == phoneNormalized &&
      other.email == email &&
      other.address == address &&
      other.idType == idType &&
      other.idNumber == idNumber &&
      other.notes == notes &&
      other.active == active &&
      other.totalRentals == totalRentals &&
      other.outstandingAmount == outstandingAmount &&
      other.createdBy == createdBy &&
      other.updatedBy == updatedBy &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    phone,
    phoneNormalized,
    email,
    address,
    idType,
    idNumber,
    notes,
    active,
    totalRentals,
    outstandingAmount,
    createdBy,
    updatedBy,
    createdAt,
    updatedAt,
  );

  factory Customer.fromMap(String id, Map<String, dynamic> map) {
    return Customer(
      id: id,
      name: map['name'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      phoneNormalized: map['phoneNormalized'] as String? ?? '',
      email: map['email'] as String? ?? '',
      address: map['address'] as String? ?? '',
      idType: CustomerIdType.fromValue(map['idType'] as String?),
      idNumber: map['idNumber'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
      active: map['active'] as bool? ?? true,
      totalRentals: (map['totalRentals'] as num?)?.toInt() ?? 0,
      outstandingAmount: (map['outstandingAmount'] as num?)?.toDouble() ?? 0,
      createdBy: map['createdBy'] as String? ?? '',
      updatedBy: map['updatedBy'] as String? ?? '',
      createdAt: parseCustomerDate(map['createdAt']),
      updatedAt: parseCustomerDate(map['updatedAt']),
    );
  }
}

/// One rental in a customer's history (Phase 4b writes these to
/// `shops/{shopId}/rentals`). Parsed tolerantly so the history
/// section works the moment rentals exist, empty until then.
class CustomerRental {
  const CustomerRental({
    required this.id,
    this.toolName = '',
    this.status = '',
    this.amount = 0,
    this.outstandingAmount = 0,
    this.createdAt,
  });

  final String id;
  final String toolName;
  final String status;
  final double amount;
  final double outstandingAmount;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) =>
      other is CustomerRental &&
      other.id == id &&
      other.toolName == toolName &&
      other.status == status &&
      other.amount == amount &&
      other.outstandingAmount == outstandingAmount &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(id, toolName, status, amount, outstandingAmount, createdAt);

  factory CustomerRental.fromMap(String id, Map<String, dynamic> map) {
    return CustomerRental(
      id: id,
      toolName: map['toolName'] as String? ?? '',
      status: map['status'] as String? ?? '',
      amount: ((map['totalAmount'] ?? map['amount']) as num?)?.toDouble() ?? 0,
      outstandingAmount:
          ((map['outstandingAmount'] ?? map['balanceDue']) as num?)
              ?.toDouble() ??
          0,
      createdAt: parseCustomerDate(map['createdAt']),
    );
  }
}
