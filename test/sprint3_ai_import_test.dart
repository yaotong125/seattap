import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seattap/features/current_exam/model/enrollment_verification_service.dart';
import 'package:seattap/features/current_exam/model/sprint2_models.dart';
import 'package:seattap/features/exams/model/exam.dart';
import 'package:seattap/features/exams/model/exam_ai_inference_service.dart';
import 'package:seattap/features/exams/model/exam_import_file_picker.dart';
import 'package:seattap/features/exams/model/exam_import_parser.dart';
import 'package:seattap/features/exams/model/pdf_ocr_service.dart';

class _RecordingPdfProcessor implements PdfDocumentProcessor {
  _RecordingPdfProcessor({required this.isScanned, this.ocrText = ''});

  final bool isScanned;
  final String ocrText;
  int inspectCalls = 0;
  int ocrCalls = 0;

  @override
  Future<PdfInspectionResult> inspectPdf(Uint8List pdfBytes) async {
    inspectCalls++;
    return PdfInspectionResult(
      isScannedPdf: isScanned,
      embeddedText: isScanned ? '' : 'FACULTY OF COMPUTING FINAL EXAMINATION TIMETABLE',
      pageCount: 1,
    );
  }

  @override
  Future<String> renderAndRecognizeText(Uint8List pdfBytes) async {
    ocrCalls++;
    return ocrText;
  }
}

class _RecordingAiService implements ExamScheduleAiService {
  _RecordingAiService(this.response);

  final List<Map<String, dynamic>> response;
  ExamScheduleInput? lastInput;

  @override
  Future<List<Map<String, dynamic>>> extractRawSchedules(
    ExamScheduleInput input,
  ) async {
    lastInput = input;
    return response;
  }
}

class _ThrowingAiService implements ExamScheduleAiService {
  _ThrowingAiService(this.error);
  final Object error;

  @override
  Future<List<Map<String, dynamic>>> extractRawSchedules(
    ExamScheduleInput input,
  ) async {
    throw error;
  }
}

class _FakeEnrollmentSource implements EnrollmentLookupDataSource {
  _FakeEnrollmentSource({
    required this.enrollments,
    required this.examSections,
  });

  final List<Enrollment> enrollments;
  final List<String> examSections;

  @override
  Future<List<String>> fetchCourseCodesByMatricId(String matricId) async =>
      enrollments
          .where((e) => e.matricId == matricId)
          .map((e) => e.code)
          .toList();

  @override
  Future<String?> fetchSectionForMatricAndCourse({
    required String matricId,
    required String courseCode,
  }) async {
    for (final e in enrollments) {
      if (e.matricId == matricId && e.code == courseCode) return e.section;
    }
    return null;
  }

  @override
  Future<List<String>> fetchExamSections({
    required String examId,
    required String courseCode,
  }) async =>
      examSections;
}

Uint8List _buildSampleXlsxBytes() {
  final wb = Excel.createExcel();
  final sheet = wb[wb.getDefaultSheet() ?? 'Sheet1'];
  sheet.appendRow([
    TextCellValue('DATE'),
    TextCellValue('TIME'),
    TextCellValue('COURSE'),
    TextCellValue('SECTION'),
    TextCellValue('TOTAL STUDENT'),
    TextCellValue('VENUE'),
  ]);
  sheet.appendRow([
    TextCellValue('SUNDAY 31 JANUARY 2027'),
    TextCellValue('9:00 AM'),
    TextCellValue('SCSE2103 Data Structure and Algorithm'),
    TextCellValue('ALL'),
    IntCellValue(152),
    TextCellValue('KTHO (Kolej Tun Hussein Onn) Block L01'),
  ]);
  return Uint8List.fromList(wb.encode()!);
}

