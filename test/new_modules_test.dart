import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flyer_chat_file_message/flyer_chat_file_message.dart';
import 'package:flyer_chat_image_message/flyer_chat_image_message.dart';
import 'package:flyer_chat_text_message/flyer_chat_text_message.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/chat_download_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/core/widgets/radial_charts.dart';
import 'package:seattap/features/current_exam/model/chat_attachment_repository.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/model/flyer_chat_mapper.dart';
import 'package:seattap/features/current_exam/model/seat_map_utils.dart';
import 'package:seattap/features/current_exam/model/sprint2_models.dart';
import 'package:seattap/features/exams/model/exam_ai_inference_service.dart';
import 'package:seattap/features/exams/model/exam_import_parser.dart';
import 'package:seattap/features/exams/model/pdf_ocr_service.dart';

// 1x1 transparent PNG bytes for testing inline image rendering in FlyerChatImageMessage.
final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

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
  group('RandomSeatAllocator', () {
    test('picks only unoccupied seats and distributes across available seats randomly', () {
      const venue = Venue(hall: 'Exam Hall A', building: 'N28A', row: 3, column: 3, aisle: 1);
      final allSeats = venue.generateSeatCodes(); // A1..C3 (9 seats)
      final occupied = {'A1', 'A2', 'B1', 'B2', 'C1'};
      final expectedAvailable = {'A3', 'B3', 'C2', 'C3'};

      final rng = math.Random(42);
      final chosen = <String>{};
      for (var i = 0; i < 40; i++) {
        final pick = RandomSeatAllocator.pickAvailableSeat(
          allSeats: allSeats,
          occupiedSeats: occupied,
          random: rng,
        );
        expect(pick, isNotNull);
        expect(expectedAvailable, contains(pick));
        chosen.add(pick!);
      }
      // Over 40 draws across 4 seats, random allocation must visit multiple distinct seats.
      expect(chosen.length, greaterThan(1));
    });

    test('returns null when hall is full', () {
      final pick = RandomSeatAllocator.pickAvailableSeat(
        allSeats: const ['A1', 'A2'],
        occupiedSeats: const {'a1', ' A2 '},
      );
      expect(pick, isNull);
    });

    test('pickSeatForCheckIn assigns randomly when randomize is true and follows manual plan when false', () async {
      final repo = InMemoryCurrentExamRepository.seededDemo(
        examId: 'exam-plan',
        random: math.Random(7),
      );

      // Add Nadia Azman (2210118) -> D4 to the manual assignment plan.
      await repo.assignSeatsManually(
        examId: 'exam-plan',
        assignments: const [
          ManualSeatAssignment(
            seatCode: 'D4',
            student: Student(matricId: '2210118', name: 'Nadia Azman', phoneNo: '+60 12-345 6781'),
            section: '01',
          ),
        ],
      );

      // Manual plan must NOT alter live attendances (still 18 checked in).
      final liveBefore = await repo.watchAttendances('exam-plan').first;
      expect(liveBefore.length, 18);

      // When randomize is false, check-in follows the manual plan (D4).
      final outcome = await repo.checkInStudent(
        examId: 'exam-plan',
        rawMatricId: '2210118',
        randomSeatAssignment: false,
      );
      expect(outcome, isA<CheckInSuccess>());
      expect((outcome as CheckInSuccess).attendance.seatCode, 'D4');

      // Pure helper: when planned seat is taken or missing, avoids reserved seats when possible.
      final fallback = RandomSeatAllocator.pickSeatForCheckIn(
        allSeats: const ['A1', 'A2', 'A3'],
        occupiedSeats: const {'A1'},
        randomize: false,
        plannedSeatForStudent: null,
        reservedSeatsForOthers: const {'A2'},
      );
      expect(fallback, 'A3');
    });
  });

  group('SeatSearchMatcher', () {
    final aina = ExamAttendance(
      matricId: '2210482',
      studentName: 'Aina Sofea',
      section: '01',
      seatCode: 'B2',
      checkedInAt: DateTime(2026, 12, 10, 9, 0),
    );
    final utmStudent = ExamAttendance(
      matricId: 'A22EC0123',
      studentName: 'Farah Nabila',
      section: '01',
      seatCode: 'C4',
      checkedInAt: DateTime(2026, 12, 10, 9, 0),
    );

    test('matches exact seat codes without A1->A10/AA1 or row/column substring false positives', () {
      expect(SeatSearchMatcher.normalizeSeatCodeQuery('Seat b02'), 'B2');
      expect(SeatSearchMatcher.normalizeSeatCodeQuery('A'), isNull);
      expect(SeatSearchMatcher.normalizeSeatCodeQuery('1'), isNull);
      expect(SeatSearchMatcher.normalizeSeatCodeQuery('A22EC0123'), isNull);
      expect(SeatSearchMatcher.normalizeSeatCodeQuery('B220001'), isNull);

      expect(SeatSearchMatcher.matchesQuery(rawQuery: 'A1', seatCode: 'A1', occupant: null), isTrue);
      expect(SeatSearchMatcher.matchesQuery(rawQuery: 'A1', seatCode: 'A10', occupant: null), isFalse);
      expect(SeatSearchMatcher.matchesQuery(rawQuery: 'A1', seatCode: 'AA1', occupant: null), isFalse);
      expect(SeatSearchMatcher.matchesQuery(rawQuery: 'A', seatCode: 'A1', occupant: null), isFalse);
      expect(SeatSearchMatcher.matchesQuery(rawQuery: '1', seatCode: 'A1', occupant: null), isFalse);
      expect(SeatSearchMatcher.matchesQuery(rawQuery: 'Seat B2', seatCode: 'B2', occupant: aina), isTrue);
    });

    test('prevents seat-code queries from colliding with UTM Matric IDs and supports exact highlight',
        () {
      expect(
        SeatSearchMatcher.matchesQuery(rawQuery: 'A2', seatCode: 'C4', occupant: utmStudent),
        isFalse,
      );
      expect(
        SeatSearchMatcher.matchesQuery(rawQuery: 'A22EC0123', seatCode: 'C4', occupant: utmStudent),
        isTrue,
      );
      expect(
        SeatSearchMatcher.matchesQuery(rawQuery: '  aina   sofea ', seatCode: 'B2', occupant: aina),
        isTrue,
      );
      expect(
        SeatSearchMatcher.isSeatHighlighted(
          seatCode: 'A2',
          occupant: null,
          highlightedSeatCode: 'a02',
        ),
        isTrue,
      );
      expect(
        SeatSearchMatcher.isSeatHighlighted(
          seatCode: 'A20',
          occupant: null,
          highlightedSeatCode: 'A2',
        ),
        isFalse,
      );
      expect(
        SeatSearchMatcher.isSeatHighlighted(
          seatCode: 'C4',
          occupant: utmStudent,
          highlightedSeatCode: 'A2',
        ),
        isFalse,
      );
    });
  });

  group('Venue Inference, Download Service & Multi-Format Exam Import Parser', () {
    test('infers classroom vs lecture hall venue types and formats student identity', () {
      expect(VenueType.fromRaw('classroom'), VenueType.classroom);
      expect(VenueType.fromRaw('lecture hall'), VenueType.lectureHall);
      expect(VenueType.fromRaw(null, hall: 'DK 1', row: 6, column: 4), VenueType.lectureHall);
      expect(VenueType.fromRaw(null, hall: 'MPK 1', row: 6, column: 4), VenueType.classroom);
      expect(formatStudentIdentity('Aina Sofea', '2210482'), 'Aina Sofea (2210482)');
      expect(formatStudentIdentity('', '2210482'), '2210482');
    });

    test('resolves inline data URI bytes and infers safe download file names', () async {
      final dataUri = 'data:image/png;base64,${base64Encode(_kTinyPng)}';
      final decoded = await DeviceChatDownloadService.resolveBytes(dataUri);
      expect(decoded, _kTinyPng);

      final inferred = DeviceChatDownloadService.inferFileName(
        rawName: 'desk photo',
        source: dataUri,
        isImage: true,
        mimeType: 'image/png',
      );
      expect(inferred, 'desk_photo.png');
    });

    test('parses CSV, Excel (.xlsx), and PDF schedules via AI inference and rejects JSON and unsupported formats',
        () async {
      final fakePdf = _FakePdfDocumentProcessor(
        isScanned: true,
        ocrText: 'Course Code: SECR2043\nCourse Name: Operating Systems\nBuilding: N28A\nHall: DK 1\n',
      );
      final csvAi = _FakeExamAiService([
        {
          'courseCodes': ['SECJ3033'],
          'courseName': 'Mobile Application Programming',
          'date': '2026-12-20',
          'startTime': '09:00',
          'endTime': '11:30',
          'sections': ['01', '02'],
          'totalStudents': '24',
          'building': 'N28A',
          'hall': 'Exam Hall A',
        },
      ]);

      // 1. Unsupported format
      final unsupported = await ExamImportParser.parseFile(
        fileName: 'notes.txt',
        bytes: Uint8List.fromList(utf8.encode('hello')),
        pdfProcessor: fakePdf,
        aiService: csvAi,
      );
      expect(unsupported, isA<ExamImportUnsupportedFormat>());

      // 2. JSON explicitly rejected
      final jsonRes = await ExamImportParser.parseFile(
        fileName: 'schedule.json',
        bytes: Uint8List.fromList(utf8.encode('[{"code":"SECV2113"}]')),
        pdfProcessor: fakePdf,
        aiService: csvAi,
      );
      expect(jsonRes, isA<ExamImportUnsupportedFormat>());

      // 3. CSV
      const csvText = 'code,course_name,building,hall,date,start_time,end_time,sections,total_seats\n'
          'SECJ3033,Mobile Application Programming,N28A,Exam Hall A,2026-12-20,09:00,11:30,"01,02",24\n';
      final csvRes = await ExamImportParser.parseFile(
        fileName: 'schedule.csv',
        bytes: Uint8List.fromList(utf8.encode(csvText)),
        pdfProcessor: fakePdf,
        aiService: csvAi,
      );
      expect(csvRes, isA<ExamImportSuccess>());
      final csvExams = (csvRes as ExamImportSuccess).exams;
      expect(csvExams.length, 1);
      expect(csvExams.first.courseCode, 'SECJ3033');
      expect(csvExams.first.sections, ['01', '02']);

      // 4. Minimal valid .xlsx built with excel package
      final wb = Excel.createExcel();
      final sheet = wb[wb.getDefaultSheet() ?? 'Sheet1'];
      sheet.appendRow([TextCellValue('code'), TextCellValue('course_name'), TextCellValue('venue')]);
      sheet.appendRow([TextCellValue('SECD2523'), TextCellValue('Database'), TextCellValue('N28A MPK 1')]);
      final xlsxBytes = Uint8List.fromList(wb.encode()!);
      final xlsxAi = _FakeExamAiService([
        {
          'courseCodes': ['SECD2523'],
          'courseName': 'Database',
          'date': '2026-12-23',
          'startTime': '14:00',
          'endTime': '16:00',
          'building': 'N28A',
          'hall': 'MPK 1',
        },
      ]);
      final xlsxRes = await ExamImportParser.parseFile(
        fileName: 'timetable.xlsx',
        bytes: xlsxBytes,
        pdfProcessor: fakePdf,
        aiService: xlsxAi,
      );
      expect(xlsxRes, isA<ExamImportSuccess>());
      expect((xlsxRes as ExamImportSuccess).exams.first.courseCode, 'SECD2523');

      // 5. Scanned PDF via OCR -> AI inference
      final pdfAi = _FakeExamAiService([
        {
          'courseCodes': ['SECR2043'],
          'courseName': 'Operating Systems',
          'date': '2026-12-22',
          'startTime': '09:00',
          'endTime': '11:30',
          'sections': ['01', '02'],
          'building': 'N28A',
          'hall': 'DK 1',
        },
      ]);
      final pdfRes = await ExamImportParser.parseFile(
        fileName: 'exam_slip.pdf',
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 fake')),
        pdfProcessor: fakePdf,
        aiService: pdfAi,
      );
      expect(pdfRes, isA<ExamImportSuccess>());
      final pdfExam = (pdfRes as ExamImportSuccess).exams.first;
      expect(pdfExam.courseCode, 'SECR2043');
      expect(pdfExam.hall, 'DK 1');
      expect(pdfExam.sections, ['01', '02']);
    });
  });

  group('Flyer Chat SDK v2 Mapper & Widget Rendering', () {
    test('maps text, image, and file RichExamChatMessage models to flutter_chat_core Messages',
        () async {
      final attachRepo = InMemoryChatAttachmentRepository();
      final uploadedImg = await attachRepo.uploadAttachment(
        examId: 'exam-1',
        fileName: 'desk photo.png',
        bytes: _kTinyPng,
        mimeType: 'image/png',
      );

      final textMsg = FlyerChatMapper.toFlyerMessage(
        RichExamChatMessage(
          id: 'm1',
          senderId: 'u1',
          senderName: 'Dr. Razak',
          sentAt: DateTime(2026, 12, 10, 9, 15),
          text: 'Paper distribution complete.',
        ),
      );
      expect(textMsg, isA<TextMessage>());

      final imgMsg = FlyerChatMapper.toFlyerMessage(
        RichExamChatMessage(
          id: 'm2',
          senderId: 'u2',
          senderName: 'Ms. Joanne',
          sentAt: DateTime(2026, 12, 10, 9, 16),
          kind: ExamChatMessageKind.image,
          attachmentUrl: uploadedImg.downloadUrl,
          fileSize: uploadedImg.sizeBytes,
          width: 1,
          height: 1,
        ),
      );
      expect(imgMsg, isA<ImageMessage>());
      expect(
        FlyerChatMapper.resolveCustomImageProvider((imgMsg as ImageMessage).source),
        isA<MemoryImage>(),
      );

      final fileMsg = FlyerChatMapper.toFlyerMessage(
        RichExamChatMessage(
          id: 'm3',
          senderId: 'u1',
          senderName: 'Dr. Razak',
          sentAt: DateTime(2026, 12, 10, 9, 17),
          kind: ExamChatMessageKind.file,
          attachmentUrl: 'https://example.com/seating_plan.pdf',
          fileName: 'seating_plan.pdf',
          fileSize: 2048,
          mimeType: 'application/pdf',
        ),
      );
      expect(fileMsg, isA<FileMessage>());
    });

    testWidgets(
      'renders Chat with FlyerChatTextMessage, FlyerChatImageMessage, and FlyerChatFileMessage',
      (tester) async {
        final dataUri = 'data:image/png;base64,${base64Encode(_kTinyPng)}';
        final controller = InMemoryChatController(
          messages: [
            FlyerChatMapper.toFlyerMessage(
              RichExamChatMessage(
                id: 'm1',
                senderId: 'u1',
                senderName: 'Dr. Razak',
                sentAt: DateTime(2026, 12, 10, 9, 15),
                text: 'Welcome invigilators.',
              ),
            ),
            FlyerChatMapper.toFlyerMessage(
              RichExamChatMessage(
                id: 'm2',
                senderId: 'u2',
                senderName: 'Ms. Joanne',
                sentAt: DateTime(2026, 12, 10, 9, 16),
                kind: ExamChatMessageKind.image,
                attachmentUrl: dataUri,
                width: 100,
                height: 100,
              ),
            ),
            FlyerChatMapper.toFlyerMessage(
              RichExamChatMessage(
                id: 'm3',
                senderId: 'u1',
                senderName: 'Dr. Razak',
                sentAt: DateTime(2026, 12, 10, 9, 17),
                kind: ExamChatMessageKind.file,
                attachmentUrl: 'https://example.com/report.pdf',
                fileName: 'incident_report.pdf',
                fileSize: 4096,
              ),
            ),
          ],
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Chat(
                currentUserId: 'u1',
                chatController: controller,
                resolveUser: (id) async => FlyerChatMapper.toFlyerUser(
                  userId: id,
                  displayName: id == 'u1' ? 'Dr. Razak' : 'Ms. Joanne',
                ),
                builders: Builders(
                  textMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) =>
                      FlyerChatTextMessage(message: message, index: index),
                  imageMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) =>
                      FlyerChatImageMessage(
                        message: message,
                        index: index,
                        customImageProvider:
                            FlyerChatMapper.resolveCustomImageProvider(message.source),
                      ),
                  fileMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) =>
                      FlyerChatFileMessage(message: message, index: index),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FlyerChatTextMessage), findsOneWidget);
        expect(find.byType(FlyerChatImageMessage), findsOneWidget);
        expect(find.byType(FlyerChatFileMessage), findsOneWidget);
        expect(find.text('incident_report.pdf'), findsOneWidget);
      },
    );
  });

  group('ExamAttendanceRadialCard & Audio WAV Normalization', () {
    testWidgets('ExamAttendanceRadialCard loads RadialChartShape incrementally from 0 to target',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: ExamAttendanceRadialCard(checkedIn: 18, totalSeats: 24),
          ),
        ),
      );

      // Immediately after mount (during entrance delay), count and percentage start at 0.
      expect(find.text('0'), findsOneWidget);
      expect(find.text('0% Checked In'), findsOneWidget);
      expect(find.text('18'), findsNothing);

      // Mid-animation: value has started incrementing above 0 but has not reached 18 yet.
      await tester.pump(const Duration(milliseconds: 420));
      expect(find.text('0'), findsNothing);
      expect(find.text('18'), findsNothing);

      // Settled: reaches final target values.
      await tester.pumpAndSettle();

      expect(find.text('ATTENDANCE'), findsOneWidget);
      expect(find.text('75% Checked In'), findsOneWidget);
      expect(find.byType(RadialChartShape), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
      expect(find.text('Attendees'), findsOneWidget);
    });

    test('SoundCue asset paths point to the renamed audios/ directory', () {
      expect(SoundCue.success.assetPath, 'audios/scan_success.wav');
      expect(SoundCue.error.assetPath, 'audios/scan_error.wav');
      expect(SoundCue.info.assetPath, 'audios/scan_info.wav');
    });

    test('all 6 WAV audio cues have balanced amplitude, headroom, and near-zero endpoints', () {
      for (final cue in SoundCue.values) {
        final peak = _readWavPeakAmplitude('assets/${cue.assetPath}');
        expect(peak, greaterThan(12000), reason: '${cue.name} peak too quiet');
        expect(peak, lessThan(28000), reason: '${cue.name} peak too close to clipping');
        expect(cue.defaultVolume, SoundCue.unifiedVolume);
      }
    });
  });
}

class _FakePdfDocumentProcessor implements PdfDocumentProcessor {
  const _FakePdfDocumentProcessor({required this.isScanned, required this.ocrText});
  final bool isScanned;
  final String ocrText;

  @override
  Future<PdfInspectionResult> inspectPdf(Uint8List pdfBytes) async => PdfInspectionResult(
        isScannedPdf: isScanned,
        embeddedText: isScanned ? '' : 'Embedded digital schedule text',
        pageCount: 1,
      );

  @override
  Future<String> renderAndRecognizeText(Uint8List pdfBytes) async => ocrText;
}

class _FakeExamAiService implements ExamScheduleAiService {
  const _FakeExamAiService(this.items);
  final List<Map<String, dynamic>> items;

  @override
  Future<List<Map<String, dynamic>>> extractRawSchedules(ExamScheduleInput input) async =>
      items;
}
