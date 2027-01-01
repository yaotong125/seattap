import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import 'enrollment_verification_service.dart';
import 'flyer_chat_mapper.dart';
import 'seat_map_utils.dart';
import 'sprint2_models.dart';

// Typed action outcomes

sealed class CheckInOutcome {
  const CheckInOutcome();
}

class CheckInSuccess extends CheckInOutcome {
  const CheckInSuccess({required this.attendance, required this.session});
  final ExamAttendance attendance;
  final ExamSessionInfo session;
}

class CheckInAlreadyCheckedIn extends CheckInOutcome {
  const CheckInAlreadyCheckedIn({required this.attendance});
  final ExamAttendance attendance;
}

class CheckInInfoMismatched extends CheckInOutcome {
  const CheckInInfoMismatched({
    required this.stage,
    required this.matricId,
    required this.message,
    this.studentSection,
  });
  final VerificationStage stage;
  final String matricId;
  final String message;
  final String? studentSection;
}

class CheckInHallFull extends CheckInOutcome {
  const CheckInHallFull({required this.matricId, required this.venueDisplay});
  final String matricId;
  final String venueDisplay;
}

sealed class CheckOutOutcome {
  const CheckOutOutcome();
}

class CheckOutSuccess extends CheckOutOutcome {
  const CheckOutSuccess({required this.attendance});
  final ExamAttendance attendance;
}

class CheckOutAlreadyCheckedOut extends CheckOutOutcome {
  const CheckOutAlreadyCheckedOut({required this.attendance});
  final ExamAttendance attendance;
}

class CheckOutStudentNotFound extends CheckOutOutcome {
  const CheckOutStudentNotFound({required this.matricId});
  final String matricId;
}

sealed class VerifySeatOutcome {
  const VerifySeatOutcome();
}

class VerifySeatMatched extends VerifySeatOutcome {
  const VerifySeatMatched({required this.attendance});
  final ExamAttendance attendance;
}

class VerifySeatMismatched extends VerifySeatOutcome {
  const VerifySeatMismatched({
    required this.seatCode,
    required this.expected,
    required this.scannedMatricId,
    this.scannedStudentName,
  });
  final String seatCode;
  final ExamAttendance expected;
  final String scannedMatricId;
  final String? scannedStudentName;
}

class VerifySeatStudentNotFound extends VerifySeatOutcome {
  const VerifySeatStudentNotFound({
    required this.seatCode,
    required this.scannedMatricId,
  });
  final String seatCode;
  final String scannedMatricId;
}

class SwapSeatsResult {
  const SwapSeatsResult({
    required this.seatA,
    required this.seatB,
    this.occupantAfterSeatA,
    this.occupantAfterSeatB,
  });
  final String seatA;
  final String seatB;
  final ExamAttendance? occupantAfterSeatA;
  final ExamAttendance? occupantAfterSeatB;
}

class RemoveSeatResult {
  const RemoveSeatResult({
    required this.clearedSeatCode,
    required this.removedAttendance,
    required this.remainingCheckedIn,
    required this.totalCapacity,
  });
  final String clearedSeatCode;
  final ExamAttendance removedAttendance;
  final int remainingCheckedIn;
  final int totalCapacity;
}

/// Pair of target seat and enrolled student for manual seat allocation.
class ManualSeatAssignment {
  const ManualSeatAssignment({
    required this.seatCode,
    required this.student,
    required this.section,
  });

  final String seatCode;
  final Student student;
  final String section;
}

class AssignSeatsResult {
  const AssignSeatsResult({
    required this.assignedPlans,
    required this.totalPlanned,
    required this.totalCapacity,
  });

  final List<SeatPlanEntry> assignedPlans;
  final int totalPlanned;
  final int totalCapacity;
}

class BatchRemoveSeatsResult {
  const BatchRemoveSeatsResult({
    required this.removedPlans,
    required this.remainingPlanned,
    required this.totalCapacity,
  });

  final List<SeatPlanEntry> removedPlans;
  final int remainingPlanned;
  final int totalCapacity;
}

/// Server-side attendance counts produced by Firestore `count()` aggregations
/// without downloading full student/enrollment document lists.
class ExamAttendanceCounts {
  const ExamAttendanceCounts({
    required this.overallPresent,
    required this.overallEnrolled,
    required this.presentBySection,
    required this.enrolledBySection,
  });

  final int overallPresent;
  final int overallEnrolled;
  final Map<String, int> presentBySection;
  final Map<String, int> enrolledBySection;

  int get overallAbsent =>
      (overallEnrolled - overallPresent).clamp(0, overallEnrolled);
}

// Repository contract

abstract class CurrentExamRepository {
  Stream<ExamSessionInfo?> watchSession(String examId);
  Stream<List<ExamAttendance>> watchAttendances(String examId);
  Stream<List<SeatPlanEntry>> watchSeatPlans(String examId);
  Future<List<EnrolledStudentEntry>> fetchEnrolledRoster(ExamSessionInfo session);
  Future<ExamAttendanceCounts> fetchAttendanceAggregations(ExamSessionInfo session);

  Future<CheckInOutcome> checkInStudent({
    required String examId,
    required String rawMatricId,
    bool randomSeatAssignment = true,
  });

  Future<CheckOutOutcome> checkOutStudent({
    required String examId,
    required String rawMatricId,
  });

  Future<VerifySeatOutcome> verifySeat({
    required String examId,
    required String seatCode,
    required String rawMatricId,
  });

  Future<SwapSeatsResult> swapSeats({
    required String examId,
    required String seatA,
    required String seatB,
  });

  Future<RemoveSeatResult> removeStudentFromSeat({
    required String examId,
    required String seatCode,
  });

  Future<AssignSeatsResult> assignSeatsManually({
    required String examId,
    required List<ManualSeatAssignment> assignments,
  });

  Future<BatchRemoveSeatsResult> removeStudentsFromSeats({
    required String examId,
    required List<String> seatCodes,
  });

  Stream<List<ChatMessage>> watchMessages(String examId, {int limit = 30});

  Future<List<ChatMessage>> fetchOlderMessages({
    required String examId,
    required DateTime beforeSentAt,
    int limit = 30,
  });

  Future<void> sendMessage({
    required String examId,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String text,
    ExamChatMessageKind kind = ExamChatMessageKind.text,
    String? attachmentUrl,
    String? fileName,
    int? fileSize,
    String? mimeType,
    double? width,
    double? height,
  });
}

// In-memory repository used by unit/widget tests

class InMemoryCurrentExamRepository implements CurrentExamRepository, EnrollmentLookupDataSource {
  InMemoryCurrentExamRepository({
    required Map<String, ExamSessionInfo> sessions,
    required Map<String, Student> students,
    required List<Enrollment> enrollments,
    Map<String, List<ExamAttendance>>? initialAttendances,
    Map<String, List<SeatPlanEntry>>? initialSeatPlans,
    Map<String, List<ChatMessage>>? initialMessages,
    DateTime Function()? clock,
    math.Random? random,
  })  : _sessions = Map.of(sessions),
        _students = Map.of(students),
        _enrollments = List.of(enrollments),
        _clock = clock ?? DateTime.now,
        _random = random ?? math.Random() {
    for (final entry in (initialAttendances ?? const <String, List<ExamAttendance>>{}).entries) {
      _attendances[entry.key] = List.of(entry.value);
    }
    for (final entry in (initialSeatPlans ?? const <String, List<SeatPlanEntry>>{}).entries) {
      _seatPlans[entry.key] = List.of(entry.value);
    }
    for (final entry in (initialMessages ?? const <String, List<ChatMessage>>{}).entries) {
      _messages[entry.key] = List.of(entry.value);
    }
  }

  final Map<String, ExamSessionInfo> _sessions;
  final Map<String, Student> _students;
  final List<Enrollment> _enrollments;
  final DateTime Function() _clock;
  final math.Random _random;

  final Map<String, List<ExamAttendance>> _attendances = {};
  final Map<String, List<SeatPlanEntry>> _seatPlans = {};
  final Map<String, List<ChatMessage>> _messages = {};

