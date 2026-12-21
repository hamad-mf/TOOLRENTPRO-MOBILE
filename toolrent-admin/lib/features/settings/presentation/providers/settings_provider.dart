import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => FirestoreSettingsRepository(),
);

final platformSettingsProvider = StreamProvider<PlatformSettings>(
  (ref) => ref.watch(settingsRepositoryProvider).watchSettings(),
);
