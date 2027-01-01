import '../../../core/widgets/status_view.dart';
import 'sprint2_models.dart';

enum ScanActionMode {
  takeAttendance,
  checkOut,
  verifySeat;

  String badgeLabel(String? targetSeatCode) => switch (this) {
        ScanActionMode.takeAttendance => 'Take Attendance',
        ScanActionMode.checkOut => 'Check Out',
        ScanActionMode.verifySeat =>
          'Verifying · Seat ${(targetSeatCode == null || targetSeatCode.isEmpty) ? '—' : targetSeatCode}',
      };
}

enum OutcomeReturnTarget {
  /// Returns to the Current Exam seat map screen.
  currentExam,

  /// Returns to the active Scan NFC screen.
  scanNfc,
}

enum OutcomeIconKind {
  check,
  verify,
  error,
  info,
  userOff,
}

/// Payload for status outcome screens.
class ScanOutcomeArgs {
  const ScanOutcomeArgs({
    required this.examId,
    required this.tone,
    required this.iconKind,
    required this.title,
    required this.message,
    required this.returnTarget,
    this.detailRows = const [],
    this.returnScanMode,
    this.returnSeatCode,
  });

  final String examId;
  final StatusTone tone;
  final OutcomeIconKind iconKind;
  final String title;
  final String message;
  final List<(String label, String value)> detailRows;
  final OutcomeReturnTarget returnTarget;
  final ScanActionMode? returnScanMode;
  final String? returnSeatCode;
}

/// Immutable payload for the Holographic Seat Pass (`Ticket Info`) screen.
class TicketInfoArgs {
  const TicketInfoArgs({
    required this.examId,
    required this.courseCode,
    required this.studentName,
    required this.matricId,
    required this.section,
    required this.seatCode,
    required this.venueDisplay,
    required this.startTime,
    required this.endTime,
    this.venue,
  });

  final String examId;
  final String courseCode;
  final String studentName;
  final String matricId;
  final String section;
  final String seatCode;
  final String venueDisplay;
  final DateTime startTime;
  final DateTime endTime;
  final Venue? venue;

  factory TicketInfoArgs.fromCheckIn({
    required ExamAttendance attendance,
    required ExamSessionInfo session,
  }) {
    return TicketInfoArgs(
      examId: session.examId,
      courseCode: session.courseCodesDisplay,
      studentName: attendance.studentName,
      matricId: attendance.matricId,
      section: attendance.section,
      seatCode: attendance.seatCode,
      venueDisplay: session.venue.displayName,
      startTime: session.startTime,
      endTime: session.endTime,
      venue: session.venue,
    );
  }
}
