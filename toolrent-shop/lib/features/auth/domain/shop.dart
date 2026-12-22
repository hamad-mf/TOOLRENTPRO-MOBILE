/// Optional feature modules enabled per shop by the Super Admin.
/// Firestore stores the [label] strings in `shops/{id}.features`
/// (see toolrent-admin ShopFeature) — keep these in sync.
enum ShopFeature {
  categories('Categories'),
  toolsInventory('Tools Inventory'),
  customers('Customers'),
  rentals('Rentals & Returns'),
  reports('Reports'),
  pdfInvoicing('PDF Invoicing'),
  qrCodes('QR Codes');

  const ShopFeature(this.label);

  final String label;

  static ShopFeature? fromLabel(String value) {
    for (final feature in ShopFeature.values) {
      if (feature.label == value) return feature;
    }
    return null;
  }
}

/// The signed-in user's shop. Mirrors `shops/{shopId}`.
class Shop {
  final String id;
  final String name;
  final String slug;
  final String systemName;

  /// Shop contact mobile as entered in the Admin app (required
  /// there; empty on shops created before the field existed).
  final String phone;
  final String phoneNormalized;

  /// Optional shop contact email.
  final String email;
  final int maxUsers;
  final int maxTools;
  final bool active;
  final List<ShopFeature> features;
  final int currentUsersCount;
  final int currentToolsCount;

  /// Subscription due day of month (1–31), set by the Super
  /// Admin. Null/absent disables subscription tracking for this
  /// shop — no banner, no payment block (fail open).
  final int? subscriptionDueDay;

  /// Months the Super Admin has marked paid, as `"YYYY-MM"`
  /// keys. A paid month never warns or blocks.
  final List<String> subscriptionPaidMonths;

  const Shop({
    required this.id,
    required this.name,
    required this.slug,
    required this.systemName,
    this.phone = '',
    this.phoneNormalized = '',
    this.email = '',
    required this.maxUsers,
    required this.maxTools,
    required this.active,
    required this.features,
    required this.currentUsersCount,
    required this.currentToolsCount,
    this.subscriptionDueDay,
    this.subscriptionPaidMonths = const [],
  });

  Shop copyWith({
    String? name,
    String? slug,
    String? systemName,
    String? phone,
    String? phoneNormalized,
    String? email,
    int? maxUsers,
    int? maxTools,
    bool? active,
    List<ShopFeature>? features,
    int? currentUsersCount,
    int? currentToolsCount,
    // Sentinel so callers can explicitly clear the due day back
    // to null (tracking disabled), not just set a new one.
    Object? subscriptionDueDay = _unset,
    List<String>? subscriptionPaidMonths,
  }) {
    return Shop(
      id: id,
      name: name ?? this.name,
      slug: slug ?? this.slug,
      systemName: systemName ?? this.systemName,
      phone: phone ?? this.phone,
      phoneNormalized: phoneNormalized ?? this.phoneNormalized,
      email: email ?? this.email,
      maxUsers: maxUsers ?? this.maxUsers,
      maxTools: maxTools ?? this.maxTools,
      active: active ?? this.active,
      features: features ?? this.features,
      currentUsersCount: currentUsersCount ?? this.currentUsersCount,
      currentToolsCount: currentToolsCount ?? this.currentToolsCount,
      subscriptionDueDay: identical(subscriptionDueDay, _unset)
          ? this.subscriptionDueDay
          : subscriptionDueDay as int?,
      subscriptionPaidMonths:
          subscriptionPaidMonths ?? this.subscriptionPaidMonths,
    );
  }

  static const _unset = Object();

  bool hasFeature(ShopFeature feature) => features.contains(feature);

  bool get hasPhone => phone.trim().isNotEmpty;

  String get displayName => systemName.trim().isNotEmpty ? systemName : name;

  /// Value equality: identical Firestore
  /// re-emissions must not rebuild dependent providers/screens.
  @override
  bool operator ==(Object other) =>
      other is Shop &&
      other.id == id &&
      other.name == name &&
      other.slug == slug &&
      other.systemName == systemName &&
      other.phone == phone &&
      other.phoneNormalized == phoneNormalized &&
      other.email == email &&
      other.maxUsers == maxUsers &&
      other.maxTools == maxTools &&
      other.active == active &&
      _listEqual(other.features, features) &&
      other.currentUsersCount == currentUsersCount &&
      other.currentToolsCount == currentToolsCount &&
      other.subscriptionDueDay == subscriptionDueDay &&
      _listEqual(other.subscriptionPaidMonths, subscriptionPaidMonths);

  static bool _listEqual<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    slug,
    systemName,
    phone,
    phoneNormalized,
    email,
    maxUsers,
    maxTools,
    active,
    Object.hashAll(features),
    currentUsersCount,
    currentToolsCount,
    subscriptionDueDay,
    Object.hashAll(subscriptionPaidMonths),
  );

  factory Shop.fromMap(String id, Map<String, dynamic> map) {
    final rawFeatures = (map['features'] as List<dynamic>? ?? const []);
    return Shop(
      id: id,
      name: map['name'] as String? ?? '',
      slug: map['slug'] as String? ?? '',
      systemName: map['systemName'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      phoneNormalized: map['phoneNormalized'] as String? ?? '',
      email: map['email'] as String? ?? '',
      maxUsers: (map['maxUsers'] as num?)?.toInt() ?? 1,
      maxTools: (map['maxTools'] as num?)?.toInt() ?? 1,
      active: map['active'] as bool? ?? true,
      features: rawFeatures
          .map((value) => ShopFeature.fromLabel(value.toString()))
          .whereType<ShopFeature>()
          .toList(),
      currentUsersCount: (map['currentUsersCount'] as num?)?.toInt() ?? 0,
      currentToolsCount: (map['currentToolsCount'] as num?)?.toInt() ?? 0,
      // Defensive: a non-numeric due day or non-list paid months
      // in Firestore must fail open (tracking disabled), never
      // crash the shop stream or block the shop.
      subscriptionDueDay: map['subscriptionDueDay'] is num
          ? (map['subscriptionDueDay'] as num).toInt()
          : null,
      subscriptionPaidMonths: map['subscriptionPaidMonths'] is List
          ? (map['subscriptionPaidMonths'] as List).whereType<String>().toList()
          : const [],
    );
  }
}
