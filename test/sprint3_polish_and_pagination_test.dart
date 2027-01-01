import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/in_app_messaging_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/core/widgets/common_widgets.dart';
import 'package:seattap/core/widgets/skeleton_screens.dart';
import 'package:seattap/features/auth/model/app_user.dart';
import 'package:seattap/features/auth/model/user_repository.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/model/scan_outcome_data.dart';
import 'package:seattap/features/current_exam/model/sprint2_models.dart';
import 'package:seattap/features/current_exam/view/allocate_seats_page.dart';
import 'package:seattap/features/current_exam/view/attendance_page.dart';
import 'package:seattap/features/current_exam/view/chat_room_page.dart';
import 'package:seattap/features/current_exam/view/contact_absentees_page.dart';
import 'package:seattap/features/current_exam/view/current_exam_page.dart';
import 'package:seattap/features/current_exam/view/ticket_info_page.dart';
import 'package:seattap/features/current_exam/view/widgets/radar_loader.dart';
import 'package:seattap/features/exams/model/exam.dart';
import 'package:seattap/features/exams/model/exam_import_validator.dart';
import 'package:seattap/features/exams/model/exam_repository.dart';
import 'package:seattap/features/exams/view/exam_details_page.dart';
import 'package:seattap/features/exams/view/exam_officer_dashboard_page.dart';
import 'package:seattap/features/exams/view/exams_list_page.dart';
import 'package:seattap/features/exams/view/import_exam_preview_page.dart';
import 'package:seattap/features/exams/view/invigilator_home_page.dart';
import 'package:seattap/features/notifications/model/app_notification.dart';
import 'package:seattap/features/notifications/model/notification_repository.dart';
import 'package:seattap/features/notifications/view/notifications_page.dart';

class _NeverLoadingExamRepo extends InMemoryCurrentExamRepository {
  _NeverLoadingExamRepo()
      : super(sessions: const {}, students: const {}, enrollments: const []);

  @override
  Stream<ExamSessionInfo?> watchSession(String examId) =>
      const Stream<ExamSessionInfo?>.empty();

  @override
  Stream<List<ExamAttendance>> watchAttendances(String examId) =>
      const Stream<List<ExamAttendance>>.empty();

  @override
  Stream<List<ChatMessage>> watchMessages(String examId, {int limit = 30}) =>
      const Stream<List<ChatMessage>>.empty();
}

class _NeverLoadingNotificationRepo implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watchNotifications({
    required String uid,
    required String roleName,
    int limit = 20,
  }) =>
      const Stream<List<AppNotification>>.empty();

  @override
  Future<List<AppNotification>> fetchOlderNotifications({
    required String uid,
    required String roleName,
    required DateTime beforeCreatedAt,
    int limit = 20,
  }) async =>
      const [];

  @override
  Future<void> markRead({required String notificationId, required String uid}) async {}

  @override
  Future<void> markAllRead({
    required List<String> notificationIds,
    required String uid,
  }) async {}

  @override
  Future<int> countTotalNotifications() async => 0;
}

Widget _wrap(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      inAppMessagingServiceProvider.overrideWithValue(NoopInAppMessagingService()),
      soundEffectServiceProvider.overrideWithValue(NoopSoundEffectService()),
      ...overrides,
    ].cast(),
    child: MaterialApp(
      key: UniqueKey(),
      theme: AppTheme.light(),
      home: child,
    ),
  );
}

