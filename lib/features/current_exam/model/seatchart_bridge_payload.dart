import 'dart:convert';
import 'dart:math' as math;

import 'sprint2_models.dart';

/// Randomly selects an unoccupied seat code from [allSeats].
///
/// Returns `null` when every seat in [allSeats] is already present in [occupiedSeats].
abstract final class RandomSeatAllocator {
  static String? pickAvailableSeat({
    required List<String> allSeats,
    required Set<String> occupiedSeats,
    math.Random? random,
  }) {
    if (allSeats.isEmpty) return null;
    final available = <String>[
      for (final code in allSeats)
        if (!occupiedSeats.contains(code)) code,
    ];
    if (available.isEmpty) return null;
    final rng = random ?? math.Random();
    return available[rng.nextInt(available.length)];
  }
}

/// Serializable seat entry pushed from Flutter's MVVM state into the live
/// TypeScript `seatchart` WebView page.
class SeatMapSeatPayload {
  const SeatMapSeatPayload({
    required this.seatCode,
    required this.matricId,
    required this.studentName,
    required this.firstName,
    required this.section,
    required this.isCheckedOut,
    required this.isVerified,
  });

  final String seatCode;
  final String matricId;
  final String studentName;
  final String firstName;
  final String section;
  final bool isCheckedOut;
  final bool isVerified;

  factory SeatMapSeatPayload.fromAttendance(ExamAttendance attendance) {
    return SeatMapSeatPayload(
      seatCode: attendance.seatCode,
      matricId: attendance.matricId,
      studentName: attendance.studentName,
      firstName: attendance.firstName,
      section: attendance.section,
      isCheckedOut: attendance.isCheckedOut,
      isVerified: attendance.isVerified,
    );
  }

  Map<String, dynamic> toJson() => {
        'seatCode': seatCode,
        'matricId': matricId,
        'studentName': studentName,
        'firstName': firstName,
        'section': section,
        'isCheckedOut': isCheckedOut,
        'isVerified': isVerified,
      };
}

/// Complete venue + live attendance + selection snapshot sent across the
/// `webview_flutter` JavaScript bridge (`window.SeatTapBridge.updateState`).
class SeatMapBridgeState {
  const SeatMapBridgeState({
    required this.rows,
    required this.columns,
    required this.aisle,
    required this.aisles,
    required this.venueType,
    required this.hall,
    required this.building,
    required this.occupants,
    required this.selectedSeats,
    required this.searchQuery,
  });

  final int rows;
  final int columns;
  final int aisle;
  final List<int> aisles;
  final VenueType venueType;
  final String hall;
  final String building;
  final List<SeatMapSeatPayload> occupants;
  final List<String> selectedSeats;
  final String searchQuery;

  factory SeatMapBridgeState.fromDomain({
    required Venue venue,
    required Map<String, ExamAttendance> bySeat,
    required List<String> selectedSeats,
    required String searchQuery,
  }) {
    final sortedCodes = bySeat.keys.toList()..sort();
    final resolvedAisles = venue.effectiveAisles;
    return SeatMapBridgeState(
      rows: math.max(1, venue.row),
      columns: math.max(1, venue.column),
      aisle: resolvedAisles.isNotEmpty
          ? resolvedAisles.first
          : venue.aisle.clamp(0, math.max(1, venue.column)),
      aisles: resolvedAisles,
      venueType: venue.type,
      hall: venue.hall,
      building: venue.building,
      occupants: [
        for (final code in sortedCodes) SeatMapSeatPayload.fromAttendance(bySeat[code]!),
      ],
      selectedSeats: [
        for (final s in selectedSeats) s.trim().toUpperCase(),
      ],
      searchQuery: searchQuery.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'venue': {
          'row': rows,
          'column': columns,
          'aisle': aisle,
          'aisles': aisles,
          'type': venueType.wireValue,
          'hall': hall,
          'building': building,
        },
        'occupants': [for (final o in occupants) o.toJson()],
        'selectedSeats': selectedSeats,
        'searchQuery': searchQuery,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// Incoming event posted by the TypeScript `seatchart` page via `SeatTapChannel.postMessage`.
sealed class SeatMapBridgeEvent {
  const SeatMapBridgeEvent();

  static SeatMapBridgeEvent? tryParse(String rawMessage) {
    try {
      final decoded = jsonDecode(rawMessage);
      if (decoded is! Map<String, dynamic>) return null;
      final type = decoded['type'] as String?;
      switch (type) {
        case 'ready':
          return const SeatMapBridgeReadyEvent();
        case 'seatTap':
          final seatCode = (decoded['seatCode'] as String?)?.trim().toUpperCase() ?? '';
          if (seatCode.isEmpty) return null;
          return SeatMapBridgeSeatTapEvent(seatCode);
        case 'selectionChanged':
          final rawList = decoded['selectedSeats'];
          if (rawList is! List) return null;
          final seats = rawList
              .map((e) => e.toString().trim().toUpperCase())
              .where((s) => s.isNotEmpty)
              .toList();
          return SeatMapBridgeSelectionChangedEvent(seats);
        case 'viewportChanged':
          final isDefault = decoded['isDefaultView'];
          final scale = decoded['scale'];
          if (isDefault is! bool) return null;
          return SeatMapBridgeViewportChangedEvent(
            isDefaultView: isDefault,
            scale: scale is num ? scale.toDouble() : 1.0,
          );
        default:
          return null;
      }
    } catch (_) {
      return null;
    }
  }
}

class SeatMapBridgeReadyEvent extends SeatMapBridgeEvent {
  const SeatMapBridgeReadyEvent();
}

class SeatMapBridgeSeatTapEvent extends SeatMapBridgeEvent {
  const SeatMapBridgeSeatTapEvent(this.seatCode);
  final String seatCode;
}

class SeatMapBridgeSelectionChangedEvent extends SeatMapBridgeEvent {
  const SeatMapBridgeSelectionChangedEvent(this.selectedSeats);
  final List<String> selectedSeats;
}

class SeatMapBridgeViewportChangedEvent extends SeatMapBridgeEvent {
  const SeatMapBridgeViewportChangedEvent({
    required this.isDefaultView,
    required this.scale,
  });
  final bool isDefaultView;
  final double scale;
}
