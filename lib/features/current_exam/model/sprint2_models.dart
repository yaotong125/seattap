import 'package:cloud_firestore/cloud_firestore.dart';

import 'flyer_chat_mapper.dart';

/// Normalizes a section value such as `"1"`, `"01"`, `"*01"`, or `"Section 01"` into `"01"`.
String normalizeSectionCode(Object? raw) {
  if (raw == null) return '';
  var text = raw.toString().trim();
  if (text.isEmpty) return '';
  text = text.replaceFirst(RegExp(r'^section\s*', caseSensitive: false), '').trim();
  text = text.replaceFirst(RegExp(r'^\*+'), '').trim();
  final asInt = int.tryParse(text);
  if (asInt != null) {
    return asInt.toString().padLeft(2, '0');
  }
  return text.toUpperCase();
}

/// True for single-student section entries like `"1. DEVINDA WEERASINGHE DOLAPIHILLEGE"`.
bool isNamedStudentSection(String raw) =>
    RegExp(r'^\d+\.\s+[A-Za-z]').hasMatch(raw.trim());

/// Formats a section code for display (`"01"` -> `"Section 01"`, `"ALL"` -> `"All Sections"`).
/// Named single-student entries are returned as-is.
String formatSectionLabel(String rawSection) {
  final trimmed = rawSection.trim();
  if (trimmed.isEmpty) return 'Unassigned';
  if (isNamedStudentSection(trimmed)) {
    return trimmed.replaceAll(RegExp(r'\s+'), ' ');
  }
  final norm = normalizeSectionCode(trimmed);
  if (norm.isEmpty) return 'Unassigned';
  if (norm == 'ALL') return 'All Sections';
  return 'Section $norm';
}

/// Ordered hall name candidates covering UTM timetable spelling variants
/// (`BK1` <-> `BK 1`, `MPK I` <-> `MPK 1`, and college names with parentheticals).
List<String> canonicalVenueHallCandidates(String rawHall) {
  final candidates = <String>[];
  final seen = <String>{};

  void add(String value) {
    final clean = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
      candidates.add(clean);
    }
  }

  String normalizeRoomCode(String input) {
    var out = input.replaceAllMapped(
      RegExp(r'\b(BK|MPK|DK)(\d+)\b', caseSensitive: false),
      (m) => '${m.group(1)!.toUpperCase()} ${m.group(2)}',
    );
    if (RegExp(r'^MPK\s+I$', caseSensitive: false).hasMatch(out.trim())) {
      out = 'MPK 1';
    }
    return out;
  }

  final exact = rawHall.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (exact.isEmpty) return const [];

  add(exact);
  add(normalizeRoomCode(exact));

  final stripped = exact.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
  add(stripped);
  add(normalizeRoomCode(stripped));

  return candidates;
}

/// Formats a student name and Matric ID on one line as `name (matric_id)`.
String formatStudentIdentity(String studentName, String matricId) {
  final name = studentName.trim();
  final id = matricId.trim().toUpperCase();
  if (name.isEmpty || name.toUpperCase() == id) return id;
  if (id.isEmpty) return name;
  return '$name ($id)';
}

/// Converts a 0-based row index to alphabetic row letters (`0 -> A`, `25 -> Z`, `26 -> AA`).
String seatRowLabel(int rowIndex) {
  var n = rowIndex;
  var label = '';
  do {
    label = String.fromCharCode(65 + (n % 26)) + label;
    n = (n ~/ 26) - 1;
  } while (n >= 0);
  return label;
}

/// Venue layout category controlling how the native seat map renders seating geometry.
enum VenueType {
  classroom,
  lectureHall;

  String get wireValue => switch (this) {
        VenueType.classroom => 'classroom',
        VenueType.lectureHall => 'lecture_hall',
      };

  String get displayLabel => switch (this) {
        VenueType.classroom => 'Classroom',
        VenueType.lectureHall => 'Lecture Hall',
      };

  static final RegExp _lectureHallKeywords =
      RegExp(r'\b(lecture|dk\d*|dewan|auditorium|theater|theatre|dsi|hall\s*l)\b',
          caseSensitive: false);

