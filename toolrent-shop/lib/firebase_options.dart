import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// PLACEHOLDER — replaced by `flutterfire configure`.
///
/// Run (from toolrent-shop/):
///   flutterfire configure --project=toolrent-pro
/// select Android only. That registers com.toolrent.shop in the
/// toolrent-pro project and regenerates this file with real values
/// plus android/app/google-services.json. Until then the app
/// compiles and tests pass, but Firebase calls will fail.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return android;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return android;
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAg8xpES8g9_kIBe2dd8FfoRsE4RyZvXYA',
    appId: '1:929688557539:android:1990c6d068dc02b03772d6',
    messagingSenderId: '929688557539',
    projectId: 'toolrent-pro',
    storageBucket: 'toolrent-pro.firebasestorage.app',
  );
}
