import 'app_user.dart';
import 'shop.dart';

/// Platform settings from `settings/platform` (read-only here).
class PlatformSettings {
  const PlatformSettings({
    required this.platformName,
    required this.supportEmail,
    required this.maintenanceMode,
    this.shopAppVersion = '',
    this.shopAppUpdateUrl = '',
  });

  final String platformName;
  final String supportEmail;
  final bool maintenanceMode;

  /// Latest released Shop app version set by the super admin
  /// (pubspec format, e.g. `1.0.0+1`). Installs older than
  /// this are blocked by the force-update popup. Empty (or
  /// malformed) disables the check — fail open.
  final String shopAppVersion;

  /// Link the update popup's Update button opens (usually
  /// the Play Store link).
  final String shopAppUpdateUrl;

  static const defaults = PlatformSettings(
    platformName: 'ToolRent Pro',
    supportEmail: 'support@toolrent.com',
    maintenanceMode: false,
  );

  @override
  bool operator ==(Object other) =>
      other is PlatformSettings &&
      other.platformName == platformName &&
      other.supportEmail == supportEmail &&
      other.maintenanceMode == maintenanceMode &&
      other.shopAppVersion == shopAppVersion &&
      other.shopAppUpdateUrl == shopAppUpdateUrl;

  @override
  int get hashCode => Object.hash(
    platformName,
    supportEmail,
    maintenanceMode,
    shopAppVersion,
    shopAppUpdateUrl,
  );

  factory PlatformSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return defaults;
    return PlatformSettings(
      platformName: map['platformName'] as String? ?? defaults.platformName,
      supportEmail: map['supportEmail'] as String? ?? defaults.supportEmail,
      maintenanceMode: map['maintenanceMode'] as bool? ?? false,
      shopAppVersion: map['shopAppVersion'] as String? ?? '',
      shopAppUpdateUrl: map['shopAppUpdateUrl'] as String? ?? '',
    );
  }
}

/// A fully admitted shop session: profile + shop + platform settings.
class ShopSession {
  const ShopSession({
    required this.user,
    required this.shop,
    required this.settings,
  });

  final AppUser user;
  final Shop shop;
  final PlatformSettings settings;

  UserRole get role => user.role!;
  bool get isFloorStaff => user.isFloorStaff;
  bool get isShopAdmin => user.isShopAdmin;
}

/// Live dashboard counters. Zeros until the subcollections exist.
class DashboardCounts {
  const DashboardCounts({
    this.totalTools = 0,
    this.availableTools = 0,
    this.rentedTools = 0,
    this.maintenanceTools = 0,
    this.customers = 0,
    this.activeRentals = 0,
  });

  final int totalTools;
  final int availableTools;
  final int rentedTools;
  final int maintenanceTools;
  final int customers;
  final int activeRentals;

  @override
  bool operator ==(Object other) =>
      other is DashboardCounts &&
      other.totalTools == totalTools &&
      other.availableTools == availableTools &&
      other.rentedTools == rentedTools &&
      other.maintenanceTools == maintenanceTools &&
      other.customers == customers &&
      other.activeRentals == activeRentals;

  @override
  int get hashCode => Object.hash(
    totalTools,
    availableTools,
    rentedTools,
    maintenanceTools,
    customers,
    activeRentals,
  );
}
