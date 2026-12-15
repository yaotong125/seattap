import 'dart:async';

import 'package:firebase_in_app_messaging/firebase_in_app_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract class InAppMessagingService {
  Future<void> initialize();
  Future<void> triggerExamSessionOpened(String courseCode);
  Future<void> setSuppressed(bool suppress);
  void dispose();
}

/// Integrates `firebase_in_app_messaging` for Firebase Console announcements
/// while suppressing intrusive campaign modals during rapid NFC scanning.
class FirebaseInAppMessagingService implements InAppMessagingService {
  StreamSubscription<InAppMessagingClickEvent>? _clickSub;
  bool _initialized = false;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final fiam = FirebaseInAppMessaging.instance;
      await fiam.setAutomaticDataCollectionEnabled(true);
      _clickSub = fiam.onMessageClicked.listen((_) {});
    } catch (_) {
      // Safe no-op in widget tests or platforms where FIAM is unavailable.
    }
  }

  @override
  Future<void> triggerExamSessionOpened(String courseCode) async {
    try {
      await FirebaseInAppMessaging.instance.triggerEvent('exam_session_opened');
      if (courseCode.trim().isNotEmpty) {
        final sanitized =
            courseCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
        await FirebaseInAppMessaging.instance.triggerEvent('exam_$sanitized');
      }
    } catch (_) {}
  }

  @override
  Future<void> setSuppressed(bool suppress) async {
    try {
      await FirebaseInAppMessaging.instance.setMessagesSuppressed(suppress);
    } catch (_) {}
  }

  @override
  void dispose() {
    _clickSub?.cancel();
    _clickSub = null;
  }
}

class NoopInAppMessagingService implements InAppMessagingService {
  final List<String> triggeredCourses = [];
  bool suppressed = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> triggerExamSessionOpened(String courseCode) async {
    triggeredCourses.add(courseCode);
  }

  @override
  Future<void> setSuppressed(bool suppress) async {
    suppressed = suppress;
  }

  @override
  void dispose() {}
}

final inAppMessagingServiceProvider = Provider<InAppMessagingService>((ref) {
  final service = FirebaseInAppMessagingService();
  ref.onDispose(service.dispose);
  return service;
});
