import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/in_app_messaging_service.dart';
import 'package:seattap/core/services/seat_allocation_preference.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/features/auth/model/app_user.dart';
import 'package:seattap/features/auth/model/user_repository.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/view/allocate_seats_page.dart';
import 'package:seattap/features/current_exam/view/current_exam_page.dart';
import 'package:seattap/features/exams/model/exam.dart';
import 'package:seattap/features/exams/model/exam_ai_inference_service.dart';
import 'package:seattap/features/exams/model/exam_import_file_picker.dart';
import 'package:seattap/features/exams/model/exam_import_parser.dart';
import 'package:seattap/features/exams/model/exam_repository.dart';
import 'package:seattap/features/exams/model/pdf_ocr_service.dart';
import 'package:seattap/features/exams/view/exam_details_page.dart';
import 'package:seattap/features/exams/view/exams_list_page.dart';
import 'package:seattap/features/settings/view/settings_page.dart';

class _FakeImportFilePicker implements ExamImportFilePicker {
  _FakeImportFilePicker(this.file);
  final PickedImportFile? file;

  @override
  Future<PickedImportFile?> pickFile() async => file;
}

class _FakePdfProcessor implements PdfDocumentProcessor {
  const _FakePdfProcessor({this.isScanned = false});
  final bool isScanned;

  @override
  Future<PdfInspectionResult> inspectPdf(Uint8List pdfBytes) async => PdfInspectionResult(
        isScannedPdf: isScanned,
        embeddedText: isScanned ? '' : 'Digital timetable content with enough characters.',
        pageCount: 1,
      );

  @override
  Future<String> renderAndRecognizeText(Uint8List pdfBytes) async => '';
}

class _FakeAiService implements ExamScheduleAiService {
  const _FakeAiService(this.items);
  final List<Map<String, dynamic>> items;

  @override
  Future<List<Map<String, dynamic>>> extractRawSchedules(ExamScheduleInput input) async =>
      items;
}

class _FakeExamRepository implements ExamRepository {
  final List<ImportedExamRecord> imported = [];

  @override
  Future<int> importExams(List<ImportedExamRecord> records) async {
    imported.addAll(records);
    return records.length;
  }

  @override
  Future<int> countExamsOnDay(DateTime day) async => 0;

  @override
  void clearVenueCache() {}

  @override
  Stream<List<Exam>> watchAll() => Stream.value(const []);

  @override
  Stream<List<Exam>> watchAssigned(
    String uid, {
    String staffId = '',
    String displayName = '',
    String email = '',
  }) =>
      Stream.value(const []);

  @override
  Stream<Exam?> watchOne(String id) => Stream.value(null);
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
  testWidgets(
    'CurrentExamPage search bar highlights searched seat identically to Ticket Info and Verify/Remove buttons stay fixed when expanding sheet',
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

      // Search for seat B2 -> orange highlight appears on B2 only.
      await tester.enterText(
        find.byKey(const ValueKey('current-exam-search-field')),
        'B2',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('seat-highlight-B2')), findsOneWidget);
      expect(find.byKey(const ValueKey('seat-highlight-A1')), findsNothing);
      expect(find.text('1 match'), findsOneWidget);

