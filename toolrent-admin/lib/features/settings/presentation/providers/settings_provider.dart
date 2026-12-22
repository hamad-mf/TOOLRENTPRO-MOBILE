import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/notification_server_client.dart';
import '../../data/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => FirestoreSettingsRepository(),
);

final platformSettingsProvider = StreamProvider<PlatformSettings>(
  (ref) => ref.watch(settingsRepositoryProvider).watchSettings(),
);

/// Push-notification sender (ToolRent server). Override with a
/// fake in tests so no network / FirebaseAuth is touched.
final notificationServerClientProvider = Provider<NotificationServerClient>(
  (ref) => HttpNotificationServerClient(),
);
