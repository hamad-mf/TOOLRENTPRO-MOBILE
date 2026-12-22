/// System roles. Values match the `users/{uid}` Firestore document
/// written by the Super Admin app.
enum UserRole {
  superAdmin('super-admin', 'Super Admin'),
  shopAdmin('shop-admin', 'Shop Admin'),
  manager('manager', 'Manager'),
  counterStaff('counter-staff', 'Counter Staff'),
  floorStaff('floor-staff', 'Floor Staff');

  const UserRole(this.value, this.label);

  final String value;
  final String label;

  /// Null for unknown values so the auth gate can deny them instead
  /// of silently treating them as a staff role.
  static UserRole? fromValue(String? value) {
    for (final role in UserRole.values) {
      if (role.value == value) return role;
    }
    return null;
  }
}

/// A shop user profile. Mirrors `users/{uid}`.
class AppUser {
  final String id;
  final String displayName;
  final String email;

  /// Raw role string from Firestore (kept for error messages).
  final String roleValue;
  final String? shopId;
  final bool active;
  final int processedRentalsCount;

  const AppUser({
    required this.id,
    required this.displayName,
    required this.email,
    required this.roleValue,
    required this.shopId,
    required this.active,
    this.processedRentalsCount = 0,
  });

  UserRole? get role => UserRole.fromValue(roleValue);
  bool get isFloorStaff => role == UserRole.floorStaff;
  bool get isShopAdmin => role == UserRole.shopAdmin;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  /// Value equality: Firestore re-emits identical documents
  /// (cache-then-server, metadata), and without == each emission
  /// looks like a change and rebuilds every dependent provider.
  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.displayName == displayName &&
      other.email == email &&
      other.roleValue == roleValue &&
      other.shopId == shopId &&
      other.active == active &&
      other.processedRentalsCount == processedRentalsCount;

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    email,
    roleValue,
    shopId,
    active,
    processedRentalsCount,
  );

  factory AppUser.fromMap(String id, Map<String, dynamic> map) {
    return AppUser(
      id: id,
      displayName: map['displayName'] as String? ?? '',
      email: map['email'] as String? ?? '',
      roleValue: map['role'] as String? ?? '',
      shopId: map['shopId'] as String?,
      active: map['active'] as bool? ?? true,
      processedRentalsCount:
          (map['processedRentalsCount'] as num?)?.toInt() ?? 0,
    );
  }
}