void main() {
  const invigilator = AppUser(
    uid: 'inv-1',
    email: 'ahmad@graduate.utm.my',
    role: UserRole.invigilator,
    displayName: 'Dr. Ahmad Faiz',
  );
  const officer = AppUser(
    uid: 'eo-1',
    email: 'examofficer@graduate.utm.my',
    role: UserRole.examOfficer,
    displayName: 'Siti Nurhaliza',
  );

  group('Dedicated Layout-Matching Skeleton Screens', () {
    testWidgets('renders matching skeletons for exam & home screens while loading',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const InvigilatorHomePage(),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            visibleExamsProvider.overrideWith((_) => const Stream<List<Exam>>.empty()),
          ],
        ),
      );
      await tester.pump();
      expect(find.byType(InvigilatorHomeSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ExamOfficerDashboardPage(),
          overrides: [
            currentUserProvider.overrideWithValue(officer),
            visibleExamsProvider.overrideWith((_) => const Stream<List<Exam>>.empty()),
          ],
        ),
      );
      await tester.pump();
      expect(find.byType(ExamOfficerDashboardSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ExamsListPage(),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            visibleExamsProvider.overrideWith((_) => const Stream<List<Exam>>.empty()),
          ],
        ),
      );
      await tester.pump();
      expect(find.byType(ExamsListSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ExamDetailsPage(examId: 'e1'),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            examProvider('e1').overrideWith((_) => const Stream<Exam?>.empty()),
            allExamsProvider.overrideWith((_) => const Stream<List<Exam>>.empty()),
          ],
        ),
      );
      await tester.pump();
      expect(find.byType(ExamDetailsSkeleton), findsOneWidget);
    });

    testWidgets('renders matching skeletons for current_exam & notifications while loading',
        (tester) async {
      final neverRepo = _NeverLoadingExamRepo();
      await tester.pumpWidget(
        _wrap(
          const CurrentExamPage(examId: 'e1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(neverRepo)],
        ),
      );
      await tester.pump();
      expect(find.byType(SeatMapPageSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const AllocateSeatsPage(examId: 'e1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(neverRepo)],
        ),
      );
      await tester.pump();
      expect(find.byType(SeatMapPageSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const AttendancePage(examId: 'e1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(neverRepo)],
        ),
      );
      await tester.pump();
      expect(find.byType(AttendanceSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ContactAbsenteesPage(examId: 'e1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(neverRepo)],
        ),
      );
      await tester.pump();
      expect(find.byType(ContactAbsenteesSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ChatRoomPage(examId: 'e1'),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            currentExamRepositoryProvider.overrideWithValue(neverRepo),
          ],
        ),
      );
      await tester.pump();
      expect(find.byType(ChatRoomSkeleton), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const NotificationsPage(),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            notificationRepositoryProvider.overrideWithValue(_NeverLoadingNotificationRepo()),
          ],
        ),
      );
      await tester.pump();
      expect(find.byType(NotificationsSkeleton), findsOneWidget);
    });
  });

  group('Visual Consistency & Radar Animation', () {
    testWidgets('AppSearchBar pill widget is used consistently on Current Exam, Allocate Seats, and Contact Absentees',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');

      await tester.pumpWidget(
        _wrap(
          const CurrentExamPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppSearchBar), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const AllocateSeatsPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('seat-B4')));
      await tester.pumpAndSettle();
      expect(find.byType(AppSearchBar), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ContactAbsenteesPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search absentees'));
      await tester.pumpAndSettle();
      expect(find.byType(AppSearchBar), findsOneWidget);
    });

    testWidgets('RadarLoader spins smoothly right from frame 1 when animate is true',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Center(child: RadarLoader(size: 180, animate: true)),
          ),
        ),
      );
      // Advance a few smooth frames without jumping backwards or throwing.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.byType(RadarLoader), findsOneWidget);
    });
  });

  group('Seat Map Default Centering Across All Render Sites', () {
    Future<void> expectViewerCentered(WidgetTester tester, String siteLabel) async {
      final viewerFinder = find.byType(InteractiveViewer);
      expect(viewerFinder, findsOneWidget, reason: siteLabel);
      final viewer = tester.widget<InteractiveViewer>(viewerFinder);
      final viewerRect = tester.getRect(viewerFinder);
      final childBox = tester.getSize(find.descendant(of: viewerFinder, matching: find.byType(SizedBox)).first);
      final m = viewer.transformationController!.value;
      final scale =
          math.sqrt(m.storage[0] * m.storage[0] + m.storage[1] * m.storage[1]);
      final t = m.getTranslation();
      final expectedTx = (viewerRect.width - childBox.width * scale) / 2.0;
      final expectedTy = (viewerRect.height - childBox.height * scale) / 2.0;
      expect(t.x, closeTo(expectedTx, 1.5), reason: '$siteLabel X centering');
      expect(t.y, closeTo(expectedTy, 1.5), reason: '$siteLabel Y centering');
    }

    testWidgets('centers on CurrentExamPage, AllocateSeatsPage, and TicketInfo dialog',
        (tester) async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      const lectureVenue = Venue(
        hall: 'DK 1',
        building: 'N28A',
        type: VenueType.lectureHall,
        row: 8,
        column: 8,
        aisle: 2,
        aisles: [2, 6],
      );
      final now = DateTime.now();

      // Portrait tests
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        _wrap(
          const CurrentExamPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      await expectViewerCentered(tester, 'CurrentExamPage portrait');

      await tester.pumpWidget(
        _wrap(
          const AllocateSeatsPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      await expectViewerCentered(tester, 'AllocateSeatsPage portrait');

      await tester.pumpWidget(
        _wrap(
          TicketInfoPage(
            ticket: TicketInfoArgs(
              examId: 'lecture-1',
              courseCode: 'SECR2043',
              studentName: 'Nurul Huda',
              matricId: '2210003',
              section: '02',
              seatCode: 'C5',
              venueDisplay: 'N28A · DK 1',
              startTime: now,
              endTime: now.add(const Duration(hours: 2)),
              venue: lectureVenue,
            ),
          ),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ticket-info-card')));
      await tester.pumpAndSettle();
      await expectViewerCentered(tester, 'TicketInfoPage Lecture Hall dialog');

      // Landscape tests
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpWidget(
        _wrap(
          const CurrentExamPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      await expectViewerCentered(tester, 'CurrentExamPage landscape');

      await tester.pumpWidget(
        _wrap(
          const AllocateSeatsPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      await expectViewerCentered(tester, 'AllocateSeatsPage landscape');
    });
  });

  group('Audio Loudness Parity & Zero-Click Endpoints', () {
    test('all 6 WAV files share consistent RMS loudness and zero start/end clicks', () {
      final rmsValues = <double>[];
      for (final cue in SoundCue.values) {
        final bytes = File('assets/${cue.assetPath}').readAsBytesSync();
        final dataLen = bytes.length - 44;
        final count = dataLen ~/ 2;
        final samples = <double>[];
        for (var i = 44; i <= bytes.length - 2; i += 2) {
          samples.add(
            ByteData.sublistView(bytes, i, i + 2).getInt16(0, Endian.little) / 32767.0,
          );
        }
        final rms = math.sqrt(samples.map((x) => x * x).reduce((a, b) => a + b) / count);
        final peak = samples.map((x) => x.abs()).reduce(math.max);
        final startMax = samples.take(16).map((x) => x.abs()).reduce(math.max);
        final endMax = samples.skip(count - 16).map((x) => x.abs()).reduce(math.max);

        rmsValues.add(rms);
        expect(peak, lessThan(0.85), reason: '${cue.name} must leave headroom');
        expect(startMax, lessThan(0.015), reason: '${cue.name} start click');
        expect(endMax, lessThan(0.015), reason: '${cue.name} end click');
        expect(cue.defaultVolume, SoundCue.unifiedVolume);
      }

      final minRms = rmsValues.reduce(math.min);
      final maxRms = rmsValues.reduce(math.max);
      final spreadDb = 20 * (math.log(maxRms / minRms) / math.ln10);
      expect(spreadDb, lessThan(2.0), reason: 'RMS loudness must be balanced within 2 dB');
    });
  });

  group('Chat Bottom-Start & List Pagination', () {
    testWidgets('ChatRoomPage opens immediately at latest message and supports history pagination',
        (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final base = DateTime.now().subtract(const Duration(hours: 2));
      final messages = List<ChatMessage>.generate(
        45,
        (i) => ChatMessage(
          id: 'm-$i',
          senderId: i.isEven ? 'inv-2' : 'inv-1',
          senderName: i.isEven ? 'Ms. Joanne' : 'Dr. Ahmad Faiz',
          text: 'Hall update message #$i',
          sentAt: base.add(Duration(minutes: i * 2)),
        ),
      );
      final session = ExamSessionInfo(
        examId: 'chat-paged',
        code: 'SECJ3033',
        courseName: 'Mobile Application Programming',
        building: 'N28A',
        hall: 'Exam Hall A',
        sections: const ['01'],
        invigilators: const ['inv-1', 'inv-2'],
        noOfAttendees: 10,
        startTime: base,
        endTime: base.add(const Duration(hours: 4)),
        venue: const Venue(hall: 'Exam Hall A', building: 'N28A', row: 6, column: 4, aisle: 2),
      );
      final repo = InMemoryCurrentExamRepository(
        sessions: {'chat-paged': session},
        students: const {},
        enrollments: const [],
        initialMessages: {'chat-paged': messages},
      );

      // Verify repository pagination contract directly.
      final latest30 = await repo.watchMessages('chat-paged', limit: 30).first;
      expect(latest30.length, 30);
      expect(latest30.first.id, 'm-15');
      expect(latest30.last.id, 'm-44');

      final older15 = await repo.fetchOlderMessages(
        examId: 'chat-paged',
        beforeSentAt: latest30.first.sentAt,
        limit: 30,
      );
      expect(older15.length, 15);
      expect(older15.first.id, 'm-0');
      expect(older15.last.id, 'm-14');

      await tester.pumpWidget(
        _wrap(
          const ChatRoomPage(examId: 'chat-paged'),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            currentExamRepositoryProvider.overrideWithValue(repo),
          ],
        ),
      );
      // Single pump after stream resolves: latest message MUST already be visible at bottom!
      await tester.pump();
      await tester.pump();
      expect(find.text('Hall update message #44'), findsOneWidget);
      final scroll = tester.widget<CustomScrollView>(find.byType(CustomScrollView));
      expect(scroll.reverse, isTrue);
      expect(scroll.controller!.offset, 0.0);
    });

    testWidgets('ExamsListPage, NotificationsPage, ContactAbsenteesPage, and ImportExamPreviewPage paginate cleanly',
        (tester) async {
      final now = DateTime.now();

      // 1. ExamsListPage: 25 exams -> initial 20 + Load more button
      final exams = List<Exam>.generate(
        25,
        (i) => Exam(
          id: 'ex-$i',
          courseCode: 'SECJ${3000 + i}',
          courseName: 'Exam Course $i',
          venue: 'N28A · Hall $i',
          startAt: now.add(Duration(hours: 2 + i)),
          endAt: now.add(Duration(hours: 4 + i)),
          totalSeats: 24,
          checkedIn: 0,
          invigilatorIds: const ['inv-1'],
        ),
      );
      await tester.pumpWidget(
        _wrap(
          const ExamsListPage(),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            visibleExamsProvider.overrideWith((_) => Stream.value(exams)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Exam Course 0'), findsOneWidget);
      expect(find.text('Exam Course 24'), findsNothing);

      // Drag down to end of initial 20-item page -> auto-loads next page seamlessly.
      await tester.drag(find.byType(ListView), const Offset(0, -1800));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1800));
      await tester.pumpAndSettle();
      expect(find.text('Exam Course 24'), findsOneWidget);

      // 2. NotificationsPage: 25 notifications -> initial 20 + cursor loadMore
      final notifs = List<AppNotification>.generate(
        25,
        (i) => AppNotification(
          id: 'n-$i',
          title: 'Alert $i',
          body: 'Body $i',
          type: AppNotificationType.examUpdate,
          createdAt: now.subtract(Duration(minutes: i * 5)),
        ),
      );
      final notifRepo = InMemoryNotificationRepository(notifs);
      await tester.pumpWidget(
        _wrap(
          const NotificationsPage(),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            notificationRepositoryProvider.overrideWithValue(notifRepo),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Alert 0'), findsOneWidget);
      expect(find.text('Alert 24'), findsNothing);

      final olderNotifs = await notifRepo.fetchOlderNotifications(
        uid: 'inv-1',
        roleName: 'invigilator',
        beforeCreatedAt: notifs[19].createdAt,
        limit: 20,
      );
      expect(olderNotifs.length, 5);

      // 3. ContactAbsenteesPage: 25 absentees -> initial 20
      final students = <String, Student>{};
      final enrollments = <Enrollment>[];
      for (var i = 0; i < 25; i++) {
        final matric = '22200${i.toString().padLeft(2, '0')}';
        students[matric] = Student(
          matricId: matric,
          name: 'Student ${i.toString().padLeft(2, '0')}',
          phoneNo: '+60 12-300 00${i.toString().padLeft(2, '0')}',
        );
        enrollments.add(Enrollment(matricId: matric, code: 'SECJ3033', section: '01'));
      }
      final absRepo = InMemoryCurrentExamRepository(
        sessions: {
          'abs-paged': ExamSessionInfo(
            examId: 'abs-paged',
            code: 'SECJ3033',
            courseName: 'Mobile App',
            building: 'N28A',
            hall: 'Exam Hall A',
            sections: const ['01'],
            invigilators: const ['inv-1'],
            noOfAttendees: 0,
            startTime: now,
            endTime: now.add(const Duration(hours: 2)),
            venue: const Venue(hall: 'Exam Hall A', building: 'N28A', row: 6, column: 5, aisle: 2),
          ),
        },
        students: students,
        enrollments: enrollments,
      );
      await tester.pumpWidget(
        _wrap(
          const ContactAbsenteesPage(examId: 'abs-paged'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(absRepo)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Absentees'), findsOneWidget);
      expect(find.text('25 Absent'), findsNothing);
      expect(find.text('Student 00'), findsOneWidget);
      expect(find.text('Student 24'), findsNothing);

      // 4. ImportExamPreviewPage: 25 records -> initial 20
      final imports = List<ImportedExamRecord>.generate(
        25,
        (i) => ImportedExamRecord(
          courseCode: 'SECR${1000 + i}',
          courseName: 'Imported Course $i',
          building: 'N28A',
          hall: 'DK 1',
          startAt: now.add(Duration(days: i + 1)),
          endAt: now.add(Duration(days: i + 1, hours: 2)),
        ),
      );
      await tester.pumpWidget(
        _wrap(
          ImportExamPreviewPage(
            fileName: 'big_schedule.pdf',
            formatLabel: 'PDF',
            exams: imports,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Imported Course 0'), findsOneWidget);
      expect(find.text('Imported Course 24'), findsNothing);
    });
  });
}
