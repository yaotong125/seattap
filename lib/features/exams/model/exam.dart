import 'package:cloud_firestore/cloud_firestore.dart';

enum ExamStatus { upcoming, ongoing, completed }

const _invigilatorHonorifics = {
  'assoc',
  'prof',
  'ts',
  'ir',
  'dr',
  'mr',
  'mrs',
  'ms',
  'miss',
  'en',
  'encik',
  'pn',
  'puan',
  'cik',
  'hj',
  'hjh',
  'haji',
  'hajah',
  'dato',
  "dato'",
  'datuk',
};

/// Cleans timetable artifacts from an invigilator name (curly apostrophes,
/// leading `*`/bullet markers, and trailing `(P)` chief markers).
String cleanInvigilatorName(String raw) {
  var text = raw.replaceAll(RegExp(r'[\u2018\u2019\u02BC]'), "'");
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  text = text.replaceFirst(RegExp(r'^[*•\-–]+\s*'), '');
  text = text.replaceFirst(RegExp(r'\s*\((?:P|Chief|Ketua)\)\s*$', caseSensitive: false), '');
  return text.trim();
}

/// Normalizes an invigilator name or ID into a stable matching/dedup key.
/// UIDs, staff IDs, and emails stay intact; lecturer names strip honorifics.
String normalizeInvigilatorLookupKey(String raw) {
  final cleaned = cleanInvigilatorName(raw).toLowerCase();
  if (cleaned.isEmpty) return '';
  if ((cleaned.contains('@') && !cleaned.contains(' ')) || RegExp(r'\d').hasMatch(cleaned)) {
    return cleaned;
  }
  final tokens = cleaned
      .split(RegExp(r'\s+'))
      .map((t) => t.replaceAll(RegExp(r'[.,]'), ''))
      .where((t) => t.isNotEmpty && !_invigilatorHonorifics.contains(t))
      .toList();
  if (tokens.isEmpty) return cleaned;
  return tokens.join(' ');
}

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
    this.authInvigilatorTokens = const [],
    this.courseCodes = const [],
    this.building = '',
    this.hall = '',
    this.sections = const [],
  });

  final String id;
  final String courseCode;
  final List<String> courseCodes;
  final String courseName;
  final String venue;
  final DateTime startAt;
  final DateTime endAt;
  final int totalSeats;
  final int checkedIn;
  final List<String> invigilatorIds;

  /// Combined display names, UIDs, and staff IDs used when matching assignments.
  final List<String> authInvigilatorTokens;

  final String building;
  final String hall;
  final List<String> sections;

  List<String> get effectiveCourseCodes {
    final set = <String>{
      if (courseCode.trim().isNotEmpty) courseCode.trim().toUpperCase(),
      for (final c in courseCodes)
        if (c.trim().isNotEmpty) c.trim().toUpperCase(),
    };
    return set.toList();
  }

  String get courseCodesDisplay {
    final codes = effectiveCourseCodes;
    return codes.isEmpty ? courseCode : codes.join(' / ');
  }

  /// Derived from the schedule so status never drifts out of date.
  ExamStatus statusAt(DateTime now) {
    if (now.isBefore(startAt)) return ExamStatus.upcoming;
    if (now.isBefore(endAt)) return ExamStatus.ongoing;
    return ExamStatus.completed;
  }

  double get checkInRatio => totalSeats == 0 ? 0 : (checkedIn / totalSeats).clamp(0, 1);

  bool isOnDay(DateTime day) =>
      startAt.year == day.year && startAt.month == day.month && startAt.day == day.day;

  /// Unique invigilator count across [exams], deduplicated by normalized key.
  /// Kept in Dart because Firestore count() cannot compute DISTINCT across arrays.
  static int uniqueInvigilatorCount(Iterable<Exam> exams) => {
        for (final e in exams)
          for (final id in e.invigilatorIds)
            if (normalizeInvigilatorLookupKey(id).isNotEmpty)
              normalizeInvigilatorLookupKey(id),
      }.length;

  /// Parses current and legacy exam document field shapes.
  static Exam? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    if (d == null) return null;
    final start = d['startTime'] ?? d['startAt'];
    final end = d['endTime'] ?? d['endAt'];
    if (start is! Timestamp || end is! Timestamp) return null;

    final code = ((d['code'] as String?) ?? (d['courseCode'] as String?) ?? '').trim();
    final rawCourseCodes = (d['courseCodes'] as List?) ?? const [];
    final courseCodes = rawCourseCodes
        .map((e) => e.toString().trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toList();
    final name = ((d['courseName'] as String?) ?? '').trim();
    final building = ((d['building'] as String?) ?? '').trim();
    final hall = ((d['hall'] as String?) ?? '').trim();
    final legacyVenue = ((d['venue'] as String?) ?? '').trim();
    final resolvedVenue = legacyVenue.isNotEmpty
        ? legacyVenue
        : (building.isNotEmpty && hall.isNotEmpty
            ? '$building · $hall'
            : (hall.isNotEmpty ? hall : (building.isNotEmpty ? building : 'Venue TBC')));

    final invigilatorsList = (d['invigilators'] as List?)?.map((e) => e.toString()).toList();
    final invigilatorIdsList = (d['invigilatorIds'] as List?)?.map((e) => e.toString()).toList();
    final rawInvigilators = invigilatorsList ?? invigilatorIdsList ?? const <String>[];
    final authTokens = <String>{
      ...?invigilatorsList,
      ...?invigilatorIdsList,
    }.where((e) => e.trim().isNotEmpty).toList();
    final rawSections = (d['sections'] as List?) ?? const [];
    final checkedIn =
        (d['no_of_attendees'] as num?)?.toInt() ?? (d['checkedIn'] as num?)?.toInt() ?? 0;
    final totalSeats = (d['totalSeats'] as num?)?.toInt() ?? 24;

    return Exam(
      id: doc.id,
      courseCode: code,
      courseCodes: courseCodes.isNotEmpty
          ? courseCodes
          : (code.isNotEmpty ? [code.toUpperCase()] : const []),
      courseName: name.isNotEmpty ? name : (code.isNotEmpty ? code : 'Untitled exam'),
      venue: resolvedVenue,
      startAt: start.toDate(),
      endAt: end.toDate(),
      totalSeats: totalSeats,
      checkedIn: checkedIn,
      invigilatorIds: rawInvigilators,
      authInvigilatorTokens: authTokens,
      building: building,
      hall: hall,
      sections: rawSections.map((e) => e.toString()).toList(),
    );
  }
}
