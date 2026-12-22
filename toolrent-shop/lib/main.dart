import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'features/notifications/data/notification_service.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Background/terminated FCM handler (own isolate; top-level
  // function). Must be registered before runApp.
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  // Creates the notification channel + foreground display.
  // Best effort and time-bounded inside the service, so it can
  // never stall startup. Permission is NOT requested here; that
  // happens after sign-in, when the device registers.
  await FirebaseNotificationService.shared.initialize();
  runApp(const ProviderScope(child: ToolRentShopApp()));
}
