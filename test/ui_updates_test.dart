import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/in_app_messaging_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/core/widgets/radial_charts.dart';
import 'package:seattap/features/auth/model/app_user.dart';
import 'package:seattap/features/auth/model/user_repository.dart';
import 'package:seattap/features/auth/view/sign_in_outcome_pages.dart';
import 'package:seattap/features/auth/view/sign_in_page.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/view/widgets/seat_map_renderer.dart';
import 'package:seattap/features/exams/model/exam.dart';
import 'package:seattap/features/exams/model/exam_repository.dart';
import 'package:seattap/features/exams/view/exam_details_page.dart';
import 'package:seattap/features/exams/view/exam_officer_dashboard_page.dart';
import 'package:seattap/features/exams/view/invigilator_home_page.dart';
import 'package:seattap/features/settings/view/change_password_page.dart';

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
  testWidgets('SignInPage uses the Google SVG icon for Sign in with Google', (tester) async {
    await tester.pumpWidget(_wrap(const SignInPage()));
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('ChangePasswordPage renders a textless progress bar', (tester) async {
    await tester.pumpWidget(_wrap(const ChangePasswordPage()));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('Step 1 of 2'), findsNothing);
    expect(find.textContaining('Step 2 of 2'), findsNothing);
  });

  testWidgets('PasswordUpdatedPage places the cross icon on the upper-left', (tester) async {
    await tester.pumpWidget(_wrap(const PasswordUpdatedPage()));
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.leading, isNotNull);
    expect(appBar.actions, isNull);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets('ResetLinkSentPage shows a cross icon in the upper-left corner', (tester) async {
    await tester.pumpWidget(_wrap(const ResetLinkSentPage(email: 'user@graduate.utm.my')));
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.leading, isNotNull);
    expect(appBar.actions, isNull);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  testWidgets(
    'OngoingExamDetailsPage delegates to live CurrentExamPage with ellipsis menu & seat map',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final demoRepo = InMemoryCurrentExamRepository.seededDemo();
      await tester.pumpWidget(
        _wrap(
          const OngoingExamDetailsPage(examId: 'mock-ongoing-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(demoRepo)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('current-exam-ellipsis-menu')), findsOneWidget);
      expect(find.text('Current'), findsNothing);
      expect(find.text('Ongoing'), findsNothing);
      expect(find.byType(SeatMapRenderer), findsOneWidget);
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Scan'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);

      final now = DateTime.now();
      final mockExam = Exam(
        id: 'mock-ongoing-1',
        courseCode: 'SECJ3033',
        courseName: 'Mobile Application Programming',
        venue: 'N28A · Exam Hall A',
        startAt: now.subtract(const Duration(minutes: 15)),
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 24,
        checkedIn: 18,
        invigilatorIds: const ['u1'],
      );

      await tester.pumpWidget(
        _wrap(
          const ExamDetailsPage(examId: 'mock-ongoing-1'),
          overrides: [
            examProvider('mock-ongoing-1').overrideWith((ref) => Stream.value(mockExam)),
            allExamsProvider.overrideWith((ref) => Stream.value([mockExam])),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Exam Details'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      expect(find.text('Ongoing'), findsNothing);
      expect(find.text('Mobile Application Programming'), findsOneWidget);
      expect(find.text('ATTENDANCE'), findsOneWidget);
      expect(find.byType(RadialChartShape), findsOneWidget);
      expect(find.text('Attendees'), findsOneWidget);
    },
  );

  testWidgets(
    'InvigilatorHomePage and ExamOfficerDashboardPage use "Current" instead of "Ongoing"',
    (tester) async {
      final now = DateTime.now();
      final activeExam = Exam(
        id: 'e1',
        courseCode: 'SECJ3033',
        courseName: 'Mobile Application Programming',
        venue: 'N28A · Exam Hall A',
        startAt: now.subtract(const Duration(minutes: 20)),
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 24,
        checkedIn: 18,
        invigilatorIds: const ['u1'],
      );
      const invigilator = AppUser(
        uid: 'u1',
        email: 'ahmad@graduate.utm.my',
        role: UserRole.invigilator,
        displayName: 'Dr. Ahmad Faiz',
      );
      const officer = AppUser(
        uid: 'u2',
        email: 'examofficer@graduate.utm.my',
        role: UserRole.examOfficer,
        displayName: 'Siti Nurhaliza',
      );

      await tester.pumpWidget(
        _wrap(
          const InvigilatorHomePage(),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            visibleExamsProvider.overrideWith((ref) => Stream.value([activeExam])),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Current exam'), findsOneWidget);
      expect(find.text('Current'), findsNothing);
      expect(find.text('Ongoing exam'), findsNothing);
      expect(find.text('Ongoing'), findsNothing);

      await tester.pumpWidget(
        _wrap(
          const ExamOfficerDashboardPage(),
          overrides: [
            currentUserProvider.overrideWithValue(officer),
            visibleExamsProvider.overrideWith((ref) => Stream.value([activeExam])),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Current'), findsWidgets);
      expect(find.text('Ongoing'), findsNothing);
    },
  );

  testWidgets('ExamDetailsPage displays assigned invigilator count for that exam',
      (tester) async {
    final start = DateTime(2026, 11, 23, 9, 0);
    final end = DateTime(2026, 11, 23, 12, 0);
    final exam1 = Exam(
      id: 'e1',
      courseCode: 'SECJ3033',
      courseName: 'Mobile Application Programming',
      venue: 'DSI',
      startAt: start,
      endAt: end,
      totalSeats: 100,
      checkedIn: 50,
      invigilatorIds: const ['u1'],
    );
    final exam2 = Exam(
      id: 'e2',
      courseCode: 'SECR2043',
      courseName: 'Operating Systems',
      venue: 'MPK 1',
      startAt: start,
      endAt: end,
      totalSeats: 80,
      checkedIn: 0,
      invigilatorIds: const ['u2', 'u3'],
    );

    await tester.pumpWidget(
      _wrap(
        const ExamDetailsPage(examId: 'e1'),
        overrides: [
          examProvider('e1').overrideWith((ref) => Stream.value(exam1)),
          allExamsProvider.overrideWith((ref) => Stream.value([exam1, exam2])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Invigilators'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });
}
