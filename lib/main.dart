import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/providers/core_providers.dart';
import 'core/services/in_app_messaging_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
    );
  } catch (_) {
    // Keep app launch resilient on platforms/tests where Firestore settings are locked.
  }
  // Keep App Check opt-in so sideloaded debug-signed APKs do not crash inside
  // `firebase_ai`'s unguarded `getToken()` call before generating content.
  const enableAppCheck = bool.fromEnvironment('ENABLE_APP_CHECK');
  if (enableAppCheck) {
    const useDebugProvider =
        kDebugMode || bool.fromEnvironment('APP_CHECK_DEBUG_PROVIDER');
    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: useDebugProvider
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
    } catch (_) {
      // Keep app launch resilient in offline/emulator environments before App Check setup.
    }
  }
  final prefs = await SharedPreferences.getInstance();
  final fiamService = FirebaseInAppMessagingService();
  unawaited(fiamService.initialize());
  runApp(ProviderScope(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      inAppMessagingServiceProvider.overrideWithValue(fiamService),
    ],
    child: const SeatTapApp(),
  ));
}
