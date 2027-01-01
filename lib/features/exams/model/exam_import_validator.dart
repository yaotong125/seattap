import 'package:cloud_firestore/cloud_firestore.dart';

import '../../current_exam/model/sprint2_models.dart';
import 'exam.dart';

/// Structured exam record validated after AI schedule inference from CSV, XLSX, or PDF.
class ImportedExamRecord {
  const ImportedExamRecord({
    required this.courseCode,
    required this.courseName,
    required this.building,
    required this.hall,
    required this.startAt,
    required this.endAt,
    this.courseCodes = const [],
    this.sections = const [],
    this.invigilatorIds = const [],
    this.totalSeats = 24,
  });

  final String courseCode;

  /// All course codes attached to this session (supports cross-listed courses
  /// like `SECI2143 and SECI1143` or `SCSE3203/SECJ3303`).
  final List<String> courseCodes;

  final String courseName;
  final String building;
  final String hall;
  final DateTime startAt;
  final DateTime endAt;
  final List<String> sections;
  final List<String> invigilatorIds;
  final int totalSeats;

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

  String get venueDisplay {
    final b = building.trim();
    final h = hall.trim();
    if (b.isNotEmpty && h.isNotEmpty) return '$b · $h';
    if (h.isNotEmpty) return h;
    if (b.isNotEmpty) return b;
    return 'Venue TBC';
  }

  /// Deterministic Firestore document ID preventing collisions when:
  /// - two distinct courses share a merged venue & time (`SECR1013` vs `SCSR1013`), or
  /// - the same course splits sections across rows in the same slot.
  String get documentId {
    String clean(String s) =>
        s.trim().replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
    final y = startAt.year.toString().padLeft(4, '0');
    final m = startAt.month.toString().padLeft(2, '0');
    final d = startAt.day.toString().padLeft(2, '0');
    final hh = startAt.hour.toString().padLeft(2, '0');
    final mm = startAt.minute.toString().padLeft(2, '0');
    final codeSlug = clean(effectiveCourseCodes.join('_'));
    final venueSlug = clean('${building}_$hall');
    final secSlug = sections.isEmpty ? 'ALL' : clean(sections.join('_'));
    return '${codeSlug.isEmpty ? 'COURSE' : codeSlug}_'
        '${venueSlug.isEmpty ? 'VENUE' : venueSlug}_'
        '$y$m${d}_$hh$mm'
        '_$secSlug';
  }

