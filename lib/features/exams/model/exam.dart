import 'package:cloud_firestore/cloud_firestore.dart';

enum ExamStatus { upcoming, ongoing, completed }

class Exam {
  const Exam({
    required this.id,
    required this.courseCode,
    required this.courseName,
    required this.venue,
    required this.startAt,
    required this.endAt,
    required this.totalSeats,
    required this.checkedIn,
    required this.invigilatorIds,
    this.building = '',
    this.hall = '',
    this.sections = const [],
  });

  final String id;
  final String courseCode;
  final String courseName;
  final String venue;
  final DateTime startAt;
  final DateTime endAt;
  final int totalSeats;
  final int checkedIn;
  final List<String> invigilatorIds;

  /// Sprint 2 ERD fields (`building`, `hall`, `sections[]`).
  final String building;
  final String hall;
  final List<String> sections;

  /// Derived from the schedule, never stored, so it can't drift out of date.
  ExamStatus statusAt(DateTime now) {
    if (now.isBefore(startAt)) return ExamStatus.upcoming;
    if (now.isBefore(endAt)) return ExamStatus.ongoing;
    return ExamStatus.completed;
  }

  double get checkInRatio => totalSeats == 0 ? 0 : (checkedIn / totalSeats).clamp(0, 1);

  bool isOnDay(DateTime day) =>
      startAt.year == day.year && startAt.month == day.month && startAt.day == day.day;

  /// Unique invigilator count across [exams].
  static int uniqueInvigilatorCount(Iterable<Exam> exams) =>
      {for (final e in exams) ...e.invigilatorIds}.length;

  /// Parses both Sprint 2 ERD documents (`code`, `hall`, `building`, `sections`,
  /// `invigilators`, `no_of_attendees`, `startTime`, `endTime`) and legacy Sprint 1
  /// documents (`courseCode`, `courseName`, `venue`, `invigilatorIds`, `checkedIn`,
  /// `totalSeats`, `startAt`, `endAt`).
  static Exam? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    if (d == null) return null;
    final start = d['startTime'] ?? d['startAt'];
    final end = d['endTime'] ?? d['endAt'];
    if (start is! Timestamp || end is! Timestamp) return null;

    final code = ((d['code'] as String?) ?? (d['courseCode'] as String?) ?? '').trim();
    final name = ((d['courseName'] as String?) ?? '').trim();
    final building = ((d['building'] as String?) ?? '').trim();
    final hall = ((d['hall'] as String?) ?? '').trim();
    final legacyVenue = ((d['venue'] as String?) ?? '').trim();
    final resolvedVenue = legacyVenue.isNotEmpty
        ? legacyVenue
        : (building.isNotEmpty && hall.isNotEmpty
            ? '$building · $hall'
            : (hall.isNotEmpty ? hall : (building.isNotEmpty ? building : 'Venue TBC')));

    final rawInvigilators = (d['invigilators'] as List?) ?? (d['invigilatorIds'] as List?) ?? const [];
    final rawSections = (d['sections'] as List?) ?? const [];
    final checkedIn =
        (d['no_of_attendees'] as num?)?.toInt() ?? (d['checkedIn'] as num?)?.toInt() ?? 0;
    final totalSeats = (d['totalSeats'] as num?)?.toInt() ?? 24;

    return Exam(
      id: doc.id,
      courseCode: code,
      courseName: name.isNotEmpty ? name : (code.isNotEmpty ? code : 'Untitled exam'),
      venue: resolvedVenue,
      startAt: start.toDate(),
      endAt: end.toDate(),
      totalSeats: totalSeats,
      checkedIn: checkedIn,
      invigilatorIds: rawInvigilators.map((e) => e.toString()).toList(),
      building: building,
      hall: hall,
      sections: rawSections.map((e) => e.toString()).toList(),
    );
  }
}
