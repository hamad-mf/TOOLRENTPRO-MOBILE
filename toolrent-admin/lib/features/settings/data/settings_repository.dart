import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Platform settings stored in `settings/platform`.
class PlatformSettings {
  const PlatformSettings({
    required this.platformName,
    required this.supportEmail,
    required this.maintenanceMode,
  });

  final String platformName;
  final String supportEmail;
  final bool maintenanceMode;

  static const defaults = PlatformSettings(
    platformName: 'ToolRent Pro',
    supportEmail: 'support@toolrent.com',
    maintenanceMode: false,
  );

  Map<String, dynamic> toMap() => {
    'platformName': platformName,
    'supportEmail': supportEmail,
    'maintenanceMode': maintenanceMode,
  };

  factory PlatformSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return defaults;
    return PlatformSettings(
      platformName: map['platformName'] as String? ?? defaults.platformName,
      supportEmail: map['supportEmail'] as String? ?? defaults.supportEmail,
      maintenanceMode: map['maintenanceMode'] as bool? ?? false,
    );
  }
}

abstract class SettingsRepository {
  Stream<PlatformSettings> watchSettings();

  /// Saves platform identity fields only. Maintenance mode is
  /// deliberately excluded so saving the form can never silently
  /// revert a maintenance toggle made (or confirmed) separately.
  Future<void> saveSettings(PlatformSettings settings);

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
  Future<void> saveSettings(PlatformSettings settings) {
    return _doc.set({
      'platformName': settings.platformName,
      'supportEmail': settings.supportEmail,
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
  Future<void> saveSettings(PlatformSettings settings) async {
    // Identity only, mirroring the Firestore implementation:
    // maintenanceMode is never touched here.
    _settings = PlatformSettings(
      platformName: settings.platformName,
      supportEmail: settings.supportEmail,
      maintenanceMode: _settings.maintenanceMode,
    );
    _emit();
  }

  @override
  Future<void> setMaintenanceMode(bool enabled) async {
    _settings = PlatformSettings(
      platformName: _settings.platformName,
      supportEmail: _settings.supportEmail,
      maintenanceMode: enabled,
    );
    _emit();
  }
}
