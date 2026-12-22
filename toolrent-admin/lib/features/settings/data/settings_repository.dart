import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Platform settings stored in `settings/platform`.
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

  /// Latest released Shop app version (pubspec format, e.g.
  /// `1.0.0+1`). Shop installs older than this are blocked by
  /// a non-closable update popup. Empty disables the check.
  final String shopAppVersion;

  /// Link the update popup's Update button opens (usually the
  /// Play Store link).
  final String shopAppUpdateUrl;

  static const defaults = PlatformSettings(
    platformName: 'ToolRent Pro',
    supportEmail: 'support@toolrent.com',
    maintenanceMode: false,
  );

  PlatformSettings copyWith({
    String? platformName,
    String? supportEmail,
    bool? maintenanceMode,
    String? shopAppVersion,
    String? shopAppUpdateUrl,
  }) => PlatformSettings(
    platformName: platformName ?? this.platformName,
    supportEmail: supportEmail ?? this.supportEmail,
    maintenanceMode: maintenanceMode ?? this.maintenanceMode,
    shopAppVersion: shopAppVersion ?? this.shopAppVersion,
    shopAppUpdateUrl: shopAppUpdateUrl ?? this.shopAppUpdateUrl,
  );

  Map<String, dynamic> toMap() => {
    'platformName': platformName,
    'supportEmail': supportEmail,
    'maintenanceMode': maintenanceMode,
    'shopAppVersion': shopAppVersion,
    'shopAppUpdateUrl': shopAppUpdateUrl,
  };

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

abstract class SettingsRepository {
  Stream<PlatformSettings> watchSettings();

  /// Saves platform identity fields only (partial merge).
  /// Version, update link and maintenance mode are deliberately
  /// excluded so saving this section can never silently revert
  /// a change made in another section.
  Future<void> savePlatformIdentity(String platformName, String supportEmail);

  /// Saves Shop App Update (force-update) fields only (partial
  /// merge). Identity and maintenance mode are never touched.
  Future<void> saveShopAppUpdate(
    String shopAppVersion,
    String shopAppUpdateUrl,
  );

  /// Persists the maintenance flag immediately, on its own.
  /// Turning it on hard-blocks the Shop app for every shop user.
  Future<void> setMaintenanceMode(bool enabled);
}

class FirestoreSettingsRepository implements SettingsRepository {
  FirestoreSettingsRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _firestore.collection('settings').doc('platform');

  @override
  Stream<PlatformSettings> watchSettings() {
    return _doc.snapshots().map((doc) => PlatformSettings.fromMap(doc.data()));
  }

  @override
  Future<void> savePlatformIdentity(String platformName, String supportEmail) {
    return _doc.set({
      'platformName': platformName,
      'supportEmail': supportEmail,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> saveShopAppUpdate(
    String shopAppVersion,
    String shopAppUpdateUrl,
  ) {
    return _doc.set({
      'shopAppVersion': shopAppVersion,
      'shopAppUpdateUrl': shopAppUpdateUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> setMaintenanceMode(bool enabled) {
    return _doc.set({
      'maintenanceMode': enabled,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}

/// In-memory implementation for widget tests.
class MockSettingsRepository implements SettingsRepository {
  MockSettingsRepository([PlatformSettings? initial])
    : _settings = initial ?? PlatformSettings.defaults;

  PlatformSettings _settings;
  final _controller = StreamController<PlatformSettings>.broadcast();

  PlatformSettings get current => _settings;

  void _emit() {
    if (!_controller.isClosed) _controller.add(_settings);
  }

  @override
  Stream<PlatformSettings> watchSettings() async* {
    yield _settings;
    yield* _controller.stream;
  }

  @override
  Future<void> savePlatformIdentity(
    String platformName,
    String supportEmail,
  ) async {
    // Identity fields only, mirroring the Firestore partial
    // merge: version/link/maintenance are never touched here.
    _settings = _settings.copyWith(
      platformName: platformName,
      supportEmail: supportEmail,
    );
    _emit();
  }

  @override
  Future<void> saveShopAppUpdate(
    String shopAppVersion,
    String shopAppUpdateUrl,
  ) async {
    _settings = _settings.copyWith(
      shopAppVersion: shopAppVersion,
      shopAppUpdateUrl: shopAppUpdateUrl,
    );
    _emit();
  }

  @override
  Future<void> setMaintenanceMode(bool enabled) async {
    _settings = _settings.copyWith(maintenanceMode: enabled);
    _emit();
  }
}