  /// Parses an explicit Firestore `type` value, falling back to geometry/name inference
  /// when legacy venue documents do not yet carry a `type` field.
  static VenueType fromRaw(
    Object? raw, {
    String hall = '',
    int row = 0,
    int column = 0,
  }) {
    if (raw is String) {
      final cleaned = raw.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      if (cleaned == 'lecture_hall' || cleaned == 'lecturehall' || cleaned == 'lecture') {
        return VenueType.lectureHall;
      }
      if (cleaned == 'classroom' || cleaned == 'class_room' || cleaned == 'class') {
        return VenueType.classroom;
      }
    }
    if (column >= 6 || row * column >= 40 || _lectureHallKeywords.hasMatch(hall)) {
      return VenueType.lectureHall;
    }
    return VenueType.classroom;
  }
}

/// Student record (`students/{matric_id}`).
class Student {
  const Student({
    required this.matricId,
    required this.name,
    required this.phoneNo,
  });

  final String matricId;
  final String name;
  final String phoneNo;

  String get firstName {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return matricId;
    return trimmed.split(RegExp(r'\s+')).first;
  }

  factory Student.fromMap(String docId, Map<String, dynamic> data) {
    final rawMatric = (data['matric_id'] as String?) ?? (data['matricId'] as String?) ?? docId;
    return Student(
      matricId: rawMatric.trim().toUpperCase(),
      name: ((data['name'] as String?) ?? '').trim(),
      phoneNo: ((data['phone_no'] as String?) ?? (data['phone'] as String?) ?? '').trim(),
    );
  }

  Map<String, dynamic> toMap() => {
        'matric_id': matricId,
        'name': name,
        'phone_no': phoneNo,
      };
}

/// Course record (`courses/{code}`).
class Course {
  const Course({required this.code, required this.name});

  final String code;
  final String name;

  factory Course.fromMap(String docId, Map<String, dynamic> data) {
    final rawCode = (data['code'] as String?) ?? docId;
    return Course(
      code: rawCode.trim().toUpperCase(),
      name: ((data['name'] as String?) ?? '').trim(),
    );
  }

  Map<String, dynamic> toMap() => {
        'code': code,
        'name': name,
      };
}

/// Enrollment record (`enrollments/{matric_id}_{code}`).
class Enrollment {
  const Enrollment({
    required this.matricId,
    required this.code,
    required this.section,
  });

  final String matricId;
  final String code;
  final String section;

  String get documentId => '${matricId}_$code';

  factory Enrollment.fromMap(Map<String, dynamic> data) {
    return Enrollment(
      matricId: ((data['matric_id'] as String?) ?? (data['matricId'] as String?) ?? '')
          .trim()
          .toUpperCase(),
      code: ((data['code'] as String?) ?? (data['courseCode'] as String?) ?? '')
          .trim()
          .toUpperCase(),
      section: normalizeSectionCode(data['section']),
    );
  }

  Map<String, dynamic> toMap() => {
        'matric_id': matricId,
        'code': code,
        'section': section,
      };
}

/// Venue seating geometry (`venues/{building}_{hall}`).
class Venue {
  const Venue({
    required this.hall,
    required this.building,
    required this.row,
    required this.column,
    required this.aisle,
    this.type = VenueType.classroom,
    this.aisles = const [],
  });

  final String hall;
  final String building;
  final VenueType type;
  final int row;
  final int column;

  /// Primary column index (1-based) after which a walking aisle is placed.
  final int aisle;

  /// Optional explicit walking aisles (supports multi-aisle lecture halls).
  final List<int> aisles;

  String get documentId => building.trim().isEmpty ? hall.trim() : '${building.trim()}_${hall.trim()}';

  int get totalCapacity => (row <= 0 || column <= 0) ? 0 : row * column;

