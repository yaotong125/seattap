import 'sprint2_models.dart';

enum VerificationStage {
  stage1CourseEnrollment,
  stage2SectionAssignment,
}

sealed class EnrollmentVerificationResult {
  const EnrollmentVerificationResult();
}

/// Both Stage 1 (course code match) and Stage 2 (exam section match) succeeded.
class EnrollmentVerificationPassed extends EnrollmentVerificationResult {
  const EnrollmentVerificationPassed({
    required this.matricId,
    required this.courseCode,
    required this.section,
  });

  final String matricId;
  final String courseCode;
  final String section;
}

/// Either Stage 1 or Stage 2 failed; triggers the `Info Mismatched` error screen.
class EnrollmentVerificationFailed extends EnrollmentVerificationResult {
  const EnrollmentVerificationFailed({
    required this.stage,
    required this.matricId,
    required this.examCourseCode,
    required this.message,
    this.studentSection,
  });

  final VerificationStage stage;
  final String matricId;
  final String examCourseCode;
  final String message;
  final String? studentSection;
}

/// Data source interface decoupling the two-stage verification algorithm from Firestore.
abstract class EnrollmentLookupDataSource {
  /// Stage 1 lookup: Retrieve all course codes linked to [matricId].
  Future<List<String>> fetchCourseCodesByMatricId(String matricId);

  /// Stage 2 lookup (a): Retrieve the section number using [matricId] and [courseCode].
  Future<String?> fetchSectionForMatricAndCourse({
    required String matricId,
    required String courseCode,
  });

  /// Stage 2 lookup (b): Retrieve all sections linked to the current exam.
  Future<List<String>> fetchExamSections({
    required String examId,
    required String courseCode,
  });
}

/// Optional fast-path interface backed by Firestore server-side `count()` aggregation.
abstract class EnrollmentCountDataSource {
  Future<bool> hasEnrollmentForAnyCourse({
    required String matricId,
    required List<String> courseCodes,
  });
}

/// Implements the two-stage check-in enrollment verification specification
/// with cross-listed course (`examCourseCodes`) and `ALL`-section support.
class EnrollmentVerificationService {
  const EnrollmentVerificationService(this._dataSource);

  final EnrollmentLookupDataSource _dataSource;

  Future<EnrollmentVerificationResult> verify({
    required String rawMatricId,
    required String examId,
    required String currentExamCourseCode,
    List<String> examCourseCodes = const [],
    String examVenueLabel = '',
  }) async {
    final matricId = rawMatricId.trim().toUpperCase();
    final primaryCode = currentExamCourseCode.trim().toUpperCase();
    final candidateCodes = <String>{
      if (primaryCode.isNotEmpty) primaryCode,
      for (final c in examCourseCodes)
        if (c.trim().isNotEmpty) c.trim().toUpperCase(),
    }.toList();
    final venueSuffix = examVenueLabel.trim().isEmpty ? '' : ' for ${examVenueLabel.trim()}';

    if (matricId.isEmpty) {
      return EnrollmentVerificationFailed(
        stage: VerificationStage.stage1CourseEnrollment,
        matricId: matricId,
        examCourseCode: primaryCode,
        message: 'No valid Matric ID was detected from the card.',
      );
    }

    // Stage 1: verify course enrollment (use server-side count() when supported).
    final String? matchedCode;
    final ds = _dataSource;
    if (ds is EnrollmentCountDataSource && candidateCodes.length == 1) {
      final countSource = ds as EnrollmentCountDataSource;
      final hasMatch = await countSource.hasEnrollmentForAnyCourse(
        matricId: matricId,
        courseCodes: candidateCodes,
      );
      matchedCode = hasMatch ? candidateCodes.first : null;
    } else {
      final linkedCourseCodes = await _dataSource.fetchCourseCodesByMatricId(matricId);
      final normalizedCourses = linkedCourseCodes.map((c) => c.trim().toUpperCase()).toSet();
      String? found;
      for (final c in candidateCodes) {
        if (normalizedCourses.contains(c)) {
          found = c;
          break;
        }
      }
      matchedCode = found;
    }

    if (matchedCode == null) {
      final codesLabel = candidateCodes.join(' / ');
      return EnrollmentVerificationFailed(
        stage: VerificationStage.stage1CourseEnrollment,
        matricId: matricId,
        examCourseCode: primaryCode,
        message: 'Student ($matricId) is not enrolled in $codesLabel.',
      );
    }

    // Stage 2: verify the student's section belongs to this exam session.
    final rawStudentSection = await _dataSource.fetchSectionForMatricAndCourse(
      matricId: matricId,
      courseCode: matchedCode,
    );
    final studentSection = normalizeSectionCode(rawStudentSection);

    final rawExamSections = await _dataSource.fetchExamSections(
      examId: examId,
      courseCode: matchedCode,
    );
    final examSections = rawExamSections
        .map(normalizeSectionCode)
        .where((s) => s.isNotEmpty)
        .toSet();

    final acceptsAllSections = examSections.isEmpty || examSections.contains('ALL');
    if (!acceptsAllSections &&
        (studentSection.isEmpty || !examSections.contains(studentSection))) {
      final sectionDetail = studentSection.isEmpty
          ? 'an unassigned section'
          : formatSectionLabel(studentSection);
      return EnrollmentVerificationFailed(
        stage: VerificationStage.stage2SectionAssignment,
        matricId: matricId,
        examCourseCode: matchedCode,
        studentSection: studentSection.isEmpty ? null : studentSection,
        message:
            'Student ($matricId) is enrolled in $matchedCode ($sectionDetail), '
            'which is not assigned to this exam session$venueSuffix.',
      );
    }

    return EnrollmentVerificationPassed(
      matricId: matricId,
      courseCode: matchedCode,
      section: studentSection,
    );
  }
}