  final _sessionCtrl = StreamController<void>.broadcast();
  final _attendanceCtrl = StreamController<void>.broadcast();
  final _seatPlanCtrl = StreamController<void>.broadcast();
  final _messageCtrl = StreamController<void>.broadcast();

  late final EnrollmentVerificationService _verifier = EnrollmentVerificationService(this);

  /// Seeded in-memory fixture for tests (18/24 checked in across Sections 01–03).
  factory InMemoryCurrentExamRepository.seededDemo({
    String examId = 'mock-ongoing-1',
    math.Random? random,
  }) {
    final now = DateTime.now();
    const courseCode = 'SECJ3033';
    const venue = Venue(
      hall: 'Exam Hall A',
      building: 'N28A',
      row: 6,
      column: 4,
      aisle: 2,
    );

    const presentSeeds = <(String seat, String name, String matric, String sec, String phone)>[
      ('A1', 'Farah Nabila', '2210104', '01', '+60 12-310 1104'),
      ('A2', 'Hafiz Rahman', '2210219', '01', '+60 12-310 1219'),
      ('A3', 'Mei Ling Tan', '2210331', '01', '+60 12-310 1331'),
      ('A4', 'Arjun Nair', '2210412', '01', '+60 12-310 1412'),
      ('B1', 'Nurul Iman', '2210455', '01', '+60 12-310 1455'),
      ('B2', 'Aina Sofea', '2210482', '01', '+60 12-310 1482'),
      ('B3', 'Daniel Lim', '2210915', '01', '+60 12-310 1915'),
      ('C1', 'Siti Hajar', '2210508', '02', '+60 17-410 1508'),
      ('C3', 'Kevin Wong', '2210611', '02', '+60 17-410 1611'),
      ('C4', 'Zainab Ali', '2210690', '02', '+60 17-410 1690'),
      ('D1', 'Ryan Goh', '2210722', '02', '+60 17-410 1722'),
      ('D2', 'Priya Devi', '2210754', '02', '+60 17-410 1754'),
      ('D3', 'Amirul Hakim', '2210801', '02', '+60 17-410 1801'),
      ('E1', 'Chloe Teo', '2210843', '03', '+60 19-510 1843'),
      ('E2', 'Irfan Zaki', '2210889', '03', '+60 19-510 1889'),
      ('E4', 'Lina Chong', '2210940', '03', '+60 19-510 1940'),
      ('F2', 'Adam Yusuf', '2210962', '03', '+60 19-510 1962'),
      ('F4', 'Hannah Lee', '2210998', '03', '+60 19-510 1998'),
    ];

    const absenteeSeeds = <(String name, String matric, String sec, String phone)>[
      ('Nadia Azman', '2210118', '01', '+60 12-345 6781'),
      ('Jason Lim', '2210409', '02', '+60 17-892 3104'),
      ('Aisyah Karim', '2210527', '02', '+60 19-410 8823'),
      ('Vikram Rao', '2210684', '03', '+60 16-773 2095'),
      ('Rachel Ong', '2210790', '03', '+60 11-2340 5519'),
      ('Danish Haikal', '2210876', '03', '+60 13-609 4472'),
    ];

    final students = <String, Student>{};
    final enrollments = <Enrollment>[];
    final attendances = <ExamAttendance>[];

    for (var i = 0; i < presentSeeds.length; i++) {
      final (seat, name, matric, sec, phone) = presentSeeds[i];
      students[matric] = Student(matricId: matric, name: name, phoneNo: phone);
      enrollments.add(Enrollment(matricId: matric, code: courseCode, section: sec));
      attendances.add(
        ExamAttendance(
          matricId: matric,
          studentName: name,
          section: sec,
          seatCode: seat,
          checkedInAt: now.subtract(Duration(minutes: 25 - i)),
        ),
      );
    }

    for (final (name, matric, sec, phone) in absenteeSeeds) {
      students[matric] = Student(matricId: matric, name: name, phoneNo: phone);
      enrollments.add(Enrollment(matricId: matric, code: courseCode, section: sec));
    }

    // Extra student enrolled in SECJ3033 Section 09 (fails Stage 2 section check)
    students['2210999'] = const Student(
      matricId: '2210999',
      name: 'Syafiq Kamarul',
      phoneNo: '+60 14-220 9999',
    );
    enrollments.add(const Enrollment(matricId: '2210999', code: courseCode, section: '09'));

    // Extra student enrolled in SECR2043 only (fails Stage 1 course check)
    students['2210001'] = const Student(
      matricId: '2210001',
      name: 'Melissa Khoo',
      phoneNo: '+60 12-900 0001',
    );
    enrollments.add(const Enrollment(matricId: '2210001', code: 'SECR2043', section: '01'));

    final session = ExamSessionInfo(
      examId: examId,
      code: courseCode,
      courseName: 'Mobile Application Programming',
      building: venue.building,
      hall: venue.hall,
      sections: const ['01', '02', '03'],
      invigilators: const ['mock-invigilator', 'inv-2', 'inv-3'],
      noOfAttendees: attendances.length,
      startTime: now.subtract(const Duration(minutes: 30)),
      endTime: now.add(const Duration(hours: 2)),
      venue: venue,
    );

    final initialMessages = <ChatMessage>[
      ChatMessage(
        id: 'm1',
        senderId: 'chief-1',
        senderName: 'Dr. Razak (Chief)',
        text: 'Paper distribution is complete. Please scan any late arrivals at the door.',
        sentAt: now.subtract(const Duration(minutes: 22)),
      ),
      ChatMessage(
        id: 'm1b',
        senderId: 'chief-1',
        senderName: 'Dr. Razak (Chief)',
        text: 'Remind students to place their matric cards on the desk corner.',
        sentAt: now.subtract(const Duration(minutes: 21)),
      ),
      ChatMessage(
        id: 'm2',
        senderId: 'inv-2',
        senderName: 'Ms. Joanne',
        text: 'Section 03 still has 3 absentees. I am checking the Attendance screen now.',
        sentAt: now.subtract(const Duration(minutes: 10)),
      ),
    ];

    return InMemoryCurrentExamRepository(
      sessions: {examId: session},
      students: students,
      enrollments: enrollments,
      initialAttendances: {examId: attendances},
      initialMessages: {examId: initialMessages},
      random: random,
    );
  }

  @override
  Future<List<String>> fetchCourseCodesByMatricId(String matricId) async {
    final norm = matricId.trim().toUpperCase();
    return _enrollments
        .where((e) => e.matricId == norm)
        .map((e) => e.code)
        .toList();
  }

  @override
  Future<String?> fetchSectionForMatricAndCourse({
    required String matricId,
    required String courseCode,
  }) async {
    final normMatric = matricId.trim().toUpperCase();
    final normCode = courseCode.trim().toUpperCase();
    for (final e in _enrollments) {
      if (e.matricId == normMatric && e.code == normCode) {
        return e.section;
      }
    }
    return null;
  }

  @override
  Future<List<String>> fetchExamSections({
    required String examId,
    required String courseCode,
  }) async {
    return _sessions[examId]?.sections ?? const [];
  }

  @override
  Stream<ExamSessionInfo?> watchSession(String examId) async* {
    yield _currentSession(examId);
    await for (final _ in _sessionCtrl.stream) {
      yield _currentSession(examId);
    }
  }

  ExamSessionInfo? _currentSession(String examId) {
    final base = _sessions[examId];
    if (base == null) return null;
    final count = (_attendances[examId] ?? const []).length;
    return ExamSessionInfo(
      examId: base.examId,
      code: base.code,
      courseCodes: base.courseCodes,
      courseName: base.courseName,
      building: base.building,
      hall: base.hall,
      sections: base.sections,
      invigilators: base.invigilators,
      noOfAttendees: count,
      startTime: base.startTime,
      endTime: base.endTime,
      venue: base.venue,
    );
  }

  @override
  Stream<List<ExamAttendance>> watchAttendances(String examId) async* {
    yield List.unmodifiable(_attendances[examId] ?? const []);
    await for (final _ in _attendanceCtrl.stream) {
      yield List.unmodifiable(_attendances[examId] ?? const []);
    }
  }