  /// Resolves effective walking aisle column offsets for the seat map layout.
  List<int> get effectiveAisles {
    final validExplicit = aisles.where((a) => a > 0 && a < column).toSet().toList()..sort();
    if (type == VenueType.lectureHall) {
      if (validExplicit.length >= 2) return validExplicit;
      if (column >= 6) {
        final wing = column >= 10 ? (column * 0.28).round() : 2;
        final rightStart = column - wing;
        if (wing > 0 && rightStart > wing && rightStart < column) {
          return [wing, rightStart];
        }
      }
    }
    if (validExplicit.isNotEmpty) return validExplicit;
    if (aisle > 0 && aisle < column) return [aisle];
    return const [];
  }

  /// Resolves horizontal mid-hall row walkway offsets for deep lecture halls.
  List<int> get effectiveRowWalkways =>
      (type == VenueType.lectureHall && row >= 8) ? [row ~/ 2] : const [];

  String get displayName {
    final b = building.trim();
    final h = hall.trim();
    if (b.isEmpty) return h.isEmpty ? 'Venue TBC' : h;
    if (h.isEmpty) return b;
    return '$b · $h';
  }

  /// Generates deterministic seat codes row-by-row (`A1, A2, ..., F4`).
  List<String> generateSeatCodes() {
    if (row <= 0 || column <= 0) return const [];
    final seats = <String>[];
    for (var r = 0; r < row; r++) {
      final rLabel = seatRowLabel(r);
      for (var c = 1; c <= column; c++) {
        seats.add('$rLabel$c');
      }
    }
    return seats;
  }

  static List<int> _parseAisleList(Object? raw, int columns) {
    final parsed = <int>{};
    if (raw is num) {
      final v = raw.toInt();
      if (v > 0 && v < columns) parsed.add(v);
    } else if (raw is List) {
      for (final item in raw) {
        if (item is num) {
          final v = item.toInt();
          if (v > 0 && v < columns) parsed.add(v);
        }
      }
    }
    return parsed.toList()..sort();
  }

  factory Venue.fromMap(Map<String, dynamic> data) {
    final r = (data['row'] as num?)?.toInt() ?? 6;
    final c = (data['column'] as num?)?.toInt() ?? 4;
    final hall = ((data['hall'] as String?) ?? '').trim();
    final building = ((data['building'] as String?) ?? '').trim();
    final venueType = VenueType.fromRaw(
      data['type'] ?? data['venueType'],
      hall: hall,
      row: r,
      column: c,
    );
    final rawAisles = data['aisles'] ?? data['aisle'];
    final parsedAisles = _parseAisleList(rawAisles, c);
    final primaryAisle = parsedAisles.isNotEmpty
        ? parsedAisles.first
        : (rawAisles == null ? c ~/ 2 : 0).clamp(0, c);

    return Venue(
      hall: hall,
      building: building,
      type: venueType,
      row: r,
      column: c,
      aisle: primaryAisle,
      aisles: parsedAisles,
    );
  }

  /// Fallback venue derived from seat count when no venue doc exists.
  factory Venue.fallback({required String venueName, int totalSeats = 24}) {
    final cap = totalSeats > 0 ? totalSeats : 24;
    final cols = cap <= 24 ? 4 : (cap <= 60 ? 6 : 8);
    final rows = (cap / cols).ceil();
    final type = VenueType.fromRaw(null, hall: venueName, row: rows, column: cols);
    return Venue(
      hall: venueName,
      building: '',
      type: type,
      row: rows,
      column: cols,
      aisle: cols ~/ 2,
    );
  }

  Map<String, dynamic> toMap() => {
        'hall': hall,
        'building': building,
        'type': type.wireValue,
        'row': row,
        'column': column,
        'aisle': aisles.length > 1 ? aisles : aisle,
      };
}

enum AttendanceStatus {
  checkedIn,
  checkedOut;

  static AttendanceStatus fromRaw(Object? raw) => switch (raw) {
        'checkedOut' => AttendanceStatus.checkedOut,
        _ => AttendanceStatus.checkedIn,
      };
}

/// Subcollection document `exams/{examId}/attendances/{matric_id}`.
class ExamAttendance {
  const ExamAttendance({
    required this.matricId,
    required this.studentName,
    required this.section,
    required this.seatCode,
    required this.checkedInAt,
    this.status = AttendanceStatus.checkedIn,
    this.isVerified = false,
    this.verifiedAt,
    this.checkedOutAt,
  });

