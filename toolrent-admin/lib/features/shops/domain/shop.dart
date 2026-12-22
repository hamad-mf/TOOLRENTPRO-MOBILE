/// Optional feature modules that can be enabled per shop.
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

/// Sentinel for [Shop.copyWith]: distinguishes "leave
/// subscriptionDueDay unchanged" from "set it to null (disabled)".
const Object _subscriptionDueDayUnset = Object();

/// A rental shop on the platform.
///
/// Mirrors the `shops/{shopId}` Firestore document so the
/// data layer and UI share one shape.
class Shop {
  final String id;
  final String name;
  final String slug;
  final String systemName;

  /// Shop contact mobile as entered (trimmed). Required in the
  /// admin form; empty only on shops created before this field
  /// existed — those show a "No mobile" warning until edited.
  final String phone;

  /// 10-digit normalized form of [phone] (see shop_contact.dart).
  final String phoneNormalized;

  /// Optional shop contact email, shown on invoices when set.
  final String email;
  final int maxUsers;
  final int maxTools;
  final bool active;
  final List<ShopFeature> features;
  final int currentUsersCount;
  final int currentToolsCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Subscription due day of the month (1-31), or null when the
  /// subscription is disabled / not set up for this shop. Written
  /// only through the subscription screen (see
  /// ShopsRepository.updateSubscription); the shop form preserves
  /// it and updateShop never sends it, so editing a shop cannot
  /// wipe the subscription setup.
  final int? subscriptionDueDay;

  /// Months marked paid, as `"YYYY-MM"` strings (sorted, deduped
  /// when read from Firestore). Same write rules as
  /// [subscriptionDueDay].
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
    required this.createdAt,
    required this.updatedAt,
    this.subscriptionDueDay,
    this.subscriptionPaidMonths = const [],
  });

  bool get hasPhone => phone.trim().isNotEmpty;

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
    DateTime? updatedAt,

    /// Pass an int to set the due day, null to disable the
    /// subscription, or omit to keep the current value.
    Object? subscriptionDueDay = _subscriptionDueDayUnset,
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
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      subscriptionDueDay:
          identical(subscriptionDueDay, _subscriptionDueDayUnset)
          ? this.subscriptionDueDay
          : subscriptionDueDay as int?,
      subscriptionPaidMonths:
          subscriptionPaidMonths ?? this.subscriptionPaidMonths,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'slug': slug,
      'systemName': systemName,
      'phone': phone,
      'phoneNormalized': phoneNormalized,
      'email': email,
      'maxUsers': maxUsers,
      'maxTools': maxTools,
      'active': active,
      'features': features.map((feature) => feature.label).toList(),
      'currentUsersCount': currentUsersCount,
      'currentToolsCount': currentToolsCount,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'subscriptionDueDay': subscriptionDueDay,
      'subscriptionPaidMonths': subscriptionPaidMonths,
    };
  }

  factory Shop.fromMap(String id, Map<String, dynamic> map) {
    final rawFeatures = (map['features'] as List<dynamic>? ?? const []);
    final rawPaidMonths = map['subscriptionPaidMonths'] is List
        ? map['subscriptionPaidMonths'] as List<dynamic>
        : const <dynamic>[];
    // Keep only well-formed "YYYY-MM" keys, deduped and sorted, so
    // a hand-edited document cannot confuse the UI/logic. An
    // invalid due day is kept as-is; subscription_logic treats it
    // as disabled (fail open).
    final paidMonths =
        rawPaidMonths
            .map((value) => value.toString())
            .where(
              (value) => RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(value),
            )
            .toSet()
            .toList()
          ..sort();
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
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(map['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      subscriptionDueDay: map['subscriptionDueDay'] is num
          ? (map['subscriptionDueDay'] as num).toInt()
          : null,
      subscriptionPaidMonths: List.unmodifiable(paidMonths),
    );
  }
}
