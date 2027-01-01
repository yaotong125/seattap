import 'dart:math' as math;

import 'sprint2_models.dart';

/// Allocates available exam seats either uniformly at random or in deterministic
/// row-major sequential order (`A1, A2, ...`).
abstract final class RandomSeatAllocator {
  /// Picks a single unoccupied seat code from [allSeats].
  ///
  /// When [randomize] is `true` (default), chooses uniformly at random.
  /// When [randomize] is `false`, chooses the first unoccupied seat sequentially.
  /// Returns `null` when all seats are occupied.
  static String? pickAvailableSeat({
    required List<String> allSeats,
    required Set<String> occupiedSeats,
    bool randomize = true,
    math.Random? random,
  }) {
    final occupiedNorm = {
      for (final s in occupiedSeats) normalizeSeatCode(s),
    };
    final available = <String>[
      for (final s in allSeats)
        if (!occupiedNorm.contains(normalizeSeatCode(s))) s.trim().toUpperCase(),
    ];
    if (available.isEmpty) return null;
    if (!randomize) return available.first;
    final rng = random ?? math.Random();
    return available[rng.nextInt(available.length)];
  }

  /// Resolves a check-in seat based on the invigilator's preference:
  /// - When [randomize] is `true`, assigns an unoccupied seat randomly.
  /// - When [randomize] is `false`, follows the manual assignment plan
  ///   ([plannedSeatForStudent]) if that seat is available; otherwise picks the
  ///   first unoccupied seat (preferring seats not reserved for other students).
  static String? pickSeatForCheckIn({
    required List<String> allSeats,
    required Set<String> occupiedSeats,
    required bool randomize,
    String? plannedSeatForStudent,
    Set<String> reservedSeatsForOthers = const {},
    math.Random? random,
  }) {
    final occupiedNorm = {
      for (final s in occupiedSeats) normalizeSeatCode(s),
    };
    final available = <String>[
      for (final s in allSeats)
        if (!occupiedNorm.contains(normalizeSeatCode(s))) normalizeSeatCode(s),
    ];
    if (available.isEmpty) return null;

    if (randomize) {
      final rng = random ?? math.Random();
      return available[rng.nextInt(available.length)];
    }

    if (plannedSeatForStudent != null && plannedSeatForStudent.trim().isNotEmpty) {
      final normPlanned = normalizeSeatCode(plannedSeatForStudent);
      if (available.contains(normPlanned)) {
        return normPlanned;
      }
    }

    final reservedNorm = {
      for (final s in reservedSeatsForOthers) normalizeSeatCode(s),
    };
    for (final seat in available) {
      if (!reservedNorm.contains(seat)) {
        return seat;
      }
    }
    return available.first;
  }

  /// Normalizes a seat code such as `"b02"` or `" B2 "` into `"B2"`.
  static String normalizeSeatCode(String raw) {
    final cleaned = raw.trim().toUpperCase();
    final match = RegExp(r'^([A-Z]{1,2})0*([1-9]\d{0,2})$').firstMatch(cleaned);
    if (match != null) {
      return '${match.group(1)}${match.group(2)}';
    }
    return cleaned;
  }
}

/// Pure matcher used by the native seat map to highlight exact seat codes or
/// matching occupants (student name / Matric ID) without false positives.
abstract final class SeatSearchMatcher {
  static final RegExp _seatCodePattern = RegExp(
    r'^(?:seat\s*[:#-]?\s*)?([a-zA-Z]{1,2})\s*-?\s*0*([1-9]\d{0,2})$',
    caseSensitive: false,
  );

  /// Parses [rawQuery] as a canonical seat code (e.g. `"Seat b02"` -> `"B2"`).
  /// Returns `null` for partial inputs (`"A"`, `"1"`) or Matric IDs (`"A22EC0123"`, `"B220001"`).
  static String? normalizeSeatCodeQuery(String rawQuery) {
    final collapsed = rawQuery.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (collapsed.isEmpty) return null;
    final match = _seatCodePattern.firstMatch(collapsed);
    if (match == null) return null;
    final row = match.group(1)!.toUpperCase();
    final col = int.tryParse(match.group(2)!);
    if (col == null || col <= 0 || col > 999) return null;
    return '$row$col';
  }

  /// Returns `true` if [seatCode] or its [occupant] matches [rawQuery].
  ///
  /// Seat-code queries match only exact seat codes (preventing `"A2"` from
  /// matching `"A20"`, `"AA2"`, or Matric ID `"A22EC0123"`).
  static bool matchesQuery({
    required String rawQuery,
    required String seatCode,
    required ExamAttendance? occupant,
  }) {
    final collapsed = rawQuery.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (collapsed.isEmpty) return false;

    final querySeat = normalizeSeatCodeQuery(collapsed);
    if (querySeat != null) {
      return RandomSeatAllocator.normalizeSeatCode(seatCode) == querySeat;
    }

    if (occupant == null) return false;
    final qLower = collapsed.toLowerCase();
    if (qLower.length < 2) return false;

    final nameNorm = occupant.studentName.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    final matricNorm = occupant.matricId.trim().toLowerCase();
    return nameNorm.contains(qLower) || matricNorm.contains(qLower);
  }

  /// Evaluates whether a seat should display the orange highlight box.
  static bool isSeatHighlighted({
    required String seatCode,
    required ExamAttendance? occupant,
    String? highlightedSeatCode,
    String searchQuery = '',
  }) {
    if (highlightedSeatCode != null && highlightedSeatCode.trim().isNotEmpty) {
      final target = normalizeSeatCodeQuery(highlightedSeatCode) ??
          RandomSeatAllocator.normalizeSeatCode(highlightedSeatCode);
      return RandomSeatAllocator.normalizeSeatCode(seatCode) == target;
    }
    if (searchQuery.trim().isNotEmpty) {
      return matchesQuery(
        rawQuery: searchQuery,
        seatCode: seatCode,
        occupant: occupant,
      );
    }
    return false;
  }
}
