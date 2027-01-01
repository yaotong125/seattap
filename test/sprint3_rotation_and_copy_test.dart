import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/in_app_messaging_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/model/scan_outcome_data.dart';
import 'package:seattap/features/current_exam/view/allocate_seats_page.dart';
import 'package:seattap/features/current_exam/view/current_exam_page.dart';
import 'package:seattap/features/current_exam/view/ticket_info_page.dart';
import 'package:seattap/features/exams/model/exam_import_validator.dart';
import 'package:seattap/features/exams/view/import_exam_preview_page.dart';
import 'package:seattap/features/exams/view/import_exam_success_page.dart';
import 'package:seattap/features/onboarding/view/onboarding_page.dart';
import 'package:seattap/features/onboarding/view/welcome_page.dart';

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
  group('Landscape Rotation & Compressed Keyboard Viewport Safety', () {
    testWidgets(
      'CurrentExamPage and AllocateSeatsPage show read-only seat map only (no top/bottom bars) in landscape',
      (tester) async {
        final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');

        tester.view.physicalSize = const Size(844, 390);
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
        expect(tester.takeException(), isNull);
        expect(find.byType(AppBar), findsNothing);
        expect(find.byKey(const ValueKey('current-exam-search-field')), findsNothing);
        expect(find.byKey(const ValueKey('nav-scan-fab')), findsNothing);
        expect(find.byKey(const ValueKey('current-exam-landscape-map')), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);

        // Seat taps are ignored in read-only landscape viewing mode.
        await tester.tap(find.byKey(const ValueKey('seat-B2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('sheet-verify-btn')), findsNothing);

        await tester.pumpWidget(
          _wrap(
            const AllocateSeatsPage(examId: 'exam-1'),
            overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AppBar), findsNothing);
        expect(find.byKey(const ValueKey('allocate-assign-btn')), findsNothing);
        expect(find.byKey(const ValueKey('allocate-hint-banner')), findsNothing);
        expect(find.byKey(const ValueKey('allocate-seats-landscape-map')), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);

        // Seat taps are ignored in read-only landscape viewing mode.
        await tester.tap(find.byKey(const ValueKey('seat-B4')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('allocate-student-sheet')), findsNothing);
      },
    );

    testWidgets('StatusView, WelcomePage, OnboardingPage, and TicketInfoPage render cleanly in landscape',
        (tester) async {
      tester.view.physicalSize = const Size(932, 430);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        _wrap(
          const ImportExamSuccessPage(
            importedCount: 1,
            fileName: 'schedule.pdf',
            formatLabel: 'PDF',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(_wrap(const WelcomePage()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(_wrap(const OnboardingPage()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final now = DateTime.now();
      await tester.pumpWidget(
        _wrap(
          TicketInfoPage(
            ticket: TicketInfoArgs(
              examId: 'exam-1',
              courseCode: 'SECJ3033',
              studentName: 'Aina Sofea',
              matricId: '2210482',
              section: '01',
              seatCode: 'B2',
              venueDisplay: 'N28A · Exam Hall A',
              startTime: now,
              endTime: now.add(const Duration(hours: 2)),
            ),
          ),
          overrides: [
            currentExamRepositoryProvider.overrideWithValue(
              InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Singular & Plural Grammar Fixes', () {
    testWidgets('ImportExamSuccessPage uses has/have accurately', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ImportExamSuccessPage(
            importedCount: 1,
            fileName: 'single.csv',
            formatLabel: 'CSV',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('1 exam has been added to the examination schedule.'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _wrap(
          const ImportExamSuccessPage(
            importedCount: 3,
            fileName: 'multi.pdf',
            formatLabel: 'PDF',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('3 exams have been added to the examination schedule.'),
        findsOneWidget,
      );
    });

    testWidgets('ImportExamPreviewPage uses invigilator / invigilators accurately', (tester) async {
      final now = DateTime(2027, 1, 31, 9, 0);
      await tester.pumpWidget(
        _wrap(
          ImportExamPreviewPage(
            fileName: 'utm.pdf',
            formatLabel: 'PDF',
            exams: [
              ImportedExamRecord(
                courseCode: 'SECB3103',
                courseName: 'Bioinformatics II',
                building: 'N24',
                hall: 'DK 8',
                startAt: now,
                endAt: now.add(const Duration(hours: 3)),
                invigilatorIds: const ['Ts. Dr. Chan Weng Howe'],
              ),
              ImportedExamRecord(
                courseCode: 'SECJ2013',
                courseName: 'Data Structure and Algorithm',
                building: 'N24',
                hall: 'BK 1-6',
                startAt: now,
                endAt: now.add(const Duration(hours: 3)),
                invigilatorIds: const ['Dr. Pang Yee Yong', 'Dr. Zuraini binti Ali Shah'],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 invigilator'), findsOneWidget);
      expect(find.text('2 invigilators'), findsOneWidget);
      expect(find.textContaining('invigilator(s)'), findsNothing);
    });
  });
}