  final String matricId;
  final String studentName;
  final String section;
  final String seatCode;
  final AttendanceStatus status;
  final bool isVerified;
  final DateTime checkedInAt;
  final DateTime? verifiedAt;
  final DateTime? checkedOutAt;

  bool get isCheckedOut => status == AttendanceStatus.checkedOut;

  String get firstName {
    final trimmed = studentName.trim();
    if (trimmed.isEmpty) return matricId;
    return trimmed.split(RegExp(r'\s+')).first;
  }

  ExamAttendance copyWith({
    String? matricId,
    String? studentName,
    String? section,
    String? seatCode,
    AttendanceStatus? status,
    bool? isVerified,
    DateTime? checkedInAt,
    DateTime? verifiedAt,
    DateTime? checkedOutAt,
  }) {
    return ExamAttendance(
      matricId: matricId ?? this.matricId,
      studentName: studentName ?? this.studentName,
      section: section ?? this.section,
      seatCode: seatCode ?? this.seatCode,
      status: status ?? this.status,
      isVerified: isVerified ?? this.isVerified,
      checkedInAt: checkedInAt ?? this.checkedInAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      checkedOutAt: checkedOutAt ?? this.checkedOutAt,
    );
  }

  factory ExamAttendance.fromMap(String docId, Map<String, dynamic> data) {
    final checkedInRaw = data['checkedInAt'];
    final verifiedRaw = data['verifiedAt'];
    final checkedOutRaw = data['checkedOutAt'];
    return ExamAttendance(
      matricId: ((data['matric_id'] as String?) ?? (data['matricId'] as String?) ?? docId)
          .trim()
          .toUpperCase(),
      studentName: ((data['studentName'] as String?) ?? (data['name'] as String?) ?? '').trim(),
      section: normalizeSectionCode(data['section']),
      seatCode: ((data['seatCode'] as String?) ?? '').trim().toUpperCase(),
      status: AttendanceStatus.fromRaw(data['status']),
      isVerified: (data['isVerified'] as bool?) ?? false,
      checkedInAt: checkedInRaw is Timestamp ? checkedInRaw.toDate() : DateTime.now(),
      verifiedAt: verifiedRaw is Timestamp ? verifiedRaw.toDate() : null,
      checkedOutAt: checkedOutRaw is Timestamp ? checkedOutRaw.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'matric_id': matricId,
        'studentName': studentName,
        'section': section,
        'seatCode': seatCode,
        'status': status.name,
        'isVerified': isVerified,
        'checkedInAt': Timestamp.fromDate(checkedInAt),
        'verifiedAt': verifiedAt == null ? null : Timestamp.fromDate(verifiedAt!),
        'checkedOutAt': checkedOutAt == null ? null : Timestamp.fromDate(checkedOutAt!),
      };
}

/// Subcollection document `exams/{examId}/seat_plans/{matric_id}` representing
/// a pre-assigned manual seat allocation plan independent of live check-ins.
class SeatPlanEntry {
  const SeatPlanEntry({
    required this.matricId,
    required this.studentName,
    required this.section,
    required this.seatCode,
    required this.assignedAt,
  });

  final String matricId;
  final String studentName;
  final String section;
  final String seatCode;
  final DateTime assignedAt;

  /// Adapts this planned allocation for display inside [SeatMapRenderer].
  ExamAttendance toSeatMapOccupant() => ExamAttendance(
        matricId: matricId,
        studentName: studentName,
        section: section,
        seatCode: seatCode,
        checkedInAt: assignedAt,
      );

