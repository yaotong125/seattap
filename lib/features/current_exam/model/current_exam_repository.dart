import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import 'enrollment_verification_service.dart';
import 'flyer_chat_mapper.dart';
import 'seatchart_bridge_payload.dart';
import 'sprint2_models.dart';

// ---------------------------------------------------------------------------
// Typed Action Outcomes (1:1 with the Sprint 2 Prototype Outcome Screens)
// ---------------------------------------------------------------------------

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

// ---------------------------------------------------------------------------
// Repository Contract
// ---------------------------------------------------------------------------

abstract class CurrentExamRepository {
  Stream<ExamSessionInfo?> watchSession(String examId);
  Stream<List<ExamAttendance>> watchAttendances(String examId);
  Future<List<EnrolledStudentEntry>> fetchEnrolledRoster(ExamSessionInfo session);

  Future<CheckInOutcome> checkInStudent({
    required String examId,
    required String rawMatricId,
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

  Stream<List<ChatMessage>> watchMessages(String examId);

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

// ---------------------------------------------------------------------------
// In-Memory Implementation (Used by Unit/Widget Tests & `mock-ongoing-1` Demo)
// ---------------------------------------------------------------------------

class InMemoryCurrentExamRepository implements CurrentExamRepository, EnrollmentLookupDataSource {
  InMemoryCurrentExamRepository({
    required Map<String, ExamSessionInfo> sessions,
    required Map<String, Student> students,
    required List<Enrollment> enrollments,
    Map<String, List<ExamAttendance>>? initialAttendances,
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
  final Map<String, List<ChatMessage>> _messages = {};

  final _sessionCtrl = StreamController<void>.broadcast();
  final _attendanceCtrl = StreamController<void>.broadcast();
  final _messageCtrl = StreamController<void>.broadcast();

  late final EnrollmentVerificationService _verifier = EnrollmentVerificationService(this);

  /// Creates a rich demo dataset matching the Sprint 2 Figma prototype (18 / 24 checked in,
  /// Sections 01–03, 6 absentees with phone numbers, and extra test students for Stage 1 & 2).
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
  Future<List<EnrolledStudentEntry>> fetchEnrolledRoster(ExamSessionInfo session) async {
    final allowedSections = session.sections.map(normalizeSectionCode).toSet();
    final entries = <EnrolledStudentEntry>[];
    for (final e in _enrollments) {
      if (e.code == session.code.toUpperCase() &&
          (allowedSections.isEmpty || allowedSections.contains(e.section))) {
        final student = _students[e.matricId] ??
            Student(matricId: e.matricId, name: e.matricId, phoneNo: '');
        entries.add(EnrolledStudentEntry(student: student, section: e.section));
      }
    }
    entries.sort((a, b) => a.student.name.compareTo(b.student.name));
    return entries;
  }

  @override
  Future<CheckInOutcome> checkInStudent({
    required String examId,
    required String rawMatricId,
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
    for (final existing in list) {
      if (existing.matricId == passed.matricId) {
        return CheckInAlreadyCheckedIn(attendance: existing);
      }
    }

    final occupiedSeats = list.map((a) => a.seatCode).toSet();
    final allSeats = session.venue.generateSeatCodes();
    final assignedSeat = RandomSeatAllocator.pickAvailableSeat(
      allSeats: allSeats,
      occupiedSeats: occupiedSeats,
      random: _random,
    );

    if (assignedSeat == null) {
      return CheckInHallFull(matricId: passed.matricId, venueDisplay: session.hallDisplay);
    }

    final student = _students[passed.matricId];
    final record = ExamAttendance(
      matricId: passed.matricId,
      studentName: (student != null && student.name.isNotEmpty) ? student.name : passed.matricId,
      section: passed.section,
      seatCode: assignedSeat,
      checkedInAt: _clock(),
    );

    list.add(record);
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
    final removed = list.removeAt(idx);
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
  Stream<List<ChatMessage>> watchMessages(String examId) async* {
    yield List.unmodifiable(_messages[examId] ?? const []);
    await for (final _ in _messageCtrl.stream) {
      yield List.unmodifiable(_messages[examId] ?? const []);
    }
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

// ---------------------------------------------------------------------------
// Cloud Firestore Production Implementation
// ---------------------------------------------------------------------------

class FirestoreEnrollmentLookupDataSource implements EnrollmentLookupDataSource {
  const FirestoreEnrollmentLookupDataSource(this._db);

  final FirebaseFirestore _db;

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
        _verifier = EnrollmentVerificationService(FirestoreEnrollmentLookupDataSource(_db)),
        _demoFallback = InMemoryCurrentExamRepository.seededDemo(random: random);

  final FirebaseFirestore _db;
  final math.Random _random;
  final EnrollmentVerificationService _verifier;
  final InMemoryCurrentExamRepository _demoFallback;
  final Map<String, DateTime> _pendingMessageTimes = {};

  bool _isMock(String examId) => examId.startsWith('mock-');

  CollectionReference<Map<String, dynamic>> _attendancesCol(String examId) =>
      _db.collection('exams').doc(examId).collection('attendances');

  CollectionReference<Map<String, dynamic>> _messagesCol(String examId) =>
      _db.collection('exams').doc(examId).collection('messages');

  @override
  Stream<ExamSessionInfo?> watchSession(String examId) {
    if (_isMock(examId)) return _demoFallback.watchSession(examId);
    return _db.collection('exams').doc(examId).snapshots().asyncMap(_hydrateSession);
  }

  Future<ExamSessionInfo?> _hydrateSession(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final d = doc.data();
    if (!doc.exists || d == null) return null;

    final code = ((d['code'] as String?) ?? (d['courseCode'] as String?) ?? '').trim().toUpperCase();
    var courseName = ((d['courseName'] as String?) ?? '').trim();
    if (courseName.isEmpty && code.isNotEmpty) {
      try {
        final courseDoc = await _db.collection('courses').doc(code).get();
        if (courseDoc.exists && courseDoc.data() != null) {
          courseName = Course.fromMap(courseDoc.id, courseDoc.data()!).name;
        }
      } catch (_) {}
    }

    final building = ((d['building'] as String?) ?? '').trim();
    final hall = ((d['hall'] as String?) ?? (d['venue'] as String?) ?? '').trim();

    Venue? venue;
    if (hall.isNotEmpty) {
      try {
        if (building.isNotEmpty) {
          final vDoc = await _db.collection('venues').doc('${building}_$hall').get();
          if (vDoc.exists && vDoc.data() != null) {
            venue = Venue.fromMap(vDoc.data()!);
          }
        }
        if (venue == null) {
          final vQuery = await _db
              .collection('venues')
              .where('hall', isEqualTo: hall)
              .limit(1)
              .get();
          if (vQuery.docs.isNotEmpty) {
            venue = Venue.fromMap(vQuery.docs.first.data());
          }
        }
      } catch (_) {}
    }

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

  @override
  Stream<List<ExamAttendance>> watchAttendances(String examId) {
    if (_isMock(examId)) return _demoFallback.watchAttendances(examId);
    return _attendancesCol(examId).snapshots().map(
          (snap) => snap.docs
              .map((d) => ExamAttendance.fromMap(d.id, d.data()))
              .toList()
            ..sort((a, b) => a.seatCode.compareTo(b.seatCode)),
        );
  }

  @override
  Future<List<EnrolledStudentEntry>> fetchEnrolledRoster(ExamSessionInfo session) async {
    if (_isMock(session.examId)) return _demoFallback.fetchEnrolledRoster(session);
    if (session.code.isEmpty) return const [];

    final allowedSections = session.sections.map(normalizeSectionCode).toSet();
    final snap = await _db
        .collection('enrollments')
        .where('code', isEqualTo: session.code.toUpperCase())
        .get();

    final matching = snap.docs
        .map((d) => Enrollment.fromMap(d.data()))
        .where((e) =>
            e.matricId.isNotEmpty &&
            (allowedSections.isEmpty || allowedSections.contains(e.section)))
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

  @override
  Future<CheckInOutcome> checkInStudent({
    required String examId,
    required String rawMatricId,
  }) async {
    if (_isMock(examId)) {
      return _demoFallback.checkInStudent(examId: examId, rawMatricId: rawMatricId);
    }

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
      if (existing.matricId == passed.matricId) {
        return CheckInAlreadyCheckedIn(attendance: existing);
      }
    }

    final occupiedSeats = existingRecords.map((a) => a.seatCode).toSet();
    final allSeats = session.venue.generateSeatCodes();
    final assignedSeat = RandomSeatAllocator.pickAvailableSeat(
      allSeats: allSeats,
      occupiedSeats: occupiedSeats,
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
        existingFromTx = ExamAttendance.fromMap(freshAtt.id, freshAtt.data()!);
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

    // Post-commit collision guard: if two invigilators randomly drew the same seat
    // simultaneously, reassign the later check-in to another free seat.
    try {
      final sameSeatSnap =
          await _attendancesCol(examId).where('seatCode', isEqualTo: assignedSeat).get();
      if (sameSeatSnap.docs.length > 1) {
        final refreshedSnap = await _attendancesCol(examId).get();
        final refreshedRecords = refreshedSnap.docs
            .map((d) => ExamAttendance.fromMap(d.id, d.data()))
            .toList();
        final sortedSame = refreshedRecords
            .where((r) => r.seatCode == assignedSeat)
            .toList()
          ..sort((a, b) => a.checkedInAt.compareTo(b.checkedInAt));
        if (sortedSame.isNotEmpty && sortedSame.first.matricId != passed.matricId) {
          final takenNow = refreshedRecords.map((r) => r.seatCode).toSet();
          final reallocated = RandomSeatAllocator.pickAvailableSeat(
            allSeats: allSeats,
            occupiedSeats: takenNow,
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
    if (_isMock(examId)) {
      return _demoFallback.checkOutStudent(examId: examId, rawMatricId: rawMatricId);
    }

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
    if (_isMock(examId)) {
      return _demoFallback.verifySeat(
        examId: examId,
        seatCode: seatCode,
        rawMatricId: rawMatricId,
      );
    }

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
    if (_isMock(examId)) {
      return _demoFallback.swapSeats(examId: examId, seatA: seatA, seatB: seatB);
    }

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
    if (_isMock(examId)) {
      return _demoFallback.removeStudentFromSeat(examId: examId, seatCode: seatCode);
    }

    final normSeat = seatCode.trim().toUpperCase();
    final examRef = _db.collection('exams').doc(examId);
    final examSnap = await examRef.get();
    final session = await _hydrateSession(examSnap);

    final snap = await _attendancesCol(examId).get();
    final records =
        snap.docs.map((d) => ExamAttendance.fromMap(d.id, d.data())).toList();

    final target = records.firstWhere(
      (r) => r.seatCode == normSeat,
      orElse: () => throw StateError('No student is allocated to seat $normSeat.'),
    );

    final nextCount = (records.length - 1).clamp(0, 100000);
    final batch = _db.batch();
    batch.delete(_attendancesCol(examId).doc(target.matricId));
    batch.update(examRef, {
      'no_of_attendees': nextCount,
      'checkedIn': nextCount,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    return RemoveSeatResult(
      clearedSeatCode: normSeat,
      removedAttendance: target,
      remainingCheckedIn: nextCount,
      totalCapacity: session?.totalCapacity ?? 24,
    );
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String examId) {
    if (_isMock(examId)) return _demoFallback.watchMessages(examId);
    return _messagesCol(examId).orderBy('sentAt').snapshots().map(
          (snap) => snap.docs
              .map(
                (doc) => ChatMessage.fromDoc(
                  doc,
                  fallbackTime: _pendingMessageTimes.putIfAbsent(doc.id, DateTime.now),
                ),
              )
              .toList(),
        );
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
    if (_isMock(examId)) {
      return _demoFallback.sendMessage(
        examId: examId,
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        text: clean,
        kind: kind,
        attachmentUrl: attachmentUrl,
        fileName: fileName,
        fileSize: fileSize,
        mimeType: mimeType,
        width: width,
        height: height,
      );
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