  /// Note: Intentionally omits `no_of_attendees` and `checkedIn` so re-importing
  /// an existing exam slot with `SetOptions(merge: true)` never wipes live attendance.
  /// `ExamRepository.importExams` initializes them to `0` only on brand-new documents.
  Map<String, dynamic> toFirestoreMap() => {
        'code': courseCode,
        'courseCode': courseCode,
        'courseCodes': effectiveCourseCodes,
        'courseName': courseName,
        'building': building,
        'hall': hall,
        'venue': venueDisplay,
        'sections': sections,
        'invigilators': invigilatorIds,
        'invigilatorIds': invigilatorIds,
        'totalSeats': totalSeats,
        'startTime': Timestamp.fromDate(startAt),
        'endTime': Timestamp.fromDate(endAt),
        'startAt': Timestamp.fromDate(startAt),
        'endAt': Timestamp.fromDate(endAt),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Validates and normalizes AI-inferred exam schedule JSON objects into
/// [ImportedExamRecord] instances aligned with SeatTap's Firestore schema and
/// the real UTM examination timetable edge cases.
abstract final class ExamImportDataValidator {
  static const int defaultSeatCount = 24;
  static const Duration defaultExamDuration = Duration(hours: 3);

  static List<ImportedExamRecord> validateRecords(
    List<Map<String, dynamic>> rawItems,
  ) {
    final results = <ImportedExamRecord>[];
    for (final raw in rawItems) {
      final normalized = <String, dynamic>{
        for (final entry in raw.entries)
          _normalizeKey(entry.key): entry.value,
      };
      final record = _validateSingle(normalized);
      if (record != null) results.add(record);
    }
    return results;
  }

  static ImportedExamRecord? _validateSingle(Map<String, dynamic> m) {
    String pickStr(List<String> keys) {
      for (final k in keys) {
        final v = m[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      return '';
    }

    final courseCodes = _extractCourseCodes(m);
    final rawName = pickStr(['coursename', 'name', 'title', 'subject', 'subjectname']);
    if (courseCodes.isEmpty && rawName.isEmpty) return null;

    final primaryCode = courseCodes.isNotEmpty
        ? courseCodes.first
        : rawName.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '');
    final resolvedCodes = courseCodes.isNotEmpty ? courseCodes : [primaryCode];
    final courseName = rawName.isNotEmpty ? _collapseWhitespace(rawName) : primaryCode;

    final (building, hall) = _extractVenue(
      rawBuilding: pickStr(['building', 'block', 'faculty']),
      rawHall: pickStr(['hall', 'room', 'examhall']),
      rawVenue: pickStr(['venue', 'location']),
    );
    if (hall.isEmpty && building.isEmpty) return null;

    final dateRaw = pickStr(['date', 'examdate', 'day']);
    final startRaw = pickStr(['starttime', 'startat', 'start', 'time']);
    final endRaw = pickStr(['endtime', 'endat', 'end']);

    final (startAt, endAt) = _resolveDateTimes(
      dateRaw: dateRaw,
      startRaw: startRaw,
      endRaw: endRaw,
    );
    if (startAt == null) return null;

    final sections = _extractSections(m['sections'] ?? m['section']);
    final invigilators = _extractInvigilators(
      m['invigilators'] ?? m['invigilatorids'] ?? m['invigilator'],
    );
    final totalSeats = _extractTotalSeats(
      m['totalstudents'] ?? m['totalseats'] ?? m['seats'] ?? m['capacity'],
    );

    return ImportedExamRecord(
      courseCode: primaryCode,
      courseCodes: resolvedCodes,
      courseName: courseName,
      building: building,
      hall: hall,
      startAt: startAt,
      endAt: endAt,
      sections: sections,
      invigilatorIds: invigilators,
      totalSeats: totalSeats,
    );
  }

  static List<String> _extractCourseCodes(Map<String, dynamic> m) {
    final codes = <String>[];
    final seen = <String>{};

    void addCandidate(String raw) {
      final text = raw.trim();
      if (text.isEmpty) return;

      // Split cross-listed course strings like "SECI2143 and SECI1143" or "SCSE3203/SECJ3303"
      final codeMatches = RegExp(r'\b([A-Z]{3,4}\d{4}[A-Z]?)\b', caseSensitive: false)
          .allMatches(text);
      if (codeMatches.isNotEmpty) {
        for (final match in codeMatches) {
          final c = match.group(1)!.toUpperCase();
          if (seen.add(c)) codes.add(c);
        }
        return;
      }

      final fallbackParts = text.split(RegExp(r'\s*(?:/|,|&|\band\b)\s*', caseSensitive: false));
      for (final p in fallbackParts) {
        final cleaned = p.trim().toUpperCase();
        if (cleaned.isNotEmpty && seen.add(cleaned)) codes.add(cleaned);
      }
    }

    final listVal = m['coursecodes'];
    if (listVal is List) {
      for (final item in listVal) {
        addCandidate(item.toString());
      }
    } else if (listVal != null) {
      addCandidate(listVal.toString());
    }

    for (final k in ['code', 'coursecode', 'subjectcode', 'course']) {
      final v = m[k];
      if (v != null && v.toString().trim().isNotEmpty) {
        addCandidate(v.toString());
      }
    }
    return codes;
  }

  static (String building, String hall) _extractVenue({
    required String rawBuilding,
    required String rawHall,
    required String rawVenue,
  }) {
    var building = rawBuilding.trim();
    var hall = _collapseWhitespace(rawHall);
    final venueClean = _collapseWhitespace(rawVenue);

    final sourceForBlock = building.isNotEmpty ? building : venueClean;
    final blockMatch = RegExp(
      r'\b(?:block|blok)\s+([A-Z]?\d{2,3}[A-Z]?)\b',
      caseSensitive: false,
    ).firstMatch(sourceForBlock);

    if (blockMatch != null) {
      building = blockMatch.group(1)!.toUpperCase();
    } else if (RegExp(r'^[A-Z]?\d{2,3}[A-Z]?$', caseSensitive: false).hasMatch(building)) {
      building = building.toUpperCase();
    } else if (building.isNotEmpty) {
      building = _collapseWhitespace(building);
    }

    if (hall.isEmpty && venueClean.isNotEmpty) {
      var stripped = venueClean.replaceAll(
        RegExp(r'[,·\-–]?\s*\b(?:block|blok)\s+[A-Z]?\d{2,3}[A-Z]?\b', caseSensitive: false),
        '',
      );
      stripped = stripped.replaceAll(RegExp(r'\s*[,·\-–]\s*$'), '').trim();
      hall = stripped.isNotEmpty ? _collapseWhitespace(stripped) : venueClean;
    }

    if (hall.isNotEmpty && building.isNotEmpty) {
      // Remove duplicate trailing "Block N24" if the AI repeated it inside `hall`.
      final cleanedHall = hall
          .replaceAll(
            RegExp(r'[,·\-–]?\s*\b(?:block|blok)\s+[A-Z]?\d{2,3}[A-Z]?\b', caseSensitive: false),
            '',
          )
          .replaceAll(RegExp(r'\s*[,·\-–]\s*$'), '')
          .trim();
      if (cleanedHall.isNotEmpty) {
        hall = _collapseWhitespace(cleanedHall);
      }
    }

    return (building, hall);
  }

  static (DateTime?, DateTime) _resolveDateTimes({
    required String dateRaw,
    required String startRaw,
    required String endRaw,
  }) {
    final now = DateTime.now();
    DateTime? startAt = DateTime.tryParse(startRaw);
    DateTime? endAt = DateTime.tryParse(endRaw);

    if (startAt == null) {
      final baseDate = _parseDateOnly(dateRaw);
      if (baseDate == null) return (null, now);

      var sPart = startRaw;
      var ePart = endRaw;
      final rangeMatch = RegExp(
        r'(\d{1,2}:\d{2}\s*(?:AM|PM)?)\s*(?:-|–|to)\s*(\d{1,2}:\d{2}\s*(?:AM|PM)?)',
        caseSensitive: false,
      ).firstMatch(startRaw);
      if (rangeMatch != null) {
        sPart = rangeMatch.group(1)!.trim();
        if (ePart.isEmpty) ePart = rangeMatch.group(2)!.trim();
      }

      startAt = _combineDateAndTime(baseDate, sPart);
      if (startAt == null) return (null, now);
      if (endAt == null && ePart.isNotEmpty) {
        endAt = _combineDateAndTime(baseDate, ePart);
      }
    }

    if (endAt == null || !endAt.isAfter(startAt)) {
      endAt = startAt.add(defaultExamDuration);
    }
    return (startAt, endAt);
  }

  static DateTime? _parseDateOnly(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final iso = DateTime.tryParse(trimmed);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    final dmy = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(trimmed);
    if (dmy != null) {
      final d = int.parse(dmy.group(1)!);
      final mo = int.parse(dmy.group(2)!);
      final y = int.parse(dmy.group(3)!);
      return DateTime(y, mo, d);
    }

    const months = {
      'jan': 1, 'january': 1,
      'feb': 2, 'february': 2,
      'mar': 3, 'march': 3,
      'apr': 4, 'april': 4,
      'may': 5,
      'jun': 6, 'june': 6,
      'jul': 7, 'july': 7,
      'aug': 8, 'august': 8,
      'sep': 9, 'sept': 9, 'september': 9,
      'oct': 10, 'october': 10,
      'nov': 11, 'november': 11,
      'dec': 12, 'december': 12,
    };
    final verbal = RegExp(
      r'(\d{1,2})\s+([A-Za-z]+)\s+(\d{4})',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (verbal != null) {
      final d = int.parse(verbal.group(1)!);
      final mo = months[verbal.group(2)!.toLowerCase()];
      final y = int.parse(verbal.group(3)!);
      if (mo != null) return DateTime(y, mo, d);
    }
    return null;
  }

  static DateTime? _combineDateAndTime(DateTime baseDate, String timeRaw) {
    final trimmed = timeRaw.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$', caseSensitive: false)
        .firstMatch(trimmed);
    if (match == null) return null;
    var hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    final meridiem = match.group(3)?.toUpperCase();
    if (meridiem == 'PM' && hour < 12) hour += 12;
    if (meridiem == 'AM' && hour == 12) hour = 0;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return DateTime(baseDate.year, baseDate.month, baseDate.day, hour, minute);
  }

  static List<String> _extractSections(Object? raw) {
    if (raw == null) return const [];
    final tokens = <String>[];
    if (raw is List) {
      for (final item in raw) {
        final str = item.toString().trim();
        if (str.isEmpty) continue;
        // Preserve named single-student entries like "1. DEVINDA WEERASINGHE DOLAPIHILLEGE"
        if (RegExp(r'^\d+\.\s+[A-Za-z]').hasMatch(str)) {
          tokens.add(_collapseWhitespace(str));
        } else {
          tokens.addAll(str.split(RegExp(r'[,;/|&]+')));
        }
      }
    } else {
      final str = raw.toString().trim();
      if (str.isEmpty) return const [];
      if (RegExp(r'^\d+\.\s+[A-Za-z]').hasMatch(str)) {
        tokens.add(_collapseWhitespace(str));
      } else {
        tokens.addAll(str.split(RegExp(r'[,;/|&]+')));
      }
    }

    final result = <String>{};
    for (final rawToken in tokens) {
      final token = rawToken.trim();
      if (token.isEmpty) continue;
      if (token.toUpperCase() == 'ALL') return const [];
      if (RegExp(r'^\d+\.\s+[A-Za-z]').hasMatch(token)) {
        result.add(token);
      } else {
        final norm = normalizeSectionCode(token);
        if (norm.isNotEmpty) result.add(norm);
      }
    }
    final list = result.toList()..sort();
    return list;
  }

  static List<String> _extractInvigilators(Object? raw) {
    if (raw == null) return const [];
    final items = raw is List
        ? raw.map((e) => e.toString())
        : raw.toString().split(RegExp(r'[\n,;|]+'));
    final result = <String>[];
    final seenKeys = <String>{};
    for (final item in items) {
      final cleaned = cleanInvigilatorName(item);
      if (cleaned.isEmpty) continue;
      final key = normalizeInvigilatorLookupKey(cleaned);
      if (key.isEmpty || seenKeys.add(key)) {
        result.add(cleaned);
      }
    }
    return result;
  }

  static int _extractTotalSeats(Object? raw) {
    if (raw == null) return defaultSeatCount;
    if (raw is num) {
      final v = raw.toInt();
      return v > 0 ? v : defaultSeatCount;
    }
    final cleaned = raw.toString().trim();
    final direct = int.tryParse(cleaned);
    if (direct != null && direct > 0) return direct;
    // Non-numeric strings such as "STUDENT FKT" safely fall back to defaultSeatCount.
    return defaultSeatCount;
  }

  static String _normalizeKey(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  static String _collapseWhitespace(String raw) =>
      raw.replaceAll(RegExp(r'\s+'), ' ').trim();
}