  @override
  Stream<List<SeatPlanEntry>> watchSeatPlans(String examId) async* {
    yield List.unmodifiable(_seatPlans[examId] ?? const []);
    await for (final _ in _seatPlanCtrl.stream) {
      yield List.unmodifiable(_seatPlans[examId] ?? const []);
    }
  }

  @override
  Future<List<EnrolledStudentEntry>> fetchEnrolledRoster(ExamSessionInfo session) async {
    final allowedCodes = session.effectiveCourseCodes.toSet();
    final allowedSections = session.sections.map(normalizeSectionCode).toSet();
    final acceptsAll = allowedSections.isEmpty || allowedSections.contains('ALL');
    final entries = <EnrolledStudentEntry>[];
    for (final e in _enrollments) {
      if (allowedCodes.contains(e.code.toUpperCase()) &&
          (acceptsAll || allowedSections.contains(e.section))) {
        final student = _students[e.matricId] ??
            Student(matricId: e.matricId, name: e.matricId, phoneNo: '');
        entries.add(EnrolledStudentEntry(student: student, section: e.section));
      }
    }
    entries.sort((a, b) => a.student.name.compareTo(b.student.name));
    return entries;
  }

  @override
  Future<ExamAttendanceCounts> fetchAttendanceAggregations(ExamSessionInfo session) async {
    final allowedCodes = session.effectiveCourseCodes.toSet();
    final rawAllowedSections = session.sections
        .map(normalizeSectionCode)
        .where((s) => s.isNotEmpty)
        .toSet();
    final acceptsAll = rawAllowedSections.isEmpty || rawAllowedSections.contains('ALL');
    final concreteSections = rawAllowedSections.where((s) => s != 'ALL').toSet();

    final matchingEnrollments = _enrollments.where((e) =>
        allowedCodes.contains(e.code.toUpperCase()) &&
        (acceptsAll || concreteSections.contains(e.section)));

    final enrolledBySection = <String, int>{
      for (final s in concreteSections) s: 0,
    };
    var overallEnrolled = 0;
    for (final e in matchingEnrollments) {
      overallEnrolled++;
      if (e.section.isNotEmpty) {
        enrolledBySection[e.section] = (enrolledBySection[e.section] ?? 0) + 1;
      }
    }

    final attendances = _attendances[session.examId] ?? const <ExamAttendance>[];
    final presentBySection = <String, int>{
      for (final s in enrolledBySection.keys) s: 0,
    };
    for (final a in attendances) {
      if (a.section.isNotEmpty) {
        presentBySection[a.section] = (presentBySection[a.section] ?? 0) + 1;
      }
    }

    return ExamAttendanceCounts(
      overallPresent: attendances.length,
      overallEnrolled: overallEnrolled,
      presentBySection: presentBySection,
      enrolledBySection: enrolledBySection,
    );
  }

  @override
  Future<CheckInOutcome> checkInStudent({
    required String examId,
    required String rawMatricId,
    bool randomSeatAssignment = true,
  }) async {
    final session = _currentSession(examId);
    final matricId = rawMatricId.trim().toUpperCase();
    if (session == null) {
      return CheckInInfoMismatched(
        stage: VerificationStage.stage1CourseEnrollment,
        matricId: matricId,
        message: 'Exam session could not be found.',
      );
    }

    final verification = await _verifier.verify(
      rawMatricId: matricId,
      examId: examId,
      currentExamCourseCode: session.code,
      examCourseCodes: session.effectiveCourseCodes,
      examVenueLabel: session.hallDisplay,
    );

    if (verification is EnrollmentVerificationFailed) {
      return CheckInInfoMismatched(
        stage: verification.stage,
        matricId: verification.matricId,
        message: verification.message,
        studentSection: verification.studentSection,
      );
    }

    final passed = verification as EnrollmentVerificationPassed;
    final list = _attendances.putIfAbsent(examId, () => []);
    final existingIdx = list.indexWhere((a) => a.matricId == passed.matricId);
    if (existingIdx != -1 && list[existingIdx].seatCode.isNotEmpty) {
      return CheckInAlreadyCheckedIn(attendance: list[existingIdx]);
    }

    final occupiedSeats = list
        .map((a) => a.seatCode)
        .where((s) => s.isNotEmpty)
        .toSet();
    final allSeats = session.venue.generateSeatCodes();
    final plans = _seatPlans[examId] ?? const <SeatPlanEntry>[];
    String? plannedSeat;
    final reservedForOthers = <String>{};
    if (!randomSeatAssignment) {
      for (final p in plans) {
        if (p.matricId == passed.matricId) {
          plannedSeat = p.seatCode;
        } else {
          reservedForOthers.add(p.seatCode);
        }
      }
    }
    final assignedSeat = RandomSeatAllocator.pickSeatForCheckIn(
      allSeats: allSeats,
      occupiedSeats: occupiedSeats,
      randomize: randomSeatAssignment,
      plannedSeatForStudent: plannedSeat,
      reservedSeatsForOthers: reservedForOthers,
      random: _random,
    );

    if (assignedSeat == null) {
      return CheckInHallFull(matricId: passed.matricId, venueDisplay: session.hallDisplay);
    }

    final ExamAttendance record;
    if (existingIdx != -1) {
      // Student is already checked in (their seat was cleared via Remove):
      // reassign a seat without double-counting attendance.
      record = list[existingIdx].copyWith(seatCode: assignedSeat);
      list[existingIdx] = record;
    } else {
      final student = _students[passed.matricId];
      record = ExamAttendance(
        matricId: passed.matricId,
        studentName: (student != null && student.name.isNotEmpty) ? student.name : passed.matricId,
        section: passed.section,
        seatCode: assignedSeat,
        checkedInAt: _clock(),
      );
      list.add(record);
    }

    _attendanceCtrl.add(null);
    _sessionCtrl.add(null);

    return CheckInSuccess(attendance: record, session: _currentSession(examId)!);
  }

  @override
  Future<CheckOutOutcome> checkOutStudent({
    required String examId,
    required String rawMatricId,
  }) async {
    final matricId = rawMatricId.trim().toUpperCase();
    final list = _attendances[examId] ?? [];
    final idx = list.indexWhere((a) => a.matricId == matricId);
    if (idx == -1) {
      return CheckOutStudentNotFound(matricId: matricId);
    }
    final current = list[idx];
    if (current.isCheckedOut) {
      return CheckOutAlreadyCheckedOut(attendance: current);
    }
    final updated = current.copyWith(
      status: AttendanceStatus.checkedOut,
      checkedOutAt: _clock(),
    );
    list[idx] = updated;
    _attendanceCtrl.add(null);
    return CheckOutSuccess(attendance: updated);
  }

  @override
  Future<VerifySeatOutcome> verifySeat({
    required String examId,
    required String seatCode,
    required String rawMatricId,
  }) async {
    final matricId = rawMatricId.trim().toUpperCase();
    final normSeat = seatCode.trim().toUpperCase();
    final list = _attendances[examId] ?? [];

    final seatIdx = list.indexWhere((a) => a.seatCode == normSeat);
    if (seatIdx == -1) {
      return VerifySeatStudentNotFound(seatCode: normSeat, scannedMatricId: matricId);
    }
    final expected = list[seatIdx];

    if (expected.matricId == matricId) {
      final updated = expected.copyWith(isVerified: true, verifiedAt: _clock());
      list[seatIdx] = updated;
      _attendanceCtrl.add(null);
      return VerifySeatMatched(attendance: updated);
    }

    final scannedIdx = list.indexWhere((a) => a.matricId == matricId);
    if (scannedIdx == -1) {
      return VerifySeatStudentNotFound(seatCode: normSeat, scannedMatricId: matricId);
    }

    return VerifySeatMismatched(
      seatCode: normSeat,
      expected: expected,
      scannedMatricId: matricId,
      scannedStudentName: list[scannedIdx].studentName,
    );
  }

