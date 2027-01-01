import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/theme/app_colors.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/core/widgets/common_widgets.dart';
import 'package:seattap/core/widgets/radial_charts.dart';
import 'package:seattap/features/auth/model/app_user.dart';
import 'package:seattap/features/auth/model/user_repository.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/model/sprint2_models.dart';
import 'package:seattap/features/current_exam/view/attendance_page.dart';
import 'package:seattap/features/current_exam/view/contact_absentees_page.dart';
import 'package:seattap/features/exams/model/exam.dart';
import 'package:seattap/features/exams/model/exam_repository.dart';
import 'package:seattap/features/exams/view/exams_list_page.dart';
import 'package:seattap/features/exams/view/widgets/exam_widgets.dart';
import 'package:seattap/features/exams/viewmodel/exams_list_viewmodel.dart';

Widget _wrap({
  required Widget child,
  List<dynamic> overrides = const [],
}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: AppTheme.light(),
      home: child,
    ),
  );
}

void main() {
  group('Traffic-light progress color system', () {
    test('maps <50% red, 50-79% yellow, >=80% green using Coral Stay tokens', () {
      expect(TrafficLightProgress.colorForRatio(0.0), AppColors.error);
      expect(TrafficLightProgress.colorForRatio(0.49), AppColors.error);
      expect(TrafficLightProgress.colorForRatio(0.50), AppColors.warning);
      expect(TrafficLightProgress.colorForRatio(0.79), AppColors.warning);
      expect(TrafficLightProgress.colorForRatio(0.80), AppColors.success);
      expect(TrafficLightProgress.colorForRatio(1.0), AppColors.success);

      expect(
        TrafficLightProgress.badgeToneForRatio(0.0, neutralWhenZero: true),
        BadgeTone.neutral,
      );
      expect(TrafficLightProgress.badgeToneForRatio(0.30), BadgeTone.error);
      expect(TrafficLightProgress.badgeToneForRatio(0.65), BadgeTone.warning);
      expect(TrafficLightProgress.badgeToneForRatio(0.85), BadgeTone.success);
    });

    testWidgets('SeatProgress uses traffic-light color on LinearProgressIndicator',
        (tester) async {
      final now = DateTime.now();
      final low = Exam(
        id: 'e-low',
        courseCode: 'SECJ1001',
        courseName: 'Low',
        venue: 'DK 1',
        startAt: now,
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 10,
        checkedIn: 3,
        invigilatorIds: const ['u1'],
      );
      final mid = Exam(
        id: 'e-mid',
        courseCode: 'SECJ1002',
        courseName: 'Mid',
        venue: 'DK 1',
        startAt: now,
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 10,
        checkedIn: 6,
        invigilatorIds: const ['u1'],
      );
      final high = Exam(
        id: 'e-high',
        courseCode: 'SECJ1003',
        courseName: 'High',
        venue: 'DK 1',
        startAt: now,
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 10,
        checkedIn: 9,
        invigilatorIds: const ['u1'],
      );

      await tester.pumpWidget(
        _wrap(
          child: Scaffold(
            body: Column(
              children: [
                SeatProgress(exam: low),
                SeatProgress(exam: mid),
                SeatProgress(exam: high),
              ],
            ),
          ),
        ),
      );

      final indicators =
          tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).toList();
      expect(indicators[0].color, AppColors.error);
      expect(indicators[1].color, AppColors.warning);
      expect(indicators[2].color, AppColors.success);
    });
  });

  group('UI polish: Attendance, Absentees, and Home cards', () {
    testWidgets(
      'AttendancePage moves % badge inside Overall Attendance card, removes Present figure, and uses single-line title',
      (tester) async {
        final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-att');
        await tester.pumpWidget(
          _wrap(
            child: const AttendancePage(examId: 'exam-att'),
            overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
          ),
        );
        await tester.pumpAndSettle();

        // Single-line AppBar title without subtitle or AppBar actions badge.
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(appBar.actions ?? const [], isEmpty);
        expect(find.text('Attendance'), findsOneWidget);

        // Overall card contains the 75% StatusBadge and no redundant Present mini-metric.
        expect(find.text('OVERALL ATTENDANCE'), findsOneWidget);
        expect(find.widgetWithText(StatusBadge, '75%'), findsOneWidget);
        expect(find.text('Present'), findsNothing);
        expect(find.text('Absent'), findsOneWidget);
        expect(find.text('Enrolled'), findsOneWidget);

        // Seeded demo is 18/24 (75%) -> warning amber bar color.
        final overallChart = tester.widget<RadialChartShape>(find.byType(RadialChartShape));
        expect(overallChart.barColor, AppColors.warning);
      },
    );

    testWidgets(
      'ContactAbsenteesPage uses simplified Absentees title and removes Absent count badge from AppBar',
      (tester) async {
        final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-abs');
        await tester.pumpWidget(
          _wrap(
            child: const ContactAbsenteesPage(examId: 'exam-abs'),
            overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Absentees'), findsOneWidget);
        expect(find.text('Contact Absentees'), findsNothing);
        expect(find.text('6 Absent'), findsNothing);
        expect(find.byType(StatusBadge), findsNothing);
      },
    );

    testWidgets('OngoingExamCard removes the Current pill label', (tester) async {
      final now = DateTime.now();
      final exam = Exam(
        id: 'e1',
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
        _wrap(child: Scaffold(body: OngoingExamCard(exam: exam))),
      );

      expect(find.text('Current'), findsNothing);
      expect(find.text('SECJ3033'), findsOneWidget);
      expect(find.text('Mobile Application Programming'), findsOneWidget);
    });
  });

  group('ALL-section wildcard & cross-listed courseCodes preservation', () {
    test('InMemoryCurrentExamRepository includes ALL-section enrollments in roster and counts',
        () async {
      final now = DateTime.now();
      final repo = InMemoryCurrentExamRepository(
        sessions: {
          'all-sec': ExamSessionInfo(
            examId: 'all-sec',
            code: 'SECI2143',
            courseCodes: const ['SECI2143', 'SECI1143'],
            courseName: 'Probability & Statistics',
            building: 'N28A',
            hall: 'DK 1',
            sections: const ['ALL'],
            invigilators: const ['u1'],
            noOfAttendees: 0,
            startTime: now,
            endTime: now.add(const Duration(hours: 2)),
            venue: const Venue(hall: 'DK 1', building: 'N28A', row: 4, column: 4, aisle: 2),
          ),
        },
        students: const {
          'A1': Student(matricId: 'A1', name: 'Ali', phoneNo: '+60111111111'),
          'A2': Student(matricId: 'A2', name: 'Bala', phoneNo: '+60222222222'),
        },
        enrollments: const [
          Enrollment(matricId: 'A1', code: 'SECI2143', section: '01'),
          Enrollment(matricId: 'A2', code: 'SECI1143', section: '02'),
        ],
      );

      final session = await repo.watchSession('all-sec').first;
      expect(session!.courseCodes, containsAll(['SECI2143', 'SECI1143']));

      final roster = await repo.fetchEnrolledRoster(session);
      expect(roster.length, 2);

      final counts = await repo.fetchAttendanceAggregations(session);
      expect(counts.overallEnrolled, 2);
      expect(counts.overallAbsent, 2);
    });
  });

  group('Exams search bar & top-sheet filter drawer', () {
    testWidgets(
      'ExamsListPage filters by search text and top-sheet Status/Venue/Sort drawer with Reset and Apply',
      (tester) async {
        final now = DateTime.now();
        final exams = [
          Exam(
            id: 'ex-1',
            courseCode: 'SECJ3033',
            courseName: 'Mobile Application Programming',
            venue: 'N28A · Exam Hall A',
            building: 'N28A',
            hall: 'Exam Hall A',
            sections: const ['01'],
            startAt: now.subtract(const Duration(minutes: 20)),
            endAt: now.add(const Duration(hours: 2)),
            totalSeats: 24,
            checkedIn: 10,
            invigilatorIds: const ['u-eo'],
          ),
          Exam(
            id: 'ex-2',
            courseCode: 'SECR2043',
            courseName: 'Operating Systems',
            venue: 'N28A · DK 1',
            building: 'N28A',
            hall: 'DK 1',
            sections: const ['02'],
            startAt: now.add(const Duration(days: 1, hours: 1)),
            endAt: now.add(const Duration(days: 1, hours: 3)),
            totalSeats: 64,
            checkedIn: 0,
            invigilatorIds: const ['u-eo'],
          ),
        ];

        const officer = AppUser(
          uid: 'u-eo',
          email: 'eo@graduate.utm.my',
          role: UserRole.examOfficer,
          displayName: 'Officer',
        );

        await tester.pumpWidget(
          _wrap(
            child: const ExamsListPage(),
            overrides: [
              currentUserProvider.overrideWithValue(officer),
              visibleExamsProvider.overrideWith((_) => Stream.value(exams)),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Exams'), findsOneWidget);
        expect(find.text('Mobile Application Programming'), findsOneWidget);
        expect(find.text('Operating Systems'), findsOneWidget);

        // Search filters down to Operating Systems
        await tester.enterText(find.byKey(const ValueKey('exams-search-field')), 'DK 1');
        await tester.pumpAndSettle();
        expect(find.text('Operating Systems'), findsOneWidget);
        expect(find.text('Mobile Application Programming'), findsNothing);

        // Clear search
        await tester.tap(find.byKey(const ValueKey('exams-search-clear')));
        await tester.pumpAndSettle();
        expect(find.text('Mobile Application Programming'), findsOneWidget);

        // Open top-sheet filter drawer and choose Status: Current + Apply (1)
        await tester.tap(find.byKey(const ValueKey('exams-filter-btn')));
        await tester.pumpAndSettle();
        expect(find.text('Filter Exams'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('filter-status-ongoing')));
        await tester.pumpAndSettle();
        expect(find.text('Apply (1)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('exams-filter-apply-btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('exams-filter-count-badge')), findsOneWidget);
        expect(find.text('Mobile Application Programming'), findsOneWidget);
        expect(find.text('Operating Systems'), findsNothing);

        // Re-open drawer, filter by conflicting venue -> 0 matches -> Reset -> Apply (2)
        await tester.tap(find.byKey(const ValueKey('exams-filter-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('filter-venue-DK 1')));
        await tester.pumpAndSettle();
        expect(find.text('Apply (0)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('exams-filter-reset-btn')));
        await tester.pumpAndSettle();
        expect(find.text('Apply (2)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('exams-filter-apply-btn')));
        await tester.pumpAndSettle();
        expect(find.text('Mobile Application Programming'), findsOneWidget);
        expect(find.text('Operating Systems'), findsOneWidget);
      },
    );

    test('filterAndSortExams supports courseCodeAsc sorting and custom date filter', () {
      final now = DateTime(2026, 12, 30, 10, 0);
      final eB = Exam(
        id: 'b',
        courseCode: 'SECR2043',
        courseName: 'OS',
        venue: 'DK 1',
        startAt: now,
        endAt: now.add(const Duration(hours: 2)),
        totalSeats: 20,
        checkedIn: 0,
        invigilatorIds: const [],
      );
      final eA = Exam(
        id: 'a',
        courseCode: 'SCSD1513',
        courseName: 'TIS',
        venue: 'DK 2',
        startAt: now.add(const Duration(days: 2)),
        endAt: now.add(const Duration(days: 2, hours: 2)),
        totalSeats: 20,
        checkedIn: 0,
        invigilatorIds: const [],
      );

      final sorted = ExamsListViewModel.filterAndSortExams(
        exams: [eB, eA],
        now: now,
        searchQuery: '',
        filter: const ExamsFilterCriteria(sortOrder: ExamSortOrder.courseCodeAsc),
      );
      expect(sorted.map((e) => e.courseCode).toList(), ['SCSD1513', 'SECR2043']);

      final byDate = ExamsListViewModel.filterAndSortExams(
        exams: [eB, eA],
        now: now,
        searchQuery: '',
        filter: ExamsFilterCriteria(
          datePreset: ExamFilterDatePreset.custom,
          customDate: now.add(const Duration(days: 2)),
        ),
      );
      expect(byDate.map((e) => e.courseCode).toList(), ['SCSD1513']);
    });
  });
}
