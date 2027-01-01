import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:seattap/core/services/external_launcher_service.dart';
import 'package:seattap/core/services/nfc_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/model/enrollment_verification_service.dart';
import 'package:seattap/features/current_exam/model/sprint2_models.dart';

void main() {
  group('Two-Stage Check-In Enrollment Verification', () {
    late InMemoryCurrentExamRepository repo;
    late EnrollmentVerificationService verifier;

    setUp(() {
      repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      verifier = EnrollmentVerificationService(repo);
    });

    test('Stage 1 fails when matric ID has no enrollments at all', () async {
      final res = await verifier.verify(
        rawMatricId: 'UNKNOWN999',
        examId: 'exam-1',
        currentExamCourseCode: 'SECJ3033',
        examVenueLabel: 'Exam Hall A',
      );
      expect(res, isA<EnrollmentVerificationFailed>());
      final failed = res as EnrollmentVerificationFailed;
      expect(failed.stage, VerificationStage.stage1CourseEnrollment);
      expect(failed.message, contains('not enrolled in SECJ3033'));
    });

    test('Stage 1 fails when student is enrolled in other courses but not current exam', () async {
      // 2210001 is enrolled in SECR2043 Section 01 only
      final res = await verifier.verify(
        rawMatricId: '2210001',
        examId: 'exam-1',
        currentExamCourseCode: 'SECJ3033',
      );
      expect(res, isA<EnrollmentVerificationFailed>());
      final failed = res as EnrollmentVerificationFailed;
      expect(failed.stage, VerificationStage.stage1CourseEnrollment);
    });

    test('Stage 1 passes and Stage 2 fails when student section is not in exam sections', () async {
      // 2210999 is enrolled in SECJ3033 Section 09, while exam-1 hosts Sections 01, 02, 03
      final res = await verifier.verify(
        rawMatricId: '2210999',
        examId: 'exam-1',
        currentExamCourseCode: 'SECJ3033',
        examVenueLabel: 'Exam Hall A',
      );
      expect(res, isA<EnrollmentVerificationFailed>());
      final failed = res as EnrollmentVerificationFailed;
      expect(failed.stage, VerificationStage.stage2SectionAssignment);
      expect(failed.studentSection, '09');
      expect(failed.message, contains('Section 09'));
    });

    test('Stage 1 and Stage 2 both pass for enrolled student in assigned section', () async {
      final res = await verifier.verify(
        rawMatricId: ' 2210118 ',
        examId: 'exam-1',
        currentExamCourseCode: 'secj3033',
      );
      expect(res, isA<EnrollmentVerificationPassed>());
      final passed = res as EnrollmentVerificationPassed;
      expect(passed.matricId, '2210118');
      expect(passed.courseCode, 'SECJ3033');
      expect(passed.section, '01');
    });
  });

  group('Type 2 NTAG215 NDEF Payload Parser', () {
    test('extracts Matric ID from standard NFC Forum Well-Known Text record', () {
      final record = Ntag215PayloadParser.createTextRecord('a22ec0123', languageCode: 'en');
      expect(Ntag215PayloadParser.extractMatricId([record]), 'A22EC0123');
    });

    test('extracts Matric ID from NFC Forum Well-Known URI record', () {
      // Prefix 0x04 = "https://"
      final uriSuffix = 'seattap.utm.my/checkin?matric_id=2210482'.codeUnits;
      final record = RawNdefRecord(
        tnf: 0x01,
        type: Uint8List.fromList(const [0x55]), // 'U'
        payload: Uint8List.fromList([0x04, ...uriSuffix]),
      );
      expect(Ntag215PayloadParser.extractMatricId([record]), '2210482');
    });

    test('extracts Matric ID from raw Type 2 NTAG215 TLV user memory blocks', () {
      final ndefBytes = Ntag215PayloadParser.encodeNdefWireBytes(
        [Ntag215PayloadParser.createTextRecord('2210118')],
      );
      final tlvMemory = Uint8List.fromList([
        0x00, // NULL TLV padding byte
        0x03, // NDEF Message TLV tag
        ndefBytes.length,
        ...ndefBytes,
        0xFE, // Terminator TLV
        0x00,
        0x00,
      ]);
      expect(Ntag215PayloadParser.extractFromType2UserMemory(tlvMemory), '2210118');
    });

    test('returns null on empty or malformed payloads', () {
      final empty = RawNdefRecord(
        tnf: 0x00,
        type: Uint8List(0),
        payload: Uint8List(0),
      );
      expect(Ntag215PayloadParser.extractMatricId([empty]), isNull);
    });
  });

  group('CurrentExamRepository seat allocation, verification, swap, remove & check-out', () {
    late InMemoryCurrentExamRepository repo;

    setUp(() {
      repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
    });

    test('checkInStudent randomly allocates an unoccupied seat and rejects duplicate check-in',
        () async {
      const unoccupiedSeeds = {'B4', 'C2', 'D4', 'E3', 'F1', 'F3'};
      final seededRepo = InMemoryCurrentExamRepository.seededDemo(
        examId: 'exam-1',
        random: math.Random(7),
      );
      final first = await seededRepo.checkInStudent(examId: 'exam-1', rawMatricId: '2210118');
      expect(first, isA<CheckInSuccess>());
      final ok = first as CheckInSuccess;
      expect(ok.attendance.studentName, 'Nadia Azman');
      expect(unoccupiedSeeds, contains(ok.attendance.seatCode));
      expect(ok.session.noOfAttendees, 19);

      final second = await seededRepo.checkInStudent(examId: 'exam-1', rawMatricId: '2210118');
      expect(second, isA<CheckInAlreadyCheckedIn>());
      expect((second as CheckInAlreadyCheckedIn).attendance.seatCode, ok.attendance.seatCode);

      // Verify distinct random seeds distribute across different open seats
      final allocatedAcrossSeeds = <String>{};
      for (var seed = 0; seed < 25; seed++) {
        final r = InMemoryCurrentExamRepository.seededDemo(
          examId: 'exam-1',
          random: math.Random(seed),
        );
        final res = await r.checkInStudent(examId: 'exam-1', rawMatricId: '2210118');
        allocatedAcrossSeeds.add((res as CheckInSuccess).attendance.seatCode);
      }
      expect(allocatedAcrossSeeds.length, greaterThan(1));
    });

    test('checkInStudent returns CheckInHallFull when venue reaches full capacity', () async {
      // Seeded hall has 18 / 24 seats occupied; check in all 6 remaining absentees.
      const remaining = ['2210118', '2210409', '2210527', '2210684', '2210790', '2210876'];
      for (final m in remaining) {
        final r = await repo.checkInStudent(examId: 'exam-1', rawMatricId: m);
        expect(r, isA<CheckInSuccess>());
      }

      // Remove and re-test capacity full with an extra enrolled student in a 1x1 venue.
      const tinyVenue = Venue(hall: 'Mini', building: 'N28', row: 1, column: 1, aisle: 0);
      final tinyRepo = InMemoryCurrentExamRepository(
        sessions: {
          'tiny': ExamSessionInfo(
            examId: 'tiny',
            code: 'SECJ3033',
            courseName: 'MAP',
            building: 'N28',
            hall: 'Mini',
            sections: const ['01'],
            invigilators: const ['u1'],
            noOfAttendees: 0,
            startTime: DateTime(2026, 12, 8, 9),
            endTime: DateTime(2026, 12, 8, 11),
            venue: tinyVenue,
          ),
        },
        students: const {
          'S1': Student(matricId: 'S1', name: 'One', phoneNo: ''),
          'S2': Student(matricId: 'S2', name: 'Two', phoneNo: ''),
        },
        enrollments: const [
          Enrollment(matricId: 'S1', code: 'SECJ3033', section: '01'),
          Enrollment(matricId: 'S2', code: 'SECJ3033', section: '01'),
        ],
      );
      expect(
        await tinyRepo.checkInStudent(examId: 'tiny', rawMatricId: 'S1'),
        isA<CheckInSuccess>(),
      );
      expect(
        await tinyRepo.checkInStudent(examId: 'tiny', rawMatricId: 'S2'),
        isA<CheckInHallFull>(),
      );
    });

    test('verifySeat distinguishes Matched, Mismatched, and Student Not Found', () async {
      // Seat B2 is occupied by Aina Sofea (2210482); Seat B3 by Daniel Lim (2210915).
      final matched = await repo.verifySeat(
        examId: 'exam-1',
        seatCode: 'B2',
        rawMatricId: '2210482',
      );
      expect(matched, isA<VerifySeatMatched>());
      expect((matched as VerifySeatMatched).attendance.isVerified, isTrue);

      final mismatched = await repo.verifySeat(
        examId: 'exam-1',
        seatCode: 'B2',
        rawMatricId: '2210915',
      );
      expect(mismatched, isA<VerifySeatMismatched>());

      final notFound = await repo.verifySeat(
        examId: 'exam-1',
        seatCode: 'B2',
        rawMatricId: '2210118', // absentee (not checked in)
      );
      expect(notFound, isA<VerifySeatStudentNotFound>());
    });

    test('swapSeats handles both 2-occupied swaps and 1-occupied moves to empty seat', () async {
      final twoSwap = await repo.swapSeats(examId: 'exam-1', seatA: 'B2', seatB: 'B3');
      expect(twoSwap.occupantAfterSeatA?.studentName, 'Daniel Lim');
      expect(twoSwap.occupantAfterSeatB?.studentName, 'Aina Sofea');

      final moveEmpty = await repo.swapSeats(examId: 'exam-1', seatA: 'B3', seatB: 'B4');
      expect(moveEmpty.occupantAfterSeatA, isNull);
      expect(moveEmpty.occupantAfterSeatB?.studentName, 'Aina Sofea');
    });

    test('removeStudentFromSeat clears seat and checkOutStudent records submission', () async {
      final outOk = await repo.checkOutStudent(examId: 'exam-1', rawMatricId: '2210482');
      expect(outOk, isA<CheckOutSuccess>());
      expect((outOk as CheckOutSuccess).attendance.isCheckedOut, isTrue);

      final outDup = await repo.checkOutStudent(examId: 'exam-1', rawMatricId: '2210482');
      expect(outDup, isA<CheckOutAlreadyCheckedOut>());

      final outMissing = await repo.checkOutStudent(examId: 'exam-1', rawMatricId: '2210118');
      expect(outMissing, isA<CheckOutStudentNotFound>());

      final removed = await repo.removeStudentFromSeat(examId: 'exam-1', seatCode: 'B2');
      expect(removed.clearedSeatCode, 'B2');
      expect(removed.remainingCheckedIn, 18);

      // Re-scanning an already checked-in student whose seat was cleared assigns
      // a new seat without double-counting attendance.
      final reassigned = await repo.checkInStudent(examId: 'exam-1', rawMatricId: '2210482');
      expect(reassigned, isA<CheckInSuccess>());
      expect((reassigned as CheckInSuccess).attendance.seatCode, isNotEmpty);
      expect(reassigned.session.noOfAttendees, 18);
    });
  });

  group('WhatsApp URL formatting', () {
    test('normalizes international and local Malaysian phone numbers', () {
      expect(ExternalLauncherService.normalizeWhatsAppPhone('+60 12-345 6781'), '60123456781');
      expect(ExternalLauncherService.normalizeWhatsAppPhone('017-892 3104'), '60178923104');
      final url = ExternalLauncherService.buildAbsenteeWhatsAppUrl(
        phone: '+60 12-345 6781',
        studentName: 'Nadia Azman',
        courseCode: 'SECJ3033',
        venue: 'Exam Hall A',
      );
      expect(url, startsWith('https://wa.me/60123456781?text='));
      expect(url, contains('SECJ3033'));
    });
  });

  group('SoundCue playback volumes', () {
    test('all SoundCue tones share a unified consistent playback volume', () {
      for (final cue in SoundCue.values) {
        expect(cue.defaultVolume, SoundCue.unifiedVolume);
      }
      expect(SoundCue.unifiedVolume, 0.85);
    });
  });
}
