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

  static Exam? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final start = d?['startAt'];
    final end = d?['endAt'];
    // Skip malformed documents instead of crashing the whole list.
    if (d == null || start is! Timestamp || end is! Timestamp) return null;
    return Exam(
      id: doc.id,
      courseCode: (d['courseCode'] as String?) ?? '',
      courseName: (d['courseName'] as String?) ?? 'Untitled exam',
      venue: (d['venue'] as String?) ?? 'Venue TBC',
      startAt: start.toDate(),
      endAt: end.toDate(),
      totalSeats: (d['totalSeats'] as num?)?.toInt() ?? 0,
      checkedIn: (d['checkedIn'] as num?)?.toInt() ?? 0,
      invigilatorIds: List<String>.from(d['invigilatorIds'] as List? ?? const []),
    );
  }
}
