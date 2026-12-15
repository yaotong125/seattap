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

/// Implements the exact two-stage check-in enrollment verification specification:
///
/// **Stage 1**
/// 1. Obtain a matric ID from an NFC tag (or manual entry).
/// 2. Retrieve all course codes linked to the matric ID.
/// 3. Check whether the current exam course code is among the retrieved course codes.
/// 4. If found, pass verification and proceed to Stage 2; otherwise fail verification.
///
/// **Stage 2**
/// 1. Retrieve the section number using the matric ID and the current exam course code.
/// 2. Retrieve all sections linked to the current exam course code.
/// 3. Check whether the section number is among the retrieved sections.
/// 4. If found, pass verification; otherwise fail verification.
class EnrollmentVerificationService {
  const EnrollmentVerificationService(this._dataSource);

  final EnrollmentLookupDataSource _dataSource;

  Future<EnrollmentVerificationResult> verify({
    required String rawMatricId,
    required String examId,
    required String currentExamCourseCode,
    String examVenueLabel = '',
  }) async {
    final matricId = rawMatricId.trim().toUpperCase();
    final targetCode = currentExamCourseCode.trim().toUpperCase();
    final venueSuffix = examVenueLabel.trim().isEmpty ? '' : ' for ${examVenueLabel.trim()}';

    if (matricId.isEmpty) {
      return EnrollmentVerificationFailed(
        stage: VerificationStage.stage1CourseEnrollment,
        matricId: matricId,
        examCourseCode: targetCode,
        message: 'No valid Matric ID was detected from the card.',
      );
    }

    // -------------------------------------------------------------------------
    // STAGE 1: Verify course enrollment for the scanned Matric ID
    // -------------------------------------------------------------------------
    final linkedCourseCodes = await _dataSource.fetchCourseCodesByMatricId(matricId);
    final normalizedCourses = linkedCourseCodes.map((c) => c.trim().toUpperCase()).toSet();

    if (!normalizedCourses.contains(targetCode)) {
      return EnrollmentVerificationFailed(
        stage: VerificationStage.stage1CourseEnrollment,
        matricId: matricId,
        examCourseCode: targetCode,
        message: 'Student ($matricId) is not enrolled in $targetCode.',
      );
    }

    // -------------------------------------------------------------------------
    // STAGE 2: Verify student's section against the current exam's sections
    // -------------------------------------------------------------------------
    final rawStudentSection = await _dataSource.fetchSectionForMatricAndCourse(
      matricId: matricId,
      courseCode: targetCode,
    );
    final studentSection = normalizeSectionCode(rawStudentSection);

    final rawExamSections = await _dataSource.fetchExamSections(
      examId: examId,
      courseCode: targetCode,
    );
    final examSections = rawExamSections
        .map(normalizeSectionCode)
        .where((s) => s.isNotEmpty)
        .toSet();

    if (studentSection.isEmpty || !examSections.contains(studentSection)) {
      final sectionDetail = studentSection.isEmpty
          ? 'an unassigned section'
          : formatSectionLabel(studentSection);
      return EnrollmentVerificationFailed(
        stage: VerificationStage.stage2SectionAssignment,
        matricId: matricId,
        examCourseCode: targetCode,
        studentSection: studentSection.isEmpty ? null : studentSection,
        message:
            'Student ($matricId) is enrolled in $targetCode ($sectionDetail), '
            'which is not assigned to this exam session$venueSuffix.',
      );
    }

    return EnrollmentVerificationPassed(
      matricId: matricId,
      courseCode: targetCode,
      section: studentSection,
    );
  }
}