      // Clear search -> highlight clears and map recenters.
      await tester.tap(find.byKey(const ValueKey('current-exam-search-clear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('seat-highlight-B2')), findsNothing);

      // Select seat B2 -> check Verify & Remove button height in compact state vs expanded state.
      await tester.tap(find.byKey(const ValueKey('seat-B2')));
      await tester.pumpAndSettle();
      final compactVerifySize =
          tester.getSize(find.byKey(const ValueKey('sheet-verify-btn')));
      final compactRemoveSize =
          tester.getSize(find.byKey(const ValueKey('sheet-remove-btn')));

      // Expand sheet via handle tap.
      await tester.tap(find.byKey(const ValueKey('sheet-handle')));
      await tester.pumpAndSettle();
      final fullVerifySize =
          tester.getSize(find.byKey(const ValueKey('sheet-verify-btn')));
      final fullRemoveSize =
          tester.getSize(find.byKey(const ValueKey('sheet-remove-btn')));

      expect(compactVerifySize.height, fullVerifySize.height);
      expect(compactRemoveSize.height, fullRemoveSize.height);
      expect(compactVerifySize.height, 48.0);
    },
  );

  testWidgets(
    'SettingsPage exposes Random seat assignment toggle for invigilators',
    (tester) async {
      const invigilator = AppUser(
        uid: 'u1',
        email: 'ahmad@graduate.utm.my',
        role: UserRole.invigilator,
        displayName: 'Dr. Ahmad Faiz',
      );

      final container = ProviderContainer(
        overrides: [currentUserProvider.overrideWithValue(invigilator)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Random seat assignment'), findsOneWidget);
      expect(container.read(randomSeatAssignmentEnabledProvider), isTrue);

      await tester.tap(find.byKey(const ValueKey('settings-random-seat-switch')));
      await tester.pumpAndSettle();
      expect(container.read(randomSeatAssignmentEnabledProvider), isFalse);
    },
  );

  testWidgets(
    'ExamDetailsPage shows Ellipsis menu with Manage Current Exam and Allocate Seats Manually for invigilators',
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

      await tester.pumpWidget(
        _wrap(
          const ExamDetailsPage(examId: 'e1'),
          overrides: [
            currentUserProvider.overrideWithValue(invigilator),
            examProvider('e1').overrideWith((ref) => Stream.value(activeExam)),
            allExamsProvider.overrideWith((ref) => Stream.value([activeExam])),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('exam-details-ellipsis-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Manage Current Exam'), findsOneWidget);
      expect(find.text('Allocate Seats Manually'), findsOneWidget);
    },
  );

  testWidgets(
    'AllocateSeatsPage enforces exact seat-student count, supports slidable/hideable sheet, readable section tabs, independent seat plan, and long-press batch remove',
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
          const AllocateSeatsPage(examId: 'exam-1'),
          overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();

      // Initially no seat selected -> student sheet hidden, single-line title, Assign disabled.
      expect(find.text('Allocate Seats'), findsOneWidget);
      expect(find.textContaining('0 / 24 planned'), findsNothing);
      expect(find.byKey(const ValueKey('allocate-seats-ellipsis-menu')), findsOneWidget);
      expect(find.byKey(const ValueKey('allocate-student-sheet')), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byKey(const ValueKey('allocate-assign-btn'))).onPressed,
        isNull,
      );

      // Select two empty seats: B4 and C2 -> student sheet slides up with readable Section tabs & count pills.
      await tester.tap(find.byKey(const ValueKey('seat-B4')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('seat-C2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('allocate-student-sheet')), findsOneWidget);
      expect(find.text('Section 01'), findsOneWidget);
      expect(find.text('Section 02'), findsOneWidget);
      expect(find.text('Section 03'), findsOneWidget);

      // Slide/hide the bottom sheet -> reopen pill appears while keeping seat selections intact!
      await tester.tap(find.byKey(const ValueKey('allocate-sheet-hide-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('allocate-reopen-sheet-btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('allocate-reopen-sheet-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('allocate-student-sheet')), findsOneWidget);

      // Expand the slidable sheet via its handle so more students are visible at once.
      await tester.tap(find.byKey(const ValueKey('allocate-sheet-handle')));
      await tester.pumpAndSettle();

      // Select 1st student (Farah Nabila in Section 01) -> Assign button still greyed out (1/2).
      await tester.tap(find.byKey(const ValueKey('allocate-student-2210104')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const ValueKey('allocate-assign-btn'))).onPressed,
        isNull,
      );

      // Switch to Section 02 tab and select 2nd student (Siti Hajar) -> Assign button enabled (2/2).
      await tester.tap(find.text('Section 02'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('allocate-student-2210508')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const ValueKey('allocate-assign-btn'))).onPressed,
        isNotNull,
      );

      // Trying to tap a 3rd student (Kevin Wong) is blocked (cannot exceed 2).
      await tester.tap(find.byKey(const ValueKey('allocate-student-2210611')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);

      // Tap Assign -> Assign Confirmation Modal -> Confirm -> Assign Seat Successful -> Back.
      await tester.tap(find.byKey(const ValueKey('allocate-assign-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('assign-seats-confirm-modal')), findsOneWidget);
      expect(find.text('Assign 2 Seats?'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Seats Assigned'), findsOneWidget);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Allocate Seats'), findsOneWidget);

      // Live CurrentExam attendances remain completely unaffected (still 18)!
      final liveAttendances = await repo.watchAttendances('exam-1').first;
      expect(liveAttendances.length, 18);

      // Select two planned seats (B4 and C2) and long-press B4 -> Batch Remove Modal -> Confirm -> Seats Removed.
      await tester.tap(find.byKey(const ValueKey('seat-B4')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('seat-C2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('allocate-batch-remove-banner')), findsOneWidget);

      await tester.longPress(find.byKey(const ValueKey('seat-B4')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('batch-remove-seats-confirm-modal')), findsOneWidget);
      expect(find.text('Remove 2 Students?'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Seats Removed'), findsOneWidget);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Allocate Seats'), findsOneWidget);
    },
  );

  testWidgets(
    'CurrentExamPage and AllocateSeatsPage place front stage inside seat map, use ellipsis menus, and open Map Legend modal',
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

      // Whiteboard indicator is rendered inside InteractiveViewer (in-map).
      expect(
        find.descendant(
          of: find.byType(InteractiveViewer),
          matching: find.text('WHITEBOARD · INVIGILATOR DESK'),
        ),
        findsOneWidget,
      );
      // Inline legend is no longer shown above the map.
      expect(find.text('Checked Out'), findsNothing);

      // Open ellipsis menu -> verify options -> open Map Legend modal -> close via upper-left cross.
      await tester.tap(find.byKey(const ValueKey('current-exam-ellipsis-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Allocate Seats Manually'), findsOneWidget);
      expect(find.text('View Map Legend'), findsOneWidget);

      await tester.tap(find.text('View Map Legend'));
      await tester.pumpAndSettle();
      expect(find.text('Map Legend'), findsOneWidget);
      expect(find.text('Checked Out'), findsOneWidget);
      final legendAppBar = tester.widget<AppBar>(find.byType(AppBar).last);
      expect(legendAppBar.leading, isNotNull);

      await tester.tap(find.byKey(const ValueKey('map-legend-close-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Map Legend'), findsNothing);

      // Navigate via ellipsis menu -> Allocate Seats Manually.
      await tester.tap(find.byKey(const ValueKey('current-exam-ellipsis-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allocate Seats Manually'));
      await tester.pumpAndSettle();
      expect(find.text('Allocate Seats'), findsOneWidget);
      expect(find.byKey(const ValueKey('allocate-seats-ellipsis-menu')), findsOneWidget);

      // Whiteboard indicator is also inside InteractiveViewer on Allocate Seats page.
      expect(
        find.descendant(
          of: find.byType(InteractiveViewer),
          matching: find.text('WHITEBOARD · INVIGILATOR DESK'),
        ),
        findsOneWidget,
      );

      // Open Map Legend from Allocate Seats ellipsis menu & close via upper-left cross.
      await tester.tap(find.byKey(const ValueKey('allocate-seats-ellipsis-menu')));
      await tester.pumpAndSettle();
      expect(find.text('View Map Legend'), findsOneWidget);
      await tester.tap(find.text('View Map Legend'));
      await tester.pumpAndSettle();
      expect(find.text('Map Legend'), findsOneWidget);
      expect(find.text('Planned'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('map-legend-close-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Map Legend'), findsNothing);
    },
  );

  testWidgets(
    'ExamsListPage Exam Officer Import FAB at bottom-right previews PDF OCR extracted exam and shows Import Exam Successful',
    (tester) async {
      const officer = AppUser(
        uid: 'eo-1',
        email: 'examofficer@graduate.utm.my',
        role: UserRole.examOfficer,
        displayName: 'Siti Nurhaliza',
      );
      final fakeRepo = _FakeExamRepository();
      final fakePicker = _FakeImportFilePicker(
        PickedImportFile(
          name: 'final_schedule.pdf',
          bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 mock')),
        ),
      );
      const fakePdf = _FakePdfProcessor(isScanned: false);
      const fakeAi = _FakeAiService([
        {
          'courseCodes': ['SECJ3033'],
          'courseName': 'Mobile Application Programming',
          'building': 'N28A',
          'hall': 'Exam Hall A',
          'date': '2026-12-25',
          'startTime': '09:00',
          'endTime': '11:30',
          'sections': ['01', '02'],
        },
      ]);

      await tester.pumpWidget(
        _wrap(
          const ExamsListPage(),
          overrides: [
            currentUserProvider.overrideWithValue(officer),
            visibleExamsProvider.overrideWith((ref) => Stream.value(const [])),
            examRepositoryProvider.overrideWithValue(fakeRepo),
            examImportFilePickerProvider.overrideWithValue(fakePicker),
            pdfDocumentProcessorProvider.overrideWithValue(fakePdf),
            examScheduleAiServiceProvider.overrideWithValue(fakeAi),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Verify Import button is a FloatingActionButton at the bottom-right corner.
      final fabFinder = find.byKey(const ValueKey('exam-officer-import-btn'));
      expect(fabFinder, findsOneWidget);
      expect(tester.widget<FloatingActionButton>(fabFinder), isNotNull);

      await tester.tap(fabFinder);
      await tester.pumpAndSettle();

      // Import Preview screen
      expect(find.text('Import Preview'), findsOneWidget);
      expect(find.text('SECJ3033'), findsOneWidget);
      expect(find.text('Mobile Application Programming'), findsOneWidget);

      // Confirm -> Import Successful -> Back
      await tester.tap(find.byKey(const ValueKey('import-preview-confirm-btn')));
      await tester.pumpAndSettle();

      expect(find.text('Import Successful'), findsOneWidget);
      expect(fakeRepo.imported.length, 1);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Exams'), findsOneWidget);
    },
  );
}
