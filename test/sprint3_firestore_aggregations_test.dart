import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/model/enrollment_verification_service.dart';
import 'package:seattap/features/current_exam/viewmodel/attendance_viewmodel.dart';
import 'package:seattap/features/exams/model/exam.dart';

class _CountingEnrollmentDataSource
    implements EnrollmentLookupDataSource, EnrollmentCountDataSource {
  int countCalls = 0;
  int listFetchCalls = 0;

  @override
  Future<bool> hasEnrollmentForAnyCourse({
    required String matricId,
    required List<String> courseCodes,
  }) async {
    countCalls++;
    return matricId == '2210118' && courseCodes.contains('SECJ3033');
  }

  @override
  Future<List<String>> fetchCourseCodesByMatricId(String matricId) async {
    listFetchCalls++;
    return const [];
  }

  @override
  Future<String?> fetchSectionForMatricAndCourse({
    required String matricId,
    required String courseCode,
  }) async =>
      '01';

  @override
  Future<List<String>> fetchExamSections({
    required String examId,
    required String courseCode,
  }) async =>
      const ['01', '02'];
}

void main() {
  group('Firestore Aggregation Queries', () {
    test('EnrollmentVerificationService Stage 1 uses server-side count() when supported', () async {
      final source = _CountingEnrollmentDataSource();
      final verifier = EnrollmentVerificationService(source);

      final result = await verifier.verify(
        rawMatricId: '2210118',
        examId: 'exam-1',
        currentExamCourseCode: 'SECJ3033',
      );

      expect(result, isA<EnrollmentVerificationPassed>());
      expect(source.countCalls, 1);
      expect(source.listFetchCalls, 0);
    });

    test('InMemoryCurrentExamRepository.fetchAttendanceAggregations computes overall & per-section counts', () async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final session = await repo.watchSession('exam-1').first;
      expect(session, isNotNull);

      final counts = await repo.fetchAttendanceAggregations(session!);
      expect(counts.overallPresent, 18);
      expect(counts.overallEnrolled, 24);
      expect(counts.overallAbsent, 6);
      expect(counts.presentBySection['01'], 7);
      expect(counts.enrolledBySection['01'], 8);
      expect(counts.presentBySection['02'], 6);
      expect(counts.enrolledBySection['02'], 8);
      expect(counts.presentBySection['03'], 5);
      expect(counts.enrolledBySection['03'], 8);
    });

    test('attendanceCountsSummaryProvider exposes aggregated counts without fetching student roster', () async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final container = ProviderContainer(
        overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      // Keep the provider subscribed while futures settle
      final sub = container.listen(attendanceCountsSummaryProvider('exam-1'), (_, _) {});
      addTearDown(sub.close);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      final summaryAsync = container.read(attendanceCountsSummaryProvider('exam-1'));
      final summary = summaryAsync.value;
      expect(summary, isNotNull);
      expect(summary!.overallPresent, 18);
      expect(summary.overallEnrolled, 24);
      expect(summary.overallAbsent, 6);
      expect(summary.sections.length, 3);
      expect(summary.sections.first.present, 7);
      expect(summary.sections.first.total, 8);
    });

    test('Exam.uniqueInvigilatorCount remains accurate for cross-exam distinct array union', () {
      final now = DateTime(2026, 12, 26, 9, 0);
      final exams = [
        Exam(
          id: 'e1',
          courseCode: 'SECJ3033',
          courseName: 'MAP',
          venue: 'N28A',
          startAt: now,
          endAt: now.add(const Duration(hours: 2)),
          totalSeats: 24,
          checkedIn: 10,
          invigilatorIds: const ['u1', 'u2'],
        ),
        Exam(
          id: 'e2',
          courseCode: 'SECR2043',
          courseName: 'OS',
          venue: 'DK 1',
          startAt: now,
          endAt: now.add(const Duration(hours: 2)),
          totalSeats: 64,
          checkedIn: 5,
          invigilatorIds: const ['u2', 'u3'],
        ),
      ];
      expect(Exam.uniqueInvigilatorCount(exams), 3);
    });
  });
}
