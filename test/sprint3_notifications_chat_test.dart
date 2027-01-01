import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/providers/core_providers.dart';
import 'package:seattap/core/services/active_view_tracker.dart';
import 'package:seattap/core/services/in_app_messaging_service.dart';
import 'package:seattap/core/services/notification_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/features/auth/model/app_user.dart';
import 'package:seattap/features/auth/model/user_repository.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/view/current_exam_page.dart';
import 'package:seattap/features/current_exam/viewmodel/chat_room_viewmodel.dart';
import 'package:seattap/features/exams/model/exam.dart';
import 'package:seattap/features/exams/model/exam_repository.dart';
import 'package:seattap/features/exams/view/invigilator_home_page.dart';
import 'package:seattap/features/notifications/model/app_notification.dart';
import 'package:seattap/features/notifications/model/notification_repository.dart';
import 'package:seattap/features/notifications/view/notifications_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _readWavPeakAmplitude(String relativePath) {
  final bytes = File(relativePath).readAsBytesSync();
  var maxAmp = 0;
  for (var i = 44; i <= bytes.length - 2; i += 2) {
    final sample = ByteData.sublistView(bytes, i, i + 2).getInt16(0, Endian.little);
    final absVal = sample.abs();
    if (absVal > maxAmp) maxAmp = absVal;
  }
  return maxAmp;
}