  @override
  Future<SwapSeatsResult> swapSeats({
    required String examId,
    required String seatA,
    required String seatB,
  }) async {
    final normA = seatA.trim().toUpperCase();
    final normB = seatB.trim().toUpperCase();
    final list = _attendances[examId] ?? [];

    final idxA = list.indexWhere((a) => a.seatCode == normA);
    final idxB = list.indexWhere((a) => a.seatCode == normB);

    ExamAttendance? updatedAtA;
    ExamAttendance? updatedAtB;

    if (idxA != -1 && idxB != -1) {
      final movedToB = list[idxA].copyWith(seatCode: normB);
      final movedToA = list[idxB].copyWith(seatCode: normA);
      list[idxA] = movedToB;
      list[idxB] = movedToA;
      updatedAtA = movedToA;
      updatedAtB = movedToB;
    } else if (idxA != -1) {
      final movedToB = list[idxA].copyWith(seatCode: normB);
      list[idxA] = movedToB;
      updatedAtB = movedToB;
    } else if (idxB != -1) {
      final movedToA = list[idxB].copyWith(seatCode: normA);
      list[idxB] = movedToA;
      updatedAtA = movedToA;
    }

    _attendanceCtrl.add(null);
    return SwapSeatsResult(
      seatA: normA,
      seatB: normB,
      occupantAfterSeatA: updatedAtA,
      occupantAfterSeatB: updatedAtB,
    );
  }

  @override
  Future<RemoveSeatResult> removeStudentFromSeat({
    required String examId,
    required String seatCode,
  }) async {
    final normSeat = seatCode.trim().toUpperCase();
    final list = _attendances[examId] ?? [];
    final idx = list.indexWhere((a) => a.seatCode == normSeat);
    if (idx == -1) {
      throw StateError('No student is currently allocated to seat $normSeat.');
    }
    final removed = list[idx];
    // Preserve the student's check-in record and only clear their seat allocation
    // so attendance / checkedIn counts do not drop when removing a seat.
    list[idx] = removed.copyWith(seatCode: '');
    _attendanceCtrl.add(null);
    _sessionCtrl.add(null);
    final cap = _sessions[examId]?.totalCapacity ?? 24;
    return RemoveSeatResult(
      clearedSeatCode: normSeat,
      removedAttendance: removed,
      remainingCheckedIn: list.length,
      totalCapacity: cap,
    );
  }

  @override
  Future<AssignSeatsResult> assignSeatsManually({
    required String examId,
    required List<ManualSeatAssignment> assignments,
  }) async {
    if (assignments.isEmpty) {
      throw StateError('Select at least one seat and student to assign.');
    }
    final planList = _seatPlans.putIfAbsent(examId, () => []);
    final plannedSeats = planList.map((p) => RandomSeatAllocator.normalizeSeatCode(p.seatCode)).toSet();
    final plannedMatrics = planList.map((p) => p.matricId.trim().toUpperCase()).toSet();

    final created = <SeatPlanEntry>[];
    final now = _clock();
    for (final item in assignments) {
      final normSeat = RandomSeatAllocator.normalizeSeatCode(item.seatCode);
      final normMatric = item.student.matricId.trim().toUpperCase();
      if (plannedSeats.contains(normSeat)) {
        throw StateError('Seat $normSeat is already assigned in the plan.');
      }
      if (plannedMatrics.contains(normMatric)) {
        throw StateError('${item.student.name} ($normMatric) is already assigned a seat in the plan.');
      }
      plannedSeats.add(normSeat);
      plannedMatrics.add(normMatric);
      created.add(
        SeatPlanEntry(
          matricId: normMatric,
          studentName: item.student.name.isNotEmpty ? item.student.name : normMatric,
          section: normalizeSectionCode(item.section),
          seatCode: normSeat,
          assignedAt: now,
        ),
      );
    }

    planList.addAll(created);
    _seatPlanCtrl.add(null);

    return AssignSeatsResult(
      assignedPlans: created,
      totalPlanned: planList.length,
      totalCapacity: _sessions[examId]?.totalCapacity ?? 24,
    );
  }

  @override
  Future<BatchRemoveSeatsResult> removeStudentsFromSeats({
    required String examId,
    required List<String> seatCodes,
  }) async {
    final targets = seatCodes
        .map(RandomSeatAllocator.normalizeSeatCode)
        .where((s) => s.isNotEmpty)
        .toSet();
    if (targets.isEmpty) {
      throw StateError('Select at least one occupied seat to remove.');
    }
    final planList = _seatPlans[examId] ?? [];
    final removed = <SeatPlanEntry>[];
    planList.removeWhere((p) {
      final match = targets.contains(RandomSeatAllocator.normalizeSeatCode(p.seatCode));
      if (match) removed.add(p);
      return match;
    });
    if (removed.isEmpty) {
      throw StateError('No students are currently assigned to the selected seats in the plan.');
    }
    _seatPlanCtrl.add(null);
    return BatchRemoveSeatsResult(
      removedPlans: removed,
      remainingPlanned: planList.length,
      totalCapacity: _sessions[examId]?.totalCapacity ?? 24,
    );
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String examId, {int limit = 30}) async* {
    List<ChatMessage> sliceLatest() {
      final all = List<ChatMessage>.of(_messages[examId] ?? const [])
        ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
      if (all.length <= limit) return List.unmodifiable(all);
      return List.unmodifiable(all.sublist(all.length - limit));
    }

    yield sliceLatest();
    await for (final _ in _messageCtrl.stream) {
      yield sliceLatest();
    }
  }

  @override
  Future<List<ChatMessage>> fetchOlderMessages({
    required String examId,
    required DateTime beforeSentAt,
    int limit = 30,
  }) async {
    final older = (_messages[examId] ?? const <ChatMessage>[])
        .where((m) => m.sentAt.isBefore(beforeSentAt))
        .toList()
      ..sort((a, b) => b.sentAt.compareTo(a.sentAt));
    final page = older.take(limit).toList().reversed.toList();
    return List.unmodifiable(page);
  }

  @override
  Future<void> sendMessage({
    required String examId,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String text,
    ExamChatMessageKind kind = ExamChatMessageKind.text,
    String? attachmentUrl,
    String? fileName,
    int? fileSize,
    String? mimeType,
    double? width,
    double? height,
  }) async {
    final clean = text.trim();
    if (kind == ExamChatMessageKind.text && clean.isEmpty) return;
    if (kind != ExamChatMessageKind.text &&
        (attachmentUrl == null || attachmentUrl.trim().isEmpty)) {
      return;
    }
    final list = _messages.putIfAbsent(examId, () => []);
    list.add(
      ChatMessage(
        id: 'msg-${list.length + 1}-${_clock().millisecondsSinceEpoch}',
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        text: clean,
        sentAt: _clock(),
        kind: kind,
        attachmentUrl: attachmentUrl,
        fileName: fileName,
        fileSize: fileSize,
        mimeType: mimeType,
        width: width,
        height: height,
      ),
    );
    _messageCtrl.add(null);
  }
}

// Cloud Firestore repository

