DateTime? parseCustomerDate(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// A registered customer. Mirrors `shops/{shopId}/customers/{id}`.
///
/// [phone] is stored as entered (trimmed); [phoneNormalized] is the
/// canonical 10-digit Indian mobile used for duplicate checks and
/// search. Name + mobile are the only required fields (Hamad,
/// 2026-12-22: no ID proof); everything else is optional. Old
/// documents may still carry idType/idNumber fields — ignored.
class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.phoneNormalized = '',
    this.email = '',
    this.address = '',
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

  Customer copyWith({bool? active}) {
    return Customer(
      id: id,
      name: name,
      phone: phone,
      phoneNormalized: phoneNormalized,
      email: email,
      address: address,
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