void main() {
  group('Exam Import — Reject JSON & Exact Workflow Routing', () {
    test('rejects JSON files with ExamImportUnsupportedFormat', () async {
      final pdf = _RecordingPdfProcessor(isScanned: false);
      final ai = _RecordingAiService(const []);
      final res = await ExamImportParser.parseFile(
        fileName: 'schedule.json',
        bytes: Uint8List.fromList(utf8.encode('[{"code":"SECJ3033"}]')),
        pdfProcessor: pdf,
        aiService: ai,
      );

      expect(res, isA<ExamImportUnsupportedFormat>());
      expect(
        (res as ExamImportUnsupportedFormat).message.toLowerCase(),
        contains('json'),
      );
      expect(ai.lastInput, isNull);
      expect(pdf.inspectCalls, 0);
      expect(pdf.ocrCalls, 0);
    });

    test('routes CSV directly to AI service without PDF renderer or OCR', () async {
      final pdf = _RecordingPdfProcessor(isScanned: false);
      final ai = _RecordingAiService([
        {
          'courseCodes': ['SECJ3623'],
          'courseName': 'Mobile Application Programming',
          'date': '2027-01-31',
          'startTime': '14:30',
          'endTime': '',
          'sections': ['ALL'],
          'totalStudents': '25',
          'venue': 'DK 8\nBlock N24',
          'invigilators': ['Dr. Jumail bin Taliba'],
        },
      ]);

      const csvContent = 'DATE,TIME,COURSE,SECTION,TOTAL STUDENT,VENUE\n'
          '"SUNDAY 31 JANUARY 2027","2:30 PM","SECJ3623 Mobile Application Programming","ALL","25","DK 8 Block N24"\n';

      final res = await ExamImportParser.parseFile(
        fileName: 'timetable.csv',
        bytes: Uint8List.fromList(utf8.encode(csvContent)),
        pdfProcessor: pdf,
        aiService: ai,
      );

      expect(res, isA<ExamImportSuccess>());
      expect(ai.lastInput, isA<DirectCsvScheduleInput>());
      expect(pdf.inspectCalls, 0);
      expect(pdf.ocrCalls, 0);
      final ok = res as ExamImportSuccess;
      expect(ok.formatLabel, 'CSV');
      expect(ok.exams.first.courseCode, 'SECJ3623');
      expect(ok.exams.first.building, 'N24');
      expect(ok.exams.first.hall, 'DK 8');
      expect(ok.exams.first.sections, isEmpty);
      expect(ok.exams.first.totalSeats, 25);
      // Start-time-only defaults to +3 hours
      expect(ok.exams.first.endAt.difference(ok.exams.first.startAt), const Duration(hours: 3));
    });

    test('routes XLSX directly to AI service using excel package without OCR', () async {
      final pdf = _RecordingPdfProcessor(isScanned: false);
      final ai = _RecordingAiService([
        {
          'courseCodes': ['SCSE2103'],
          'courseName': 'Data Structure and Algorithm',
          'date': '2027-01-31',
          'startTime': '09:00',
          'endTime': '',
          'sections': ['ALL'],
          'totalStudents': 152,
          'venue': 'KTHO (Kolej Tun Hussein Onn) Block L01',
        },
      ]);

      final res = await ExamImportParser.parseFile(
        fileName: 'timetable.xlsx',
        bytes: _buildSampleXlsxBytes(),
        pdfProcessor: pdf,
        aiService: ai,
      );

      expect(res, isA<ExamImportSuccess>());
      expect(ai.lastInput, isA<DirectXlsxScheduleInput>());
      expect(pdf.inspectCalls, 0);
      expect(pdf.ocrCalls, 0);
      final ok = res as ExamImportSuccess;
      expect(ok.formatLabel, 'Excel (.xlsx)');
      expect(ok.exams.first.courseCode, 'SCSE2103');
      expect(ok.exams.first.building, 'L01');
      expect(ok.exams.first.totalSeats, 152);
    });

    test('routes digital PDF directly to AI service skipping PDF renderer and OCR', () async {
      final pdf = _RecordingPdfProcessor(isScanned: false);
      final ai = _RecordingAiService([
        {
          'courseCodes': ['SECJ2013'],
          'courseName': 'Data Structure and Algorithm',
          'date': '2027-01-31',
          'startTime': '09:00',
          'endTime': '',
          'sections': ['ALL'],
          'totalStudents': 281,
          'venue': 'BK 1-6\nBlock N24',
        },
      ]);

      final rawPdf = Uint8List.fromList(utf8.encode('%PDF-1.7 digital content'));
      final res = await ExamImportParser.parseFile(
        fileName: 'utm_timetable.pdf',
        bytes: rawPdf,
        pdfProcessor: pdf,
        aiService: ai,
      );

      expect(res, isA<ExamImportSuccess>());
      expect(pdf.inspectCalls, 1);
      expect(pdf.ocrCalls, 0);
      expect(ai.lastInput, isA<DirectDigitalPdfScheduleInput>());
      final direct = ai.lastInput as DirectDigitalPdfScheduleInput;
      expect(direct.pdfBytes, rawPdf);
      expect((res as ExamImportSuccess).formatLabel, 'PDF');
    });

    test('routes scanned PDF through PDF renderer + local OCR before AI service', () async {
      final pdf = _RecordingPdfProcessor(
        isScanned: true,
        ocrText: 'FRIDAY 12 FEBRUARY 2027 | 3:00 PM | SCSE2133 | ALL | 163 | KTF Blok H01',
      );
      final ai = _RecordingAiService([
        {
          'courseCodes': ['SCSE2133'],
          'courseName': 'Software Process and Project Management',
          'date': '2027-02-12',
          'startTime': '15:00',
          'endTime': '',
          'sections': ['ALL'],
          'totalStudents': 163,
          'venue': 'KTF\n(Kolej Tun Fatimah)\nBlok H01',
        },
      ]);

      final res = await ExamImportParser.parseFile(
        fileName: 'scanned_schedule.pdf',
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 scanned')),
        pdfProcessor: pdf,
        aiService: ai,
      );

      expect(res, isA<ExamImportSuccess>());
      expect(pdf.inspectCalls, 1);
      expect(pdf.ocrCalls, 1);
      expect(ai.lastInput, isA<ScannedPdfOcrScheduleInput>());
      final scanned = ai.lastInput as ScannedPdfOcrScheduleInput;
      expect(scanned.ocrText, contains('SCSE2133'));
      final ok = res as ExamImportSuccess;
      expect(ok.formatLabel, 'PDF (Scanned OCR)');
      expect(ok.exams.first.building, 'H01');
      expect(ok.exams.first.hall, 'KTF (Kolej Tun Fatimah)');
    });
  });

  group('ExamImportDataValidator — Actual UTM Timetable Edge Cases', () {
    test('handles cross-listed courses, starred/named sections, Blok, non-numeric total, and non-colliding IDs', () {
      final raw = <Map<String, dynamic>>[
        {
          'courseCode': 'SECI2143 and SECI1143',
          'courseName': 'Probability & Statistical Data Analysis',
          'date': '2027-02-01',
          'startTime': '9:00 AM',
          'venue': 'BK 1\nBlock N28',
          'sections': ['ALL'],
          'totalStudents': 3,
        },
        {
          'courseCode': 'SCSE3203/SECJ3303',
          'courseName': 'Special Topics/Internet Programming',
          'date': '2027-02-03',
          'startTime': '2:30 PM',
          'venue': 'DK 2\nBlock L50',
          'sections': ['02,03'],
          'totalStudents': 53,
        },
        {
          'courseCode': 'SECP1013',
          'courseName': 'Programming Technique I',
          'date': '2027-02-12',
          'startTime': '9:00 AM',
          'venue': 'FKT',
          'sections': ['ALL'],
          'totalStudents': 'STUDENT FKT',
        },
        {
          'courseCode': 'SECI1113',
          'courseName': 'Computational Mathematics',
          'date': '2027-02-03',
          'startTime': '9:00 AM',
          'venue': 'ACADEMIC OFFICE, Level 3, Block N28',
          'sections': ['1. DEVINDA WEERASINGHE DOLAPIHILLEGE'],
          'totalStudents': 1,
        },
        {
          'courseCode': 'SECR1013',
          'courseName': 'Digital Logic',
          'date': '2027-02-11',
          'startTime': '2:30 PM',
          'venue': 'BK 1-6\nBlock N24',
          'sections': ['ALL'],
          'totalStudents': 175,
        },
        {
          'courseCode': 'SCSR1013',
          'courseName': 'Digital Logic',
          'date': '2027-02-11',
          'startTime': '2:30 PM',
          'venue': 'BK 1-6\nBlock N24',
          'sections': ['ALL'],
          'totalStudents': 118,
        },
        {
          'courseCode': 'SECJ1013',
          'courseName': 'Programming Technique I (LAB)',
          'date': '2027-02-01',
          'startTime': '2:30 PM',
          'venue': 'MPK I\nBlock N28',
          'sections': ['*01'],
          'totalStudents': 22,
        },
      ];

      final validated = ExamImportDataValidator.validateRecords(raw);
      expect(validated.length, 7);

      // Cross-listed codes preserved
      expect(validated[0].courseCode, 'SECI2143');
      expect(validated[0].courseCodes, ['SECI2143', 'SECI1143']);
      expect(validated[1].courseCode, 'SCSE3203');
      expect(validated[1].courseCodes, ['SCSE3203', 'SECJ3303']);
      expect(validated[1].sections, ['02', '03']);

      // Single-word venue + non-numeric total fallback
      expect(validated[2].building, '');
      expect(validated[2].hall, 'FKT');
      expect(validated[2].totalSeats, 24);

      // Named student section preserved cleanly
      expect(validated[3].sections, ['1. DEVINDA WEERASINGHE DOLAPIHILLEGE']);

      // Merged venue across two distinct courses produces distinct document IDs
      expect(validated[4].documentId, isNot(equals(validated[5].documentId)));

      // Starred section '*01' normalized to '01'
      expect(validated[6].sections, ['01']);
      expect(validated[6].building, 'N28');
      expect(validated[6].hall, 'MPK I');

      // Firestore map must NOT force no_of_attendees / checkedIn to 0 on merge updates
      final map = validated[0].toFirestoreMap();
      expect(map.containsKey('no_of_attendees'), isFalse);
      expect(map.containsKey('checkedIn'), isFalse);
      expect(map['courseCodes'], ['SECI2143', 'SECI1143']);
    });

    test('disambiguates documentId when same course, time, and venue have different section splits', () {
      final records = ExamImportDataValidator.validateRecords([
        {
          'courseCodes': ['SECD2523'],
          'courseName': 'Database',
          'date': '2027-02-02',
          'startTime': '09:00',
          'venue': 'DK 2 Block L50',
          'sections': ['01', '02'],
        },
        {
          'courseCodes': ['SECD2523'],
          'courseName': 'Database',
          'date': '2027-02-02',
          'startTime': '09:00',
          'venue': 'DK 2 Block L50',
          'sections': ['03', '06'],
        },
      ]);
      expect(records.length, 2);
      expect(records[0].documentId, isNot(equals(records[1].documentId)));
    });
  });

  group('Cross-Listed Course & ALL-Section NFC Check-In Verification', () {
    test('passes Stage 1 for student enrolled in secondary cross-listed course code', () async {
      final source = _FakeEnrollmentSource(
        enrollments: const [
          Enrollment(matricId: '2210888', code: 'SECI1143', section: '02'),
        ],
        examSections: const [], // ALL sections
      );
      final verifier = EnrollmentVerificationService(source);

      final result = await verifier.verify(
        rawMatricId: '2210888',
        examId: 'exam-cross',
        currentExamCourseCode: 'SECI2143',
        examCourseCodes: const ['SECI2143', 'SECI1143'],
        examVenueLabel: 'BK 1',
      );

      expect(result, isA<EnrollmentVerificationPassed>());
      final passed = result as EnrollmentVerificationPassed;
      expect(passed.courseCode, 'SECI1143');
      expect(passed.section, '02');
    });

    test('still rejects wrong section when exam specifies explicit sections', () async {
      final source = _FakeEnrollmentSource(
        enrollments: const [
          Enrollment(matricId: '2210999', code: 'SECJ3033', section: '09'),
        ],
        examSections: const ['01', '02', '03'],
      );
      final verifier = EnrollmentVerificationService(source);

      final result = await verifier.verify(
        rawMatricId: '2210999',
        examId: 'exam-explicit',
        currentExamCourseCode: 'SECJ3033',
      );

      expect(result, isA<EnrollmentVerificationFailed>());
      expect(
        (result as EnrollmentVerificationFailed).stage,
        VerificationStage.stage2SectionAssignment,
      );
    });
  });

  group('Gemini multi-model streaming failover, size limit & actionable AI error handling', () {
    test('uses gemini-3.5-flash-lite as defaultModelName with 4-model fallback chain', () {
      expect(FirebaseAiExamScheduleService.defaultModelName, 'gemini-3.5-flash-lite');
      final service = FirebaseAiExamScheduleService();
      expect(service.modelName, 'gemini-3.5-flash-lite');
      expect(
        service.resolvedModelChain.map((c) => c.model).toList(),
        [
          'gemini-3.5-flash-lite',
          'gemini-helium',
          'gemini-3.8-flash',
          'gemini-4-hydrogen',
        ],
      );
      expect(service.resolvedModelChain[0].thinkingLevel, ThinkingLevel.minimal);
      expect(service.resolvedModelChain[1].thinkingLevel, ThinkingLevel.minimal);
      expect(service.resolvedModelChain[2].thinkingLevel, ThinkingLevel.low);
      expect(service.resolvedModelChain[3].thinkingLevel, ThinkingLevel.low);
    });

    test('fails over across model buckets on QuotaExceeded and overload errors', () async {
      final attempts = <String>[];
      final statuses = <String>[];
      final service = FirebaseAiExamScheduleService(
        attemptRunner: ({
          required candidate,
          required promptContent,
          required streamChunkTimeout,
          required attemptTimeout,
          required useThinkingConfig,
        }) async {
          attempts.add(candidate.model);
          if (candidate.model == 'gemini-3.5-flash-lite') {
            throw QuotaExceeded('Generate content requests per day limit exceeded.');
          }
          if (candidate.model == 'gemini-helium') {
            throw ServerException('Gemini Developer API is overloaded. Please try again later.');
          }
          return const AiStreamAttemptResult(
            text:
                '{"exams":[{"courseCodes":["SECV3213"],"courseName":"Fundamental of Image Processing",'
                '"date":"2027-02-12","startTime":"09:00","sections":["01"],"hall":"BK 1","building":"N28",'
                '"invigilators":["Dr. Md. Sah bin Hj. Salam"]}]}',
            finishReason: FinishReason.stop,
          );
        },
      );

      final result = await service.extractRawSchedulesWithProgress(
        DirectCsvScheduleInput(
          fileName: 't.csv',
          csvBytes: Uint8List.fromList(utf8.encode('DATE,TIME\n')),
          csvText: 'DATE,TIME\n',
          rowCount: 1,
        ),
        onProgress: statuses.add,
      );

      expect(attempts, ['gemini-3.5-flash-lite', 'gemini-helium', 'gemini-3.8-flash']);
      expect(result.single['courseCodes'], ['SECV3213']);
      expect(statuses.first, contains('Extracting'));
      expect(statuses.any((s) => s.contains('gemini-helium')), isTrue);
      expect(statuses.any((s) => s.contains('gemini-3.8-flash')), isTrue);
    });

    test('fails fast on InvalidApiKey and ServiceApiNotEnabled without burning fallback quota',
        () async {
      for (final err in [
        InvalidApiKey('bad key'),
        ServiceApiNotEnabled('projects/seattap-8a264'),
      ]) {
        final attempts = <String>[];
        final service = FirebaseAiExamScheduleService(
          attemptRunner: ({
            required candidate,
            required promptContent,
            required streamChunkTimeout,
            required attemptTimeout,
            required useThinkingConfig,
          }) async {
            attempts.add(candidate.model);
            throw err;
          },
        );
        await expectLater(
          service.extractRawSchedules(
            DirectCsvScheduleInput(
              fileName: 't.csv',
              csvBytes: Uint8List.fromList(utf8.encode('DATE,TIME\n')),
              csvText: 'DATE,TIME\n',
              rowCount: 1,
            ),
          ),
          throwsA(equals(err)),
        );
        expect(attempts, ['gemini-3.5-flash-lite']);
      }
    });

    test('retries same model without thinkingConfig when server rejects thinking parameter',
        () async {
      final flags = <bool>[];
      final service = FirebaseAiExamScheduleService(
        enableFallback: false,
        attemptRunner: ({
          required candidate,
          required promptContent,
          required streamChunkTimeout,
          required attemptTimeout,
          required useThinkingConfig,
        }) async {
          flags.add(useThinkingConfig);
          if (useThinkingConfig) {
            throw ServerException('Unsupported thinking level');
          }
          return const AiStreamAttemptResult(
            text: '{"exams":[{"courseCodes":["SECJ3623"],"courseName":"MAP",'
                '"date":"2027-01-31","startTime":"14:30","sections":["ALL"],"hall":"DK 8","building":"N24"}]}',
            finishReason: FinishReason.stop,
          );
        },
      );

      final result = await service.extractRawSchedules(
        DirectCsvScheduleInput(
          fileName: 't.csv',
          csvBytes: Uint8List.fromList(utf8.encode('DATE,TIME\n')),
          csvText: 'DATE,TIME\n',
          rowCount: 1,
        ),
      );
      expect(flags, [true, false]);
      expect(result.length, 1);
    });

    test('preserves merged invigilator on Page 6 SECV3213 split section rows', () {
      final validated = ExamImportDataValidator.validateRecords([
        {
          'courseCodes': ['SECV3213'],
          'courseName': 'Fundamental of Image Processing',
          'date': '2027-02-12',
          'startTime': '09:00',
          'sections': ['*01'],
          'totalStudents': '22',
          'building': 'N28',
          'hall': 'BK 1',
          'invigilators': ['Dr. Md. Sah bin Hj. Salam'],
        },
        {
          'courseCodes': ['SECV3213'],
          'courseName': 'Fundamental of Image Processing',
          'date': '2027-02-12',
          'startTime': '09:00',
          'sections': ['*02'],
          'totalStudents': '29',
          'building': 'N28',
          'hall': 'BK 2',
          'invigilators': ['Dr. Md. Sah bin Hj. Salam'],
        },
      ]);
      expect(validated.length, 2);
      expect(validated[0].invigilatorIds, ['Dr. Md. Sah bin Hj. Salam']);
      expect(validated[1].invigilatorIds, ['Dr. Md. Sah bin Hj. Salam']);
      expect(validated[0].documentId, isNot(equals(validated[1].documentId)));
    });

    test('rejects files exceeding 20 MB limit before calling AI service', () async {
      final pdf = _RecordingPdfProcessor(isScanned: false);
      final ai = _RecordingAiService(const []);
      final oversized = Uint8List(FirebaseAiExamScheduleService.maxInlinePdfBytes + 1);
      final res = await ExamImportParser.parseFile(
        fileName: 'huge.pdf',
        bytes: oversized,
        pdfProcessor: pdf,
        aiService: ai,
      );

      expect(res, isA<ExamImportValidationFailed>());
      expect((res as ExamImportValidationFailed).message, contains('20 MB'));
      expect(pdf.inspectCalls, 0);
      expect(ai.lastInput, isNull);
    });

    test('surfaces actionable errors for TimeoutException and FirebaseAIException variants',
        () async {
      final pdf = _RecordingPdfProcessor(isScanned: false);
      final csvBytes = Uint8List.fromList(utf8.encode('DATE,TIME,COURSE\n2027-01-31,09:00,SECJ3033\n'));

      final timeoutRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(TimeoutException('timed out')),
      );
      expect((timeoutRes as ExamImportValidationFailed).message, contains('timed out'));

      final notEnabledRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(ServiceApiNotEnabled('projects/seattap-8a264')),
      );
      expect(
        (notEnabledRes as ExamImportValidationFailed).message,
        contains('Firebase AI Logic is not enabled'),
      );

      final quotaRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(QuotaExceeded('Quota limit reached')),
      );
      expect((quotaRes as ExamImportValidationFailed).message, contains('rate limit reached'));

      final overloadRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(
          ServerException('Gemini Developer API is overloaded. Please try again later.'),
        ),
      );
      expect(
        (overloadRes as ExamImportValidationFailed).message,
        contains('temporarily overloaded'),
      );

      final genericAiRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(ServerException('Model unavailable')),
      );
      expect((genericAiRes as ExamImportValidationFailed).message, contains('Model unavailable'));

      final dailyQuotaRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(
          QuotaExceeded('Generate content requests per day limit exceeded on Free Tier.'),
        ),
      );
      expect(
        (dailyQuotaRes as ExamImportValidationFailed).message,
        contains('exhausted across available models'),
      );

      final sdkErrRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(FirebaseAISdkException('Unhandled candidate')),
      );
      expect(
        (sdkErrRes as ExamImportValidationFailed).message,
        contains('Unexpected AI response format'),
      );

      final socketErrRes = await ExamImportParser.parseFile(
        fileName: 't.csv',
        bytes: csvBytes,
        pdfProcessor: pdf,
        aiService: _ThrowingAiService(const SocketException('Connection reset by peer')),
      );
      expect(
        (socketErrRes as ExamImportValidationFailed).message,
        contains('Network connection to Gemini AI failed'),
      );
    });

    test('normalizes Android mangled extensions and rejects corrupted .xlsx cleanly', () async {
      final pdfHeader = Uint8List.fromList(utf8.encode('%PDF-1.7 test'));
      expect(
        DeviceExamImportFilePicker.normalizePickedFileName(
          rawName: 'timetable.bin',
          mimeType: 'application/pdf',
          bytes: pdfHeader,
        ),
        'timetable.pdf',
      );
      expect(
        DeviceExamImportFilePicker.normalizePickedFileName(
          rawName: 'schedule.txt',
          mimeType: 'text/comma-separated-values',
          bytes: Uint8List.fromList(utf8.encode('DATE,TIME\n')),
        ),
        'schedule.csv',
      );
      expect(
        DeviceExamImportFilePicker.normalizePickedFileName(
          rawName: 'data.json',
          mimeType: 'application/json',
          bytes: Uint8List.fromList(utf8.encode('[]')),
        ),
        'data.json',
      );

      final badXlsxRes = await ExamImportParser.parseFile(
        fileName: 'corrupted.xlsx',
        bytes: Uint8List.fromList(utf8.encode('not a zip workbook')),
        pdfProcessor: _RecordingPdfProcessor(isScanned: false),
        aiService: _RecordingAiService(const []),
      );
      expect(badXlsxRes, isA<ExamImportValidationFailed>());
      expect(
        (badXlsxRes as ExamImportValidationFailed).message,
        contains('valid .xlsx workbook'),
      );
    });
  });

  group('Invigilator Normalization, Section Formatting, Cross-Listed Display & Venue Aliases', () {
    test('cleans chief markers, asterisks, apostrophes, and deduplicates invigilators', () {
      expect(cleanInvigilatorName('* Dr. Sharin Hazlin binti Huspi'), 'Dr. Sharin Hazlin binti Huspi');
      expect(cleanInvigilatorName('Mr. Norizam bin Katmon (P)'), 'Mr. Norizam bin Katmon');
      expect(cleanInvigilatorName('Dr. Nor Azizah binti Sa’adon (P)'), "Dr. Nor Azizah binti Sa'adon");

      expect(
        normalizeInvigilatorLookupKey('Dr. Pang Yee Yong (P)'),
        normalizeInvigilatorLookupKey('Dr. Pang Yee Yong'),
      );
      expect(
        normalizeInvigilatorLookupKey('Mr. Norizam bin Katmon (P)'),
        normalizeInvigilatorLookupKey('Norizam bin Katmon'),
      );

      final records = ExamImportDataValidator.validateRecords([
        {
          'courseCodes': ['SECJ2013'],
          'courseName': 'Data Structure and Algorithm',
          'date': '2027-01-31',
          'startTime': '09:00',
          'venue': 'BK 1-6 Block N24',
          'invigilators': [
            'Dr. Pang Yee Yong (P)',
            'Dr. Pang Yee Yong',
            '* Dr. Zuraini binti Ali Shah',
          ],
        },
      ]);
      expect(records.single.invigilatorIds, [
        'Dr. Pang Yee Yong',
        'Dr. Zuraini binti Ali Shah',
      ]);

      final e1 = Exam(
        id: 'e1',
        courseCode: 'SECJ1023',
        courseName: 'PT2',
        venue: 'DK 8',
        startAt: DateTime(2027, 2, 1, 9),
        endAt: DateTime(2027, 2, 1, 12),
        totalSeats: 48,
        checkedIn: 0,
        invigilatorIds: const ['Mr. Norizam bin Katmon (P)'],
      );
      final e2 = Exam(
        id: 'e2',
        courseCode: 'SCSE3203',
        courseCodes: const ['SCSE3203', 'SECJ3303'],
        courseName: 'Special Topics',
        venue: 'DK 3',
        startAt: DateTime(2027, 2, 3, 14, 30),
        endAt: DateTime(2027, 2, 3, 17, 30),
        totalSeats: 64,
        checkedIn: 0,
        invigilatorIds: const ['Mr. Norizam bin Katmon'],
      );
      expect(Exam.uniqueInvigilatorCount([e1, e2]), 1);
      expect(e1.courseCodesDisplay, 'SECJ1023');
      expect(e2.courseCodesDisplay, 'SCSE3203 / SECJ3303');
    });

    test('formats named student sections, ALL wildcard, and resolves venue hall aliases', () {
      expect(
        formatSectionLabel('1. DEVINDA WEERASINGHE DOLAPIHILLEGE'),
        '1. DEVINDA WEERASINGHE DOLAPIHILLEGE',
      );
      expect(formatSectionLabel('ALL'), 'All Sections');
      expect(formatSectionLabel('*01'), 'Section 01');
      expect(formatSectionLabel('02'), 'Section 02');

      expect(canonicalVenueHallCandidates('MPK I'), containsAll(['MPK I', 'MPK 1']));
      expect(canonicalVenueHallCandidates('BK1'), containsAll(['BK1', 'BK 1']));
      expect(
        canonicalVenueHallCandidates('KTHO (Kolej Tun Hussein Onn)'),
        containsAll(['KTHO (Kolej Tun Hussein Onn)', 'KTHO']),
      );
    });
  });
}
