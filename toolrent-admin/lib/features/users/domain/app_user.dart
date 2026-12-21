/// System roles (see SUPER_ADMIN_APP_PLAN.md).
enum UserRole {
  superAdmin('super-admin', 'Super Admin'),
  shopAdmin('shop-admin', 'Shop Admin'),
  manager('manager', 'Manager'),
  counterStaff('counter-staff', 'Counter Staff'),
  floorStaff('floor-staff', 'Floor Staff');

  const UserRole(this.value, this.label);

  /// Value stored in the planned `users/{uid}` Firestore document.
  final String value;
  final String label;

  bool get isSuperAdmin => this == UserRole.superAdmin;

  static UserRole fromValue(String? value) {
    return UserRole.values.firstWhere(
      (role) => role.value == value,
      orElse: () => UserRole.counterStaff,
    );
  }
}

/// A platform user. Mirrors the planned `users/{uid}` Firestore document
/// so the mock data layer can later be swapped for Firestore/Auth.
class AppUser {
  final String id;
  final String displayName;
  final String email;
  final UserRole role;

  /// Null for super admins (global access).
  final String? shopId;
  final bool active;
  final DateTime? lastLogin;
  final int processedRentalsCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AppUser({
    required this.id,
    required this.displayName,
    required this.email,
    required this.role,
    required this.shopId,
    required this.active,
    required this.lastLogin,
    required this.processedRentalsCount,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isSuperAdmin => role.isSuperAdmin;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  AppUser copyWith({
    String? displayName,
    String? email,
    UserRole? role,
    String? shopId,
    bool clearShopId = false,
    bool? active,
    DateTime? lastLogin,
    int? processedRentalsCount,
    DateTime? updatedAt,
  }) {
    return AppUser(
      id: id,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      role: role ?? this.role,
      shopId: clearShopId ? null : (shopId ?? this.shopId),
      active: active ?? this.active,
      lastLogin: lastLogin ?? this.lastLogin,
      processedRentalsCount:
          processedRentalsCount ?? this.processedRentalsCount,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'displayName': displayName,
      'email': email,
      'role': role.value,
      'shopId': shopId,
      'active': active,
      'lastLogin': lastLogin?.toIso8601String(),
      'processedRentalsCount': processedRentalsCount,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory AppUser.fromMap(String id, Map<String, dynamic> map) {
    return AppUser(
      id: id,
      displayName: map['displayName'] as String? ?? '',
      email: map['email'] as String? ?? '',
      role: UserRole.fromValue(map['role'] as String?),
      shopId: map['shopId'] as String?,
      active: map['active'] as bool? ?? true,
      lastLogin: DateTime.tryParse(map['lastLogin']?.toString() ?? ''),
      processedRentalsCount:
          (map['processedRentalsCount'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(map['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
