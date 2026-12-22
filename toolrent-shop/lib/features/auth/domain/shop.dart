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
  });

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
      _featuresEqual(other.features, features) &&
      other.currentUsersCount == currentUsersCount &&
      other.currentToolsCount == currentToolsCount;

  static bool _featuresEqual(List<ShopFeature> a, List<ShopFeature> b) {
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
    );
  }
}
