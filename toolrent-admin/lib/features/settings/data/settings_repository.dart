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
  Future<void> saveSettings(PlatformSettings settings);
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
      ...settings.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}

/// In-memory implementation for widget tests.
class MockSettingsRepository implements SettingsRepository {
  MockSettingsRepository([PlatformSettings? initial])
    : _settings = initial ?? PlatformSettings.defaults;

  PlatformSettings _settings;

  @override
  Stream<PlatformSettings> watchSettings() async* {
    yield _settings;
  }

  @override
  Future<void> saveSettings(PlatformSettings settings) async {
    _settings = settings;
  }
}