void main() {
  const testUser = AppUser(
    uid: 'inv-1',
    email: 'ahmad@graduate.utm.my',
    role: UserRole.invigilator,
    displayName: 'Dr. Ahmad Faiz',
  );

  group('In-App Notification & Chat Sound Effects', () {
    test('defines valid non-silent WAV assets for notification, chatSend, and chatReceive', () {
      expect(SoundCue.notification.assetPath, 'audios/notification.wav');
      expect(SoundCue.chatSend.assetPath, 'audios/chat_send.wav');
      expect(SoundCue.chatReceive.assetPath, 'audios/chat_receive.wav');

      expect(_readWavPeakAmplitude('assets/audios/notification.wav'), greaterThan(12000));
      expect(_readWavPeakAmplitude('assets/audios/chat_send.wav'), greaterThan(12000));
      expect(_readWavPeakAmplitude('assets/audios/chat_receive.wav'), greaterThan(12000));
    });

    test('ChatRoomViewModel plays chatSend sound cue when sending a message', () async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final sound = NoopSoundEffectService();
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(testUser),
          currentExamRepositoryProvider.overrideWithValue(repo),
          soundEffectServiceProvider.overrideWithValue(sound),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(chatRoomViewModelProvider('exam-1').notifier)
          .sendMessage('All students seated.');
      expect(ok, isTrue);
      expect(sound.playedCues, [SoundCue.chatSend]);
    });

    test('InAppNotificationSoundWatcher skips baseline and plays cues for new messages', () async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final notifRepo = InMemoryNotificationRepository();
      final sound = NoopSoundEffectService();
      final now = DateTime.now();
      final activeExam = Exam(
        id: 'exam-1',
        courseCode: 'SECJ3033',
        courseName: 'Mobile Application Programming',
        venue: 'N28A · Exam Hall A',
        startAt: now.subtract(const Duration(minutes: 20)),
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 24,
        checkedIn: 18,
        invigilatorIds: const ['inv-1'],
      );

      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(testUser),
          currentExamRepositoryProvider.overrideWithValue(repo),
          notificationRepositoryProvider.overrideWithValue(notifRepo),
          visibleExamsProvider.overrideWith((_) => Stream.value([activeExam])),
          soundEffectServiceProvider.overrideWithValue(sound),
        ],
      );
      addTearDown(container.dispose);

      final watcher = container.read(inAppNotificationSoundWatcherProvider);
      watcher.syncExams(testUser, [activeExam]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sound.playedCues, isEmpty);

      // Incoming message from co-invigilator triggers chatReceive cue.
      await repo.sendMessage(
        examId: 'exam-1',
        senderId: 'inv-2',
        senderName: 'Ms. Joanne Tan',
        text: 'Need extra answer booklets.',
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sound.playedCues, [SoundCue.chatReceive]);
    });

    test('InAppNotificationSoundWatcher skips per-exam chat listeners for Exam Officers', () async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-eo');
      final notifRepo = InMemoryNotificationRepository();
      final sound = NoopSoundEffectService();
      const officerUser = AppUser(
        uid: 'eo-1',
        email: 'nurul.huda.eo@graduate.utm.my',
        role: UserRole.examOfficer,
        displayName: 'Pn. Nurul Huda binti Othman',
      );
      final now = DateTime.now();
      final activeExam = Exam(
        id: 'exam-eo',
        courseCode: 'SECJ1023',
        courseName: 'Programming Technique II',
        venue: 'N24 · DK 8',
        startAt: now.subtract(const Duration(minutes: 20)),
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 48,
        checkedIn: 10,
        invigilatorIds: const ['inv-lizawati'],
      );

      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWithValue(officerUser),
          currentExamRepositoryProvider.overrideWithValue(repo),
          notificationRepositoryProvider.overrideWithValue(notifRepo),
          visibleExamsProvider.overrideWith((_) => Stream.value([activeExam])),
          soundEffectServiceProvider.overrideWithValue(sound),
        ],
      );
      addTearDown(container.dispose);

      final watcher = container.read(inAppNotificationSoundWatcherProvider);
      watcher.syncExams(officerUser, [activeExam]);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      await repo.sendMessage(
        examId: 'exam-eo',
        senderId: 'inv-lizawati',
        senderName: 'Ms. Lizawati binti Mi Yusuf',
        text: 'Paper count confirmed.',
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sound.playedCues, isEmpty);
    });
  });

  group('NotificationsPage & Unread Indicator Badges', () {
    testWidgets('NotificationsPage renders notifications, marks all read, and clears unread dot',
        (tester) async {
      final repo = InMemoryNotificationRepository([
        AppNotification(
          id: 'n1',
          title: 'New exam scheduled',
          body: 'SECJ3623 (DK 8) was added to the schedule.',
          type: AppNotificationType.scheduleImport,
          examId: 'exam-1',
          createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWithValue(testUser),
            notificationRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const NotificationsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New exam scheduled'), findsOneWidget);
      expect(find.text('SECJ3623 (DK 8) was added to the schedule.'), findsOneWidget);
      expect(find.byKey(const ValueKey('notification-unread-dot-n1')), findsOneWidget);

      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('notification-unread-dot-n1')), findsNothing);
    });

    testWidgets('HomeHeader bell icon and CurrentExamPage chat button show unread badges',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final notifRepo = InMemoryNotificationRepository([
        AppNotification(
          id: 'n1',
          title: 'Venue updated',
          body: 'Moved to DK 2.',
          type: AppNotificationType.examUpdate,
          createdAt: DateTime.now(),
        ),
      ]);
      final examRepo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final now = DateTime.now();
      final activeExam = Exam(
        id: 'exam-1',
        courseCode: 'SECJ3033',
        courseName: 'Mobile Application Programming',
        venue: 'N28A · Exam Hall A',
        startAt: now.subtract(const Duration(minutes: 20)),
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 24,
        checkedIn: 18,
        invigilatorIds: const ['inv-1'],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            currentUserProvider.overrideWithValue(testUser),
            notificationRepositoryProvider.overrideWithValue(notifRepo),
            visibleExamsProvider.overrideWith((_) => Stream.value([activeExam])),
            inAppMessagingServiceProvider.overrideWithValue(NoopInAppMessagingService()),
            soundEffectServiceProvider.overrideWithValue(NoopSoundEffectService()),
            currentExamRepositoryProvider.overrideWithValue(examRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const InvigilatorHomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bell-unread-badge')), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            currentUserProvider.overrideWithValue(testUser),
            inAppMessagingServiceProvider.overrideWithValue(NoopInAppMessagingService()),
            soundEffectServiceProvider.overrideWithValue(NoopSoundEffectService()),
            currentExamRepositoryProvider.overrideWithValue(examRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const CurrentExamPage(examId: 'exam-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-unread-badge')), findsOneWidget);

      final tracker = ChatReadTracker(prefs);
      await tracker.markRead(
        userId: 'inv-1',
        examId: 'exam-1',
        readAt: DateTime.now().add(const Duration(minutes: 1)),
      );
      expect(tracker.lastReadAt(userId: 'inv-1', examId: 'exam-1'), isNotNull);
    });
  });
}