class FirestoreEnrollmentLookupDataSource
    implements EnrollmentLookupDataSource, EnrollmentCountDataSource {
  const FirestoreEnrollmentLookupDataSource(this._db);

  final FirebaseFirestore _db;

  @override
  Future<bool> hasEnrollmentForAnyCourse({
    required String matricId,
    required List<String> courseCodes,
  }) async {
    final norm = matricId.trim().toUpperCase();
    final codes = courseCodes
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toList();
    if (norm.isEmpty || codes.isEmpty) return false;

    final primaryQuery = _db.collection('enrollments').where('matric_id', isEqualTo: norm);
    final q1 = codes.length == 1
        ? primaryQuery.where('code', isEqualTo: codes.first)
        : primaryQuery.where('code', whereIn: codes.take(30).toList());
    final snap1 = await q1.count().get();
    if ((snap1.count ?? 0) > 0) return true;

    // Fallback for legacy manual docs using camelCase `matricId`
    final altQuery = _db.collection('enrollments').where('matricId', isEqualTo: norm);
    final q2 = codes.length == 1
        ? altQuery.where('code', isEqualTo: codes.first)
        : altQuery.where('code', whereIn: codes.take(30).toList());
    final snap2 = await q2.count().get();
    return (snap2.count ?? 0) > 0;
  }

  @override
  Future<List<String>> fetchCourseCodesByMatricId(String matricId) async {
    final norm = matricId.trim().toUpperCase();
    final snap = await _db
        .collection('enrollments')
        .where('matric_id', isEqualTo: norm)
        .get();
    if (snap.docs.isNotEmpty) {
      return snap.docs
          .map((d) => Enrollment.fromMap(d.data()).code)
          .where((c) => c.isNotEmpty)
          .toList();
    }
    // Fallback if field was named `matricId` in manual entry
    final alt = await _db
        .collection('enrollments')
        .where('matricId', isEqualTo: norm)
        .get();
    return alt.docs
        .map((d) => Enrollment.fromMap(d.data()).code)
        .where((c) => c.isNotEmpty)
        .toList();
  }

  @override
  Future<String?> fetchSectionForMatricAndCourse({
    required String matricId,
    required String courseCode,
  }) async {
    final normMatric = matricId.trim().toUpperCase();
    final normCode = courseCode.trim().toUpperCase();

    // Fast path: deterministic composite PK doc ID `{matric_id}_{code}`
    final directDoc = await _db.collection('enrollments').doc('${normMatric}_$normCode').get();
    if (directDoc.exists && directDoc.data() != null) {
      return Enrollment.fromMap(directDoc.data()!).section;
    }

    // Query path: supports auto-ID enrollment documents as well
    final query = await _db
        .collection('enrollments')
        .where('matric_id', isEqualTo: normMatric)
        .get();
    for (final doc in query.docs) {
      final parsed = Enrollment.fromMap(doc.data());
      if (parsed.code == normCode) return parsed.section;
    }
    return null;
  }

  @override
  Future<List<String>> fetchExamSections({
    required String examId,
    required String courseCode,
  }) async {
    final doc = await _db.collection('exams').doc(examId).get();
    final data = doc.data();
    if (data == null) return const [];
    final raw = data['sections'] as List?;
    if (raw == null) return const [];
    return raw.map(normalizeSectionCode).where((s) => s.isNotEmpty).toList();
  }
}

class FirestoreCurrentExamRepository implements CurrentExamRepository {
  FirestoreCurrentExamRepository(this._db, {math.Random? random})
      : _random = random ?? math.Random(),
        _verifier = EnrollmentVerificationService(FirestoreEnrollmentLookupDataSource(_db));

  final FirebaseFirestore _db;
  final math.Random _random;
  final EnrollmentVerificationService _verifier;
  final Map<String, DateTime> _pendingMessageTimes = {};

  CollectionReference<Map<String, dynamic>> _attendancesCol(String examId) =>
      _db.collection('exams').doc(examId).collection('attendances');

  CollectionReference<Map<String, dynamic>> _seatPlansCol(String examId) =>
      _db.collection('exams').doc(examId).collection('seat_plans');

  CollectionReference<Map<String, dynamic>> _messagesCol(String examId) =>
      _db.collection('exams').doc(examId).collection('messages');

  @override
  Stream<ExamSessionInfo?> watchSession(String examId) {
    final controller = StreamController<ExamSessionInfo?>();
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? examSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? venueSub;

    DocumentSnapshot<Map<String, dynamic>>? latestExamDoc;
    String? watchedVenueKey;
    Venue? latestVenue;
    String? cachedCourseCode;
    String cachedCourseName = '';
    var generation = 0;

    void emitCurrent() {
      if (controller.isClosed) return;
      final examDoc = latestExamDoc;
      if (examDoc == null || !examDoc.exists || examDoc.data() == null) {
        controller.add(null);
        return;
      }
      controller.add(
        _buildSession(
          examDoc,
          courseName: cachedCourseName,
          venue: latestVenue,
        ),
      );
    }

    controller.onListen = () {
      examSub = _db.collection('exams').doc(examId).snapshots().listen(
        (doc) async {
          final gen = ++generation;
          latestExamDoc = doc;

          final d = doc.data();
          if (!doc.exists || d == null) {
            await venueSub?.cancel();
            venueSub = null;
            watchedVenueKey = null;
            latestVenue = null;
            if (gen == generation) emitCurrent();
            return;
          }

          final code = ((d['code'] as String?) ?? (d['courseCode'] as String?) ?? '')
              .trim()
              .toUpperCase();
          var courseName = ((d['courseName'] as String?) ?? '').trim();
          if (courseName.isEmpty && code.isNotEmpty) {
            if (cachedCourseCode == code && cachedCourseName.isNotEmpty) {
              courseName = cachedCourseName;
            } else {
              courseName = await _fetchCourseName(code);
              if (controller.isClosed || gen != generation) return;
            }
          }
          cachedCourseCode = code;
          cachedCourseName = courseName;

          final building = ((d['building'] as String?) ?? '').trim();
          final hall = ((d['hall'] as String?) ?? (d['venue'] as String?) ?? '').trim();
          final venueKey = '$building|$hall';

          if (venueKey != watchedVenueKey) {
            await venueSub?.cancel();
            venueSub = null;
            watchedVenueKey = venueKey;
            latestVenue = null;

            final resolved = await _resolveVenueRefAndInitial(building: building, hall: hall);
            if (controller.isClosed || gen != generation) return;

            latestVenue = resolved.venue;
            emitCurrent();

            final venueRef = resolved.ref;
            if (venueRef != null) {
              venueSub = venueRef.snapshots().listen(
                (vSnap) {
                  if (controller.isClosed || gen != generation) return;
                  latestVenue =
                      (vSnap.exists && vSnap.data() != null) ? Venue.fromMap(vSnap.data()!) : null;
                  emitCurrent();
                },
                onError: (_) {
                  // Keep rendering with fallback/last-known venue if listener errors transiently.
                },
              );
            }
          } else {
            emitCurrent();
          }
        },
        onError: controller.addError,
      );
    };

    controller.onCancel = () async {
      await venueSub?.cancel();
      await examSub?.cancel();
    };

    return controller.stream;
  }

  Future<String> _fetchCourseName(String code) async {
    try {
      final courseDoc = await _db.collection('courses').doc(code).get();
      if (courseDoc.exists && courseDoc.data() != null) {
        return Course.fromMap(courseDoc.id, courseDoc.data()!).name;
      }
    } catch (_) {}
    return '';
  }

  Future<({DocumentReference<Map<String, dynamic>>? ref, Venue? venue})>
      _resolveVenueRefAndInitial({
    required String building,
    required String hall,
  }) async {
    if (hall.isEmpty) return (ref: null, venue: null);
    final candidates = canonicalVenueHallCandidates(hall);
    try {
      for (final candidate in candidates) {
        final docId = building.isNotEmpty ? '${building}_$candidate' : candidate;
        final docRef = _db.collection('venues').doc(docId);
        final vDoc = await docRef.get();
        if (vDoc.exists && vDoc.data() != null) {
          return (ref: docRef, venue: Venue.fromMap(vDoc.data()!));
        }
        final vQuery = await _db
            .collection('venues')
            .where('hall', isEqualTo: candidate)
            .limit(1)
            .get();
        if (vQuery.docs.isNotEmpty) {
          final match = vQuery.docs.first;
          return (ref: match.reference, venue: Venue.fromMap(match.data()));
        }
      }
    } catch (_) {}
    if (candidates.isEmpty) return (ref: null, venue: null);
    final primaryDocId = building.isNotEmpty ? '${building}_${candidates.first}' : candidates.first;
    return (ref: _db.collection('venues').doc(primaryDocId), venue: null);
  }

