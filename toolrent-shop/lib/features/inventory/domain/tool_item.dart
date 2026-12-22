/// Tool status. Values are stored in Firestore and MUST match the
/// dashboard count queries in auth_repository.dart
/// ('available' / 'rented' / 'maintenance'; 'reserved' joins them).
enum ToolStatus {
  available('available', 'Available'),
  reserved('reserved', 'Reserved'),
  rented('rented', 'Rented'),
  maintenance('maintenance', 'Maintenance');

  const ToolStatus(this.value, this.label);

  final String value;
  final String label;

  static ToolStatus fromValue(String? value) {
    for (final status in ToolStatus.values) {
      if (status.value == value) return status;
    }
    return ToolStatus.available;
  }
}

/// Physical condition of a tool.
enum ToolCondition {
  excellent('excellent', 'Excellent'),
  good('good', 'Good'),
  fair('fair', 'Fair'),
  needsRepair('needs-repair', 'Needs Repair');

  const ToolCondition(this.value, this.label);

  final String value;
  final String label;

  static ToolCondition fromValue(String? value) {
    for (final condition in ToolCondition.values) {
      if (condition.value == value) return condition;
    }
    return ToolCondition.good;
  }
}

DateTime? parseInventoryDate(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// A rentable tool. Mirrors `shops/{shopId}/tools/{toolId}`.
class ToolItem {
  const ToolItem({
    required this.id,
    required this.name,
    this.serialNumber = '',
    this.brand = '',
    this.model = '',
    this.categoryId,
    this.categoryName = '',
    required this.dailyRate,
    this.condition = ToolCondition.good,
    this.status = ToolStatus.available,
    this.photoUrl,
    this.thumbUrl,
    this.conditionUpdatedBy = '',
    this.conditionUpdatedAt,
    this.createdBy = '',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String serialNumber;
  final String brand;
  final String model;
  final String? categoryId;

  /// Snapshot of the category name at save time; UI prefers the live
  /// category name when the categories stream is available.
  final String categoryName;

  /// Daily rental rate in rupees.
  final double dailyRate;
  final ToolCondition condition;
  final ToolStatus status;

  /// ImgBB URLs (uploaded via the ToolRent server). Null = no photo.
  final String? photoUrl;
  final String? thumbUrl;

  final String conditionUpdatedBy;
  final DateTime? conditionUpdatedAt;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get brandModel =>
      [brand, model].where((s) => s.trim().isNotEmpty).join(' ');
  String? get displayPhotoUrl => thumbUrl ?? photoUrl;

  ToolItem copyWith({
    String? name,
    String? serialNumber,
    String? brand,
    String? model,
    String? categoryId,
    bool clearCategory = false,
    String? categoryName,
    double? dailyRate,
    ToolCondition? condition,
    ToolStatus? status,
    String? photoUrl,
    String? thumbUrl,
    bool clearPhoto = false,
  }) {
    return ToolItem(
      id: id,
      name: name ?? this.name,
      serialNumber: serialNumber ?? this.serialNumber,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      categoryName: clearCategory ? '' : (categoryName ?? this.categoryName),
      dailyRate: dailyRate ?? this.dailyRate,
      condition: condition ?? this.condition,
      status: status ?? this.status,
      photoUrl: clearPhoto ? null : (photoUrl ?? this.photoUrl),
      thumbUrl: clearPhoto ? null : (thumbUrl ?? this.thumbUrl),
      conditionUpdatedBy: conditionUpdatedBy,
      conditionUpdatedAt: conditionUpdatedAt,
      createdBy: createdBy,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ToolItem &&
      other.id == id &&
      other.name == name &&
      other.serialNumber == serialNumber &&
      other.brand == brand &&
      other.model == model &&
      other.categoryId == categoryId &&
      other.categoryName == categoryName &&
      other.dailyRate == dailyRate &&
      other.condition == condition &&
      other.status == status &&
      other.photoUrl == photoUrl &&
      other.thumbUrl == thumbUrl &&
      other.conditionUpdatedBy == conditionUpdatedBy &&
      other.conditionUpdatedAt == conditionUpdatedAt &&
      other.createdBy == createdBy &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    serialNumber,
    brand,
    model,
    categoryId,
    categoryName,
    dailyRate,
    condition,
    status,
    photoUrl,
    thumbUrl,
    conditionUpdatedBy,
    conditionUpdatedAt,
    createdBy,
    createdAt,
    updatedAt,
  );

  factory ToolItem.fromMap(String id, Map<String, dynamic> map) {
    return ToolItem(
      id: id,
      name: map['name'] as String? ?? '',
      serialNumber: map['serialNumber'] as String? ?? '',
      brand: map['brand'] as String? ?? '',
      model: map['model'] as String? ?? '',
      categoryId: map['categoryId'] as String?,
      categoryName: map['categoryName'] as String? ?? '',
      dailyRate: (map['dailyRate'] as num?)?.toDouble() ?? 0,
      condition: ToolCondition.fromValue(map['condition'] as String?),
      status: ToolStatus.fromValue(map['status'] as String?),
      photoUrl: map['photoUrl'] as String?,
      thumbUrl: map['thumbUrl'] as String?,
      conditionUpdatedBy: map['conditionUpdatedBy'] as String? ?? '',
      conditionUpdatedAt: parseInventoryDate(map['conditionUpdatedAt']),
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: parseInventoryDate(map['createdAt']),
      updatedAt: parseInventoryDate(map['updatedAt']),
    );
  }
}

/// A tool category. Mirrors `shops/{shopId}/categories/{categoryId}`.
/// Icon is stored as a stable key (see inventory_logic categoryIcons),
/// color as an ARGB int.
class ToolCategory {
  const ToolCategory({
    required this.id,
    required this.name,
    required this.slug,
    this.iconKey = 'build',
    this.colorValue = 0xFF0D6EFD,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String slug;
  final String iconKey;
  final int colorValue;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  @override
  bool operator ==(Object other) =>
      other is ToolCategory &&
      other.id == id &&
      other.name == name &&
      other.slug == slug &&
      other.iconKey == iconKey &&
      other.colorValue == colorValue &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, slug, iconKey, colorValue, createdAt, updatedAt);

  factory ToolCategory.fromMap(String id, Map<String, dynamic> map) {
    return ToolCategory(
      id: id,
      name: map['name'] as String? ?? '',
      slug: map['slug'] as String? ?? '',
      iconKey: map['icon'] as String? ?? 'build',
      colorValue: (map['color'] as num?)?.toInt() ?? 0xFF0D6EFD,
      createdAt: parseInventoryDate(map['createdAt']),
      updatedAt: parseInventoryDate(map['updatedAt']),
    );
  }
}
