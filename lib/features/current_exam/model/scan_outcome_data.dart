import '../../../core/widgets/status_view.dart';
import 'sprint2_models.dart';

enum ScanActionMode {
  takeAttendance,
  checkOut,
  verifySeat;

  String badgeLabel(String? targetSeatCode) => switch (this) {
        ScanActionMode.takeAttendance => 'Mode: Take Attendance',
        ScanActionMode.checkOut => 'Mode: Check Out',
        ScanActionMode.verifySeat =>
          'Verifying · Seat ${(targetSeatCode == null || targetSeatCode.isEmpty) ? '—' : targetSeatCode}',
      };
}

enum OutcomeReturnTarget {
  /// Row 4 outcomes return to the Current Exam seat map screen.
  currentExam,

  /// Row 5 outcomes & Ticket Info return to the active Scan NFC screen.
  scanNfc,
}

enum OutcomeIconKind {
  check,
  verify,
  error,
  info,
  userOff,
}

/// Immutable ViewModel presentation payload for Row 4 & Row 5 `StatusView` outcome pages.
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

  factory TicketInfoArgs.fromCheckIn({
    required ExamAttendance attendance,
    required ExamSessionInfo session,
  }) {
    return TicketInfoArgs(
      examId: session.examId,
      courseCode: session.code,
      studentName: attendance.studentName,
      matricId: attendance.matricId,
      section: attendance.section,
      seatCode: attendance.seatCode,
      venueDisplay: session.venue.displayName,
      startTime: session.startTime,
      endTime: session.endTime,
    );
  }
}