  ExamSessionInfo? _buildSession(
    DocumentSnapshot<Map<String, dynamic>> doc, {
    required String courseName,
    Venue? venue,
  }) {
    final d = doc.data();
    if (!doc.exists || d == null) return null;

    final code = ((d['code'] as String?) ?? (d['courseCode'] as String?) ?? '').trim().toUpperCase();
    final rawCourseCodes = (d['courseCodes'] as List?) ?? const [];
    final courseCodes = rawCourseCodes
        .map((e) => e.toString().trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toList();

    final building = ((d['building'] as String?) ?? '').trim();
    final hall = ((d['hall'] as String?) ?? (d['venue'] as String?) ?? '').trim();

    final legacySeats = (d['totalSeats'] as num?)?.toInt() ?? 24;
    final resolvedVenue = venue ?? Venue.fallback(venueName: hall, totalSeats: legacySeats);

    final rawSections = (d['sections'] as List?) ?? const [];
    final sections = rawSections
        .map(normalizeSectionCode)
        .where((s) => s.isNotEmpty)
        .toList();

    final rawInvigilators = (d['invigilators'] as List?) ?? (d['invigilatorIds'] as List?) ?? const [];
    final invigilators = rawInvigilators.map((e) => e.toString()).toList();

    final startTs = (d['startTime'] ?? d['startAt']);
    final endTs = (d['endTime'] ?? d['endAt']);
    final startTime = startTs is Timestamp ? startTs.toDate() : DateTime.now();
    final endTime =
        endTs is Timestamp ? endTs.toDate() : startTime.add(const Duration(hours: 2));

    final attendees =
        (d['no_of_attendees'] as num?)?.toInt() ?? (d['checkedIn'] as num?)?.toInt() ?? 0;

    return ExamSessionInfo(
      examId: doc.id,
      code: code,
      courseCodes: courseCodes.isNotEmpty ? courseCodes : (code.isNotEmpty ? [code] : const []),
      courseName: courseName,
      building: building,
      hall: hall,
      sections: sections,
      invigilators: invigilators,
      noOfAttendees: attendees,
      startTime: startTime,
      endTime: endTime,
      venue: resolvedVenue,
    );
  }

  Future<ExamSessionInfo?> _hydrateSession(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final d = doc.data();
    if (!doc.exists || d == null) return null;

    final code = ((d['code'] as String?) ?? (d['courseCode'] as String?) ?? '').trim().toUpperCase();
    var courseName = ((d['courseName'] as String?) ?? '').trim();
    if (courseName.isEmpty && code.isNotEmpty) {
      courseName = await _fetchCourseName(code);
    }

    final building = ((d['building'] as String?) ?? '').trim();
    final hall = ((d['hall'] as String?) ?? (d['venue'] as String?) ?? '').trim();
    final resolved = await _resolveVenueRefAndInitial(building: building, hall: hall);

    return _buildSession(doc, courseName: courseName, venue: resolved.venue);
  }

  @override
  Stream<List<ExamAttendance>> watchAttendances(String examId) {
    return _attendancesCol(examId).snapshots().map(
          (snap) => snap.docs
              .map((d) => ExamAttendance.fromMap(d.id, d.data()))
              .toList()
            ..sort((a, b) => a.seatCode.compareTo(b.seatCode)),
        );
  }

  @override
  Stream<List<SeatPlanEntry>> watchSeatPlans(String examId) {
    return _seatPlansCol(examId).snapshots().map(
          (snap) => snap.docs
              .map((d) => SeatPlanEntry.fromMap(d.id, d.data()))
              .toList()
            ..sort((a, b) => a.seatCode.compareTo(b.seatCode)),
        );
  }

  @override
  Future<List<EnrolledStudentEntry>> fetchEnrolledRoster(ExamSessionInfo session) async {
    final codes = session.effectiveCourseCodes;
    if (codes.isEmpty) return const [];

    final allowedSections = session.sections.map(normalizeSectionCode).toSet();
    final acceptsAll = allowedSections.isEmpty || allowedSections.contains('ALL');
    final query = codes.length == 1
        ? _db.collection('enrollments').where('code', isEqualTo: codes.first)
        : _db.collection('enrollments').where('code', whereIn: codes.take(30).toList());
    final snap = await query.get();

    final matching = snap.docs
        .map((d) => Enrollment.fromMap(d.data()))
        .where((e) =>
            e.matricId.isNotEmpty &&
            (acceptsAll || allowedSections.contains(e.section)))
        .toList();

    final roster = <EnrolledStudentEntry>[];
    for (final enrollment in matching) {
      Student student;
      try {
        final sDoc = await _db.collection('students').doc(enrollment.matricId).get();
        if (sDoc.exists && sDoc.data() != null) {
          student = Student.fromMap(sDoc.id, sDoc.data()!);
        } else {
          student = Student(
            matricId: enrollment.matricId,
            name: enrollment.matricId,
            phoneNo: '',
          );
        }
      } catch (_) {
        student = Student(
          matricId: enrollment.matricId,
          name: enrollment.matricId,
          phoneNo: '',
        );
      }
      roster.add(EnrolledStudentEntry(student: student, section: enrollment.section));
    }

    roster.sort((a, b) => a.student.name.compareTo(b.student.name));
    return roster;
  }

  /// Uses server-side Firestore `count()` AggregateQueries so AttendancePage
  /// never downloads full student or enrollment document lists.
  @override
  Future<ExamAttendanceCounts> fetchAttendanceAggregations(ExamSessionInfo session) async {
    final codes = session.effectiveCourseCodes;
    final rawSections = session.sections
        .map(normalizeSectionCode)
        .where((s) => s.isNotEmpty)
        .toSet();
    final acceptsAll = rawSections.isEmpty || rawSections.contains('ALL');
    final sections = rawSections.where((s) => s != 'ALL').toList()..sort();

    final overallPresentFuture = _attendancesCol(session.examId).count().get();
    final enrolledBySectionFutures = <String, Future<AggregateQuerySnapshot>>{};
    final presentBySectionFutures = <String, Future<AggregateQuerySnapshot>>{};

    for (final sec in sections) {
      presentBySectionFutures[sec] =
          _attendancesCol(session.examId).where('section', isEqualTo: sec).count().get();
      if (codes.isNotEmpty) {
        final baseEnr = codes.length == 1
            ? _db.collection('enrollments').where('code', isEqualTo: codes.first)
            : _db.collection('enrollments').where('code', whereIn: codes.take(30).toList());
        enrolledBySectionFutures[sec] =
            baseEnr.where('section', isEqualTo: sec).count().get();
      }
    }

    final overallEnrolledFuture = ((acceptsAll || sections.isEmpty) && codes.isNotEmpty)
        ? (codes.length == 1
                ? _db.collection('enrollments').where('code', isEqualTo: codes.first)
                : _db.collection('enrollments').where('code', whereIn: codes.take(30).toList()))
            .count()
            .get()
        : null;

    final overallPresentSnap = await overallPresentFuture;
    final presentBySection = <String, int>{};
    final enrolledBySection = <String, int>{};

    var sumEnrolled = 0;
    for (final sec in sections) {
      final pSnap = await presentBySectionFutures[sec]!;
      presentBySection[sec] = pSnap.count ?? 0;
      if (enrolledBySectionFutures.containsKey(sec)) {
        final eSnap = await enrolledBySectionFutures[sec]!;
        final eCount = eSnap.count ?? 0;
        enrolledBySection[sec] = eCount;
        sumEnrolled += eCount;
      }
    }

    final overallEnrolled = overallEnrolledFuture != null
        ? ((await overallEnrolledFuture).count ?? 0)
        : sumEnrolled;

    return ExamAttendanceCounts(
      overallPresent: overallPresentSnap.count ?? 0,
      overallEnrolled: overallEnrolled,
      presentBySection: presentBySection,
      enrolledBySection: enrolledBySection,
    );
  }

  @override
  Future<CheckInOutcome> checkInStudent({
    required String examId,
    required String rawMatricId,
    bool randomSeatAssignment = true,
  }) async {
    final matricId = rawMatricId.trim().toUpperCase();
    final examRef = _db.collection('exams').doc(examId);
    final examSnap = await examRef.get();
    final session = await _hydrateSession(examSnap);

    if (session == null) {
      return CheckInInfoMismatched(
        stage: VerificationStage.stage1CourseEnrollment,
        matricId: matricId,
        message: 'Exam session could not be found.',
      );
    }

    // Two-stage enrollment verification (Stage 1 -> Stage 2)
    final verification = await _verifier.verify(
      rawMatricId: matricId,
      examId: examId,
      currentExamCourseCode: session.code,
      examCourseCodes: session.effectiveCourseCodes,
      examVenueLabel: session.hallDisplay,
    );

    if (verification is EnrollmentVerificationFailed) {
      return CheckInInfoMismatched(
        stage: verification.stage,
        matricId: verification.matricId,
        message: verification.message,
        studentSection: verification.studentSection,
      );
    }

    final passed = verification as EnrollmentVerificationPassed;

    // Fetch student profile for display name
    var studentName = passed.matricId;
    try {
      final studentSnap = await _db.collection('students').doc(passed.matricId).get();
      if (studentSnap.exists && studentSnap.data() != null) {
        final parsed = Student.fromMap(studentSnap.id, studentSnap.data()!);
        if (parsed.name.isNotEmpty) studentName = parsed.name;
      }
    } catch (_) {}

    // Check existing attendances & allocate seat transactionally
    final currentAttendancesSnap = await _attendancesCol(examId).get();
    final existingRecords = currentAttendancesSnap.docs
        .map((d) => ExamAttendance.fromMap(d.id, d.data()))
        .toList();

    for (final existing in existingRecords) {
      if (existing.matricId == passed.matricId && existing.seatCode.isNotEmpty) {
        return CheckInAlreadyCheckedIn(attendance: existing);
      }
    }

    final occupiedSeats = existingRecords
        .map((a) => a.seatCode)
        .where((s) => s.isNotEmpty)
        .toSet();
    final allSeats = session.venue.generateSeatCodes();
    String? plannedSeat;
    final reservedForOthers = <String>{};
    if (!randomSeatAssignment) {
      try {
        final planSnap = await _seatPlansCol(examId).get();
        for (final doc in planSnap.docs) {
          final p = SeatPlanEntry.fromMap(doc.id, doc.data());
          if (p.matricId == passed.matricId) {
            plannedSeat = p.seatCode;
          } else if (p.seatCode.isNotEmpty) {
            reservedForOthers.add(p.seatCode);
          }
        }
      } catch (_) {}
    }
    final assignedSeat = RandomSeatAllocator.pickSeatForCheckIn(
      allSeats: allSeats,
      occupiedSeats: occupiedSeats,
      randomize: randomSeatAssignment,
      plannedSeatForStudent: plannedSeat,
      reservedSeatsForOthers: reservedForOthers,
      random: _random,
    );

    if (assignedSeat == null) {
      return CheckInHallFull(matricId: passed.matricId, venueDisplay: session.hallDisplay);
    }

    final now = DateTime.now();
    var newRecord = ExamAttendance(
      matricId: passed.matricId,
      studentName: studentName,
      section: passed.section,
      seatCode: assignedSeat,
      checkedInAt: now,
    );

    final attRef = _attendancesCol(examId).doc(passed.matricId);
    ExamAttendance? existingFromTx;

    await _db.runTransaction((tx) async {
      final freshAtt = await tx.get(attRef);
      if (freshAtt.exists && freshAtt.data() != null) {
        final existing = ExamAttendance.fromMap(freshAtt.id, freshAtt.data()!);
        if (existing.seatCode.isNotEmpty) {
          existingFromTx = existing;
          return;
        }
        // Student is already checked in (seat was cleared via Remove):
        // assign a new seat without incrementing attendance counts again.
        tx.update(attRef, {'seatCode': assignedSeat});
        newRecord = existing.copyWith(seatCode: assignedSeat);
        return;
      }
      tx.set(attRef, newRecord.toMap());
      tx.update(examRef, {
        'no_of_attendees': FieldValue.increment(1),
        'checkedIn': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    if (existingFromTx != null) {
      return CheckInAlreadyCheckedIn(attendance: existingFromTx!);
    }

    // Post-commit collision guard: check count() first before reading documents.
    try {
      final collisionCountSnap = await _attendancesCol(examId)
          .where('seatCode', isEqualTo: assignedSeat)
          .count()
          .get();
      if ((collisionCountSnap.count ?? 0) > 1) {
        final refreshedSnap = await _attendancesCol(examId).get();
        final refreshedRecords = refreshedSnap.docs
            .map((d) => ExamAttendance.fromMap(d.id, d.data()))
            .toList();
        final sortedSame = refreshedRecords
            .where((r) => r.seatCode == assignedSeat)
            .toList()
          ..sort((a, b) => a.checkedInAt.compareTo(b.checkedInAt));
        if (sortedSame.isNotEmpty && sortedSame.first.matricId != passed.matricId) {
          final takenNow = refreshedRecords
              .map((r) => r.seatCode)
              .where((s) => s.isNotEmpty)
              .toSet();
          final reallocated = RandomSeatAllocator.pickAvailableSeat(
            allSeats: allSeats,
            occupiedSeats: takenNow,
            randomize: randomSeatAssignment,
            random: _random,
          );
          if (reallocated != null) {
            await attRef.update({'seatCode': reallocated});
            newRecord = newRecord.copyWith(seatCode: reallocated);
          }
        }
      }
    } catch (_) {}

    return CheckInSuccess(attendance: newRecord, session: session);
  }

  @override
  Future<CheckOutOutcome> checkOutStudent({
    required String examId,
    required String rawMatricId,
  }) async {
    final matricId = rawMatricId.trim().toUpperCase();
    final attRef = _attendancesCol(examId).doc(matricId);
    final snap = await attRef.get();
    if (!snap.exists || snap.data() == null) {
      return CheckOutStudentNotFound(matricId: matricId);
    }

    final current = ExamAttendance.fromMap(snap.id, snap.data()!);
    if (current.isCheckedOut) {
      return CheckOutAlreadyCheckedOut(attendance: current);
    }

    final now = DateTime.now();
    final updated = current.copyWith(
      status: AttendanceStatus.checkedOut,
      checkedOutAt: now,
    );
    await attRef.update({
      'status': AttendanceStatus.checkedOut.name,
      'checkedOutAt': Timestamp.fromDate(now),
    });
    return CheckOutSuccess(attendance: updated);
  }

  @override
  Future<VerifySeatOutcome> verifySeat({
    required String examId,
    required String seatCode,
    required String rawMatricId,
  }) async {
    final matricId = rawMatricId.trim().toUpperCase();
    final normSeat = seatCode.trim().toUpperCase();
    final allSnap = await _attendancesCol(examId).get();
    final records =
        allSnap.docs.map((d) => ExamAttendance.fromMap(d.id, d.data())).toList();

    ExamAttendance? expected;
    for (final r in records) {
      if (r.seatCode == normSeat) {
        expected = r;
        break;
      }
    }
    if (expected == null) {
      return VerifySeatStudentNotFound(seatCode: normSeat, scannedMatricId: matricId);
    }

    if (expected.matricId == matricId) {
      final now = DateTime.now();
      await _attendancesCol(examId).doc(expected.matricId).update({
        'isVerified': true,
        'verifiedAt': Timestamp.fromDate(now),
      });
      return VerifySeatMatched(
        attendance: expected.copyWith(isVerified: true, verifiedAt: now),
      );
    }

    ExamAttendance? scannedRecord;
    for (final r in records) {
      if (r.matricId == matricId) {
        scannedRecord = r;
        break;
      }
    }
    if (scannedRecord == null) {
      return VerifySeatStudentNotFound(seatCode: normSeat, scannedMatricId: matricId);
    }

    return VerifySeatMismatched(
      seatCode: normSeat,
      expected: expected,
      scannedMatricId: matricId,
      scannedStudentName: scannedRecord.studentName,
    );
  }

  @override
  Future<SwapSeatsResult> swapSeats({
    required String examId,
    required String seatA,
    required String seatB,
  }) async {
    final normA = seatA.trim().toUpperCase();
    final normB = seatB.trim().toUpperCase();
    final snap = await _attendancesCol(examId).get();
    final records =
        snap.docs.map((d) => ExamAttendance.fromMap(d.id, d.data())).toList();

    ExamAttendance? occA;
    ExamAttendance? occB;
    for (final r in records) {
      if (r.seatCode == normA) occA = r;
      if (r.seatCode == normB) occB = r;
    }

    final batch = _db.batch();
    ExamAttendance? afterA;
    ExamAttendance? afterB;

    if (occA != null) {
      batch.update(_attendancesCol(examId).doc(occA.matricId), {'seatCode': normB});
      afterB = occA.copyWith(seatCode: normB);
    }
    if (occB != null) {
      batch.update(_attendancesCol(examId).doc(occB.matricId), {'seatCode': normA});
      afterA = occB.copyWith(seatCode: normA);
    }
    await batch.commit();

    return SwapSeatsResult(
      seatA: normA,
      seatB: normB,
      occupantAfterSeatA: afterA,
      occupantAfterSeatB: afterB,
    );
  }

  @override
  Future<RemoveSeatResult> removeStudentFromSeat({
    required String examId,
    required String seatCode,
  }) async {
    final normSeat = seatCode.trim().toUpperCase();
    final examRef = _db.collection('exams').doc(examId);
    final examSnap = await examRef.get();
    final session = await _hydrateSession(examSnap);

    final targetSnap = await _attendancesCol(examId)
        .where('seatCode', isEqualTo: normSeat)
        .limit(1)
        .get();
    if (targetSnap.docs.isEmpty) {
      throw StateError('No student is allocated to seat $normSeat.');
    }
    final targetDoc = targetSnap.docs.first;
    final target = ExamAttendance.fromMap(targetDoc.id, targetDoc.data());

    // Keep the student's attendance record (they are already checked in) and
    // only clear their seat allocation so checked-in / attendance counts stay intact.
    await _attendancesCol(examId).doc(target.matricId).update({'seatCode': ''});
    // Server-side count() aggregation avoids downloading all attendance documents.
    final remainingCountSnap = await _attendancesCol(examId).count().get();
    final nextCount = remainingCountSnap.count ?? 0;

    return RemoveSeatResult(
      clearedSeatCode: normSeat,
      removedAttendance: target,
      remainingCheckedIn: nextCount,
      totalCapacity: session?.totalCapacity ?? 24,
    );
  }

  @override
  Future<AssignSeatsResult> assignSeatsManually({
    required String examId,
    required List<ManualSeatAssignment> assignments,
  }) async {
    if (assignments.isEmpty) {
      throw StateError('Select at least one seat and student to assign.');
    }

    final examRef = _db.collection('exams').doc(examId);
    final examSnap = await examRef.get();
    final session = await _hydrateSession(examSnap);
    final existingSnap = await _seatPlansCol(examId).get();
    final existingPlans =
        existingSnap.docs.map((d) => SeatPlanEntry.fromMap(d.id, d.data())).toList();

    final plannedSeats = existingPlans.map((p) => RandomSeatAllocator.normalizeSeatCode(p.seatCode)).toSet();
    final plannedMatrics = existingPlans.map((p) => p.matricId.trim().toUpperCase()).toSet();

    final now = DateTime.now();
    final created = <SeatPlanEntry>[];
    final batch = _db.batch();

    for (final item in assignments) {
      final normSeat = RandomSeatAllocator.normalizeSeatCode(item.seatCode);
      final normMatric = item.student.matricId.trim().toUpperCase();
      if (plannedSeats.contains(normSeat)) {
        throw StateError('Seat $normSeat is already assigned in the plan.');
      }
      if (plannedMatrics.contains(normMatric)) {
        throw StateError('${item.student.name} ($normMatric) is already assigned a seat in the plan.');
      }
      plannedSeats.add(normSeat);
      plannedMatrics.add(normMatric);

      final entry = SeatPlanEntry(
        matricId: normMatric,
        studentName: item.student.name.isNotEmpty ? item.student.name : normMatric,
        section: normalizeSectionCode(item.section),
        seatCode: normSeat,
        assignedAt: now,
      );
      created.add(entry);
      batch.set(_seatPlansCol(examId).doc(normMatric), entry.toMap());
    }

    await batch.commit();
    final totalPlannedSnap = await _seatPlansCol(examId).count().get();

    return AssignSeatsResult(
      assignedPlans: created,
      totalPlanned: totalPlannedSnap.count ?? (existingPlans.length + created.length),
      totalCapacity: session?.totalCapacity ?? 24,
    );
  }

  @override
  Future<BatchRemoveSeatsResult> removeStudentsFromSeats({
    required String examId,
    required List<String> seatCodes,
  }) async {
    final targets = seatCodes
        .map(RandomSeatAllocator.normalizeSeatCode)
        .where((s) => s.isNotEmpty)
        .toSet();
    if (targets.isEmpty) {
      throw StateError('Select at least one occupied seat to remove.');
    }

    final examRef = _db.collection('exams').doc(examId);
    final examSnap = await examRef.get();
    final session = await _hydrateSession(examSnap);
    final snap = await _seatPlansCol(examId).get();
    final plans =
        snap.docs.map((d) => SeatPlanEntry.fromMap(d.id, d.data())).toList();

    final toRemove = plans
        .where((p) => targets.contains(RandomSeatAllocator.normalizeSeatCode(p.seatCode)))
        .toList();
    if (toRemove.isEmpty) {
      throw StateError('No students are currently assigned to the selected seats in the plan.');
    }

    final batch = _db.batch();
    for (final plan in toRemove) {
      batch.delete(_seatPlansCol(examId).doc(plan.matricId));
    }
    await batch.commit();
    final remainingPlannedSnap = await _seatPlansCol(examId).count().get();

    return BatchRemoveSeatsResult(
      removedPlans: toRemove,
      remainingPlanned: remainingPlannedSnap.count ??
          (plans.length - toRemove.length).clamp(0, 100000),
      totalCapacity: session?.totalCapacity ?? 24,
    );
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String examId, {int limit = 30}) {
    return _messagesCol(examId)
        .orderBy('sentAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (doc) => ChatMessage.fromDoc(
                  doc,
                  fallbackTime: _pendingMessageTimes.putIfAbsent(doc.id, DateTime.now),
                ),
              )
              .toList()
              .reversed
              .toList(),
        );
  }

  @override
  Future<List<ChatMessage>> fetchOlderMessages({
    required String examId,
    required DateTime beforeSentAt,
    int limit = 30,
  }) async {
    final snap = await _messagesCol(examId)
        .where('sentAt', isLessThan: Timestamp.fromDate(beforeSentAt))
        .orderBy('sentAt', descending: true)
        .limit(limit)
        .get();
    return snap.docs
        .map(
          (doc) => ChatMessage.fromDoc(
            doc,
            fallbackTime: _pendingMessageTimes.putIfAbsent(doc.id, DateTime.now),
          ),
        )
        .toList()
        .reversed
        .toList();
  }

  @override
  Future<void> sendMessage({
    required String examId,
    required String senderId,
    required String senderName,
    String? senderPhotoUrl,
    required String text,
    ExamChatMessageKind kind = ExamChatMessageKind.text,
    String? attachmentUrl,
    String? fileName,
    int? fileSize,
    String? mimeType,
    double? width,
    double? height,
  }) async {
    final clean = text.trim();
    if (kind == ExamChatMessageKind.text && clean.isEmpty) return;
    if (kind != ExamChatMessageKind.text &&
        (attachmentUrl == null || attachmentUrl.trim().isEmpty)) {
      return;
    }
    final safePhoto = (senderPhotoUrl != null &&
            senderPhotoUrl.trim().isNotEmpty &&
            senderPhotoUrl.trim().length <= 120000)
        ? senderPhotoUrl.trim()
        : null;
    final payload = RichExamChatMessage(
      id: '',
      senderId: senderId,
      senderName: senderName,
      senderPhotoUrl: safePhoto,
      sentAt: DateTime.now(),
      kind: kind,
      text: clean,
      attachmentUrl: attachmentUrl,
      fileName: fileName,
      fileSize: fileSize,
      mimeType: mimeType,
      width: width,
      height: height,
    );
    await _messagesCol(examId).add({
      ...payload.toFirestoreFields(),
      'sentAt': FieldValue.serverTimestamp(),
    });
  }
}

final currentExamRepositoryProvider = Provider<CurrentExamRepository>(
  (ref) => FirestoreCurrentExamRepository(ref.watch(firestoreProvider)),
);