  factory SeatPlanEntry.fromMap(String docId, Map<String, dynamic> data) {
    final ts = data['assignedAt'];
    return SeatPlanEntry(
      matricId: ((data['matric_id'] as String?) ?? (data['matricId'] as String?) ?? docId)
          .trim()
          .toUpperCase(),
      studentName: ((data['studentName'] as String?) ?? (data['name'] as String?) ?? '').trim(),
      section: normalizeSectionCode(data['section']),
      seatCode: ((data['seatCode'] as String?) ?? '').trim().toUpperCase(),
      assignedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'matric_id': matricId,
        'studentName': studentName,
        'section': section,
        'seatCode': seatCode,
        'assignedAt': Timestamp.fromDate(assignedAt),
      };
}

/// Subcollection document `exams/{examId}/messages/{messageId}`.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.sentAt,
    this.senderPhotoUrl,
    this.kind = ExamChatMessageKind.text,
    this.attachmentUrl,
    this.fileName,
    this.fileSize,
    this.mimeType,
    this.width,
    this.height,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String? senderPhotoUrl;
  final String text;
  final DateTime sentAt;
  final ExamChatMessageKind kind;
  final String? attachmentUrl;
  final String? fileName;
  final int? fileSize;
  final String? mimeType;
  final double? width;
  final double? height;

  RichExamChatMessage toRichMessage() => RichExamChatMessage(
        id: id,
        senderId: senderId,
        senderName: senderName,
        senderPhotoUrl: senderPhotoUrl,
        sentAt: sentAt,
        kind: kind,
        text: text,
        attachmentUrl: attachmentUrl,
        fileName: fileName,
        fileSize: fileSize,
        mimeType: mimeType,
        width: width,
        height: height,
      );

  factory ChatMessage.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc, {
    DateTime? fallbackTime,
  }) {
    final d = doc.data() ?? const {};
    final ts = d['sentAt'];
    final parsed = RichExamChatMessage.fromFirestoreMap(
      doc.id,
      d,
      fallbackTime: ts is Timestamp ? ts.toDate() : (fallbackTime ?? DateTime.now()),
    );
    return ChatMessage(
      id: parsed.id,
      senderId: parsed.senderId,
      senderName: parsed.senderName,
      senderPhotoUrl: parsed.senderPhotoUrl,
      text: parsed.text,
      sentAt: parsed.sentAt,
      kind: parsed.kind,
      attachmentUrl: parsed.attachmentUrl,
      fileName: parsed.fileName,
      fileSize: parsed.fileSize,
      mimeType: parsed.mimeType,
      width: parsed.width,
      height: parsed.height,
    );
  }

  Map<String, dynamic> toMap() => {
        ...toRichMessage().toFirestoreFields(),
        'sentAt': FieldValue.serverTimestamp(),
      };
}

/// Hydrated exam session combining exam, course, and venue records.
class ExamSessionInfo {
  const ExamSessionInfo({
    required this.examId,
    required this.code,
    required this.courseName,
    required this.building,
    required this.hall,
    required this.sections,
    required this.invigilators,
    required this.noOfAttendees,
    required this.startTime,
    required this.endTime,
    required this.venue,
    this.courseCodes = const [],
  });

  final String examId;
  final String code;
  final List<String> courseCodes;
  final String courseName;
  final String building;
  final String hall;
  final List<String> sections;
  final List<String> invigilators;
  final int noOfAttendees;
  final DateTime startTime;
  final DateTime endTime;
  final Venue venue;

  List<String> get effectiveCourseCodes {
    final set = <String>{
      if (code.trim().isNotEmpty) code.trim().toUpperCase(),
      for (final c in courseCodes)
        if (c.trim().isNotEmpty) c.trim().toUpperCase(),
    };
    return set.toList();
  }

  String get courseCodesDisplay {
    final codes = effectiveCourseCodes;
    return codes.isEmpty ? code : codes.join(' / ');
  }

  String get titleLabel => courseName.isEmpty ? courseCodesDisplay : '$courseCodesDisplay · $courseName';
  String get hallDisplay => hall.isNotEmpty ? hall : venue.displayName;
  int get totalCapacity => venue.totalCapacity;
}

/// Joined roster entry (`Student` + `Enrollment.section`) for an exam.
class EnrolledStudentEntry {
  const EnrolledStudentEntry({
    required this.student,
    required this.section,
  });

  final Student student;
  final String section;
}
