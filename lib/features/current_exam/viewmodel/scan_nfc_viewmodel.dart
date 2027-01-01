import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/in_app_messaging_service.dart';
import '../../../core/services/nfc_service.dart';
import '../../../core/services/seat_allocation_preference.dart';
import '../../../core/services/sound_effect_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_view.dart';
import '../model/current_exam_repository.dart';
import '../model/enrollment_verification_service.dart';
import '../model/scan_outcome_data.dart';
import '../model/sprint2_models.dart';

/// Navigation decision returned when a scan (NFC or manual Matric ID) completes.
sealed class ScanNavigationDecision {
  const ScanNavigationDecision();
}

class NavigateToTicketInfo extends ScanNavigationDecision {
  const NavigateToTicketInfo(this.ticket);
  final TicketInfoArgs ticket;
}

class NavigateToScanOutcome extends ScanNavigationDecision {
  const NavigateToScanOutcome(this.outcome);
  final ScanOutcomeArgs outcome;
}

class ScanSessionKey {
  const ScanSessionKey({
    required this.examId,
    required this.mode,
    this.targetSeatCode,
  });

  final String examId;
  final ScanActionMode mode;
  final String? targetSeatCode;

  @override
  bool operator ==(Object other) =>
      other is ScanSessionKey &&
      other.examId == examId &&
      other.mode == mode &&
      other.targetSeatCode == targetSeatCode;

  @override
  int get hashCode => Object.hash(examId, mode, targetSeatCode);
}

class ScanNfcState {
  const ScanNfcState({
    this.availability = NfcScanAvailability.enabled,
    this.isProcessing = false,
    this.tagError,
  });

  final NfcScanAvailability availability;
  final bool isProcessing;
  final String? tagError;

  ScanNfcState copyWith({
    NfcScanAvailability? availability,
    bool? isProcessing,
    String? tagError,
    bool clearTagError = false,
  }) {
    return ScanNfcState(
      availability: availability ?? this.availability,
      isProcessing: isProcessing ?? this.isProcessing,
      tagError: clearTagError ? null : (tagError ?? this.tagError),
    );
  }
}

class ScanNfcViewModel extends Notifier<ScanNfcState> {
  ScanNfcViewModel(this.sessionKey);
  final ScanSessionKey sessionKey;

  @override
  ScanNfcState build() {
    final nfc = ref.read(nfcServiceProvider);
    final fiam = ref.read(inAppMessagingServiceProvider);
    ref.onDispose(() {
      nfc.stopSession();
      fiam.setSuppressed(false);
    });
    return const ScanNfcState();
  }

  /// Starts hardware NFC polling for Type 2 NTAG215 cards and reports outcomes to [onDecision].
  Future<void> startNfcListening(
    void Function(ScanNavigationDecision decision) onDecision,
  ) async {
    await ref.read(inAppMessagingServiceProvider).setSuppressed(true);
    final nfc = ref.read(nfcServiceProvider);
    final availability = await nfc.checkAvailability();
    if (!ref.mounted) return;
    state = state.copyWith(availability: availability);

    if (availability != NfcScanAvailability.enabled) return;

    await nfc.startSession(
      onMatricId: (matricId) async {
        final decision = await submitMatricId(matricId);
        if (decision != null && ref.mounted) {
          onDecision(decision);
        }
      },
      onTagError: (message) async {
        if (!ref.mounted) return;
        state = state.copyWith(tagError: message);
        await _playCue(SoundCue.error);
      },
    );
  }

  Future<void> stopNfcListening() => ref.read(nfcServiceProvider).stopSession();

  void clearTagError() {
    if (state.tagError != null) {
      state = state.copyWith(clearTagError: true);
    }
  }

  /// Shared pipeline for hardware NTAG215 scans and manual Matric ID entry.
  Future<ScanNavigationDecision?> submitMatricId(String rawMatricId) async {
    final trimmed = rawMatricId.trim().toUpperCase();
    if (trimmed.isEmpty || state.isProcessing) return null;

    state = state.copyWith(isProcessing: true, clearTagError: true);
    try {
      final repo = ref.read(currentExamRepositoryProvider);
      switch (sessionKey.mode) {
        case ScanActionMode.takeAttendance:
          return await _handleTakeAttendance(repo, trimmed);
        case ScanActionMode.checkOut:
          return await _handleCheckOut(repo, trimmed);
        case ScanActionMode.verifySeat:
          return await _handleVerifySeat(repo, trimmed);
      }
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isProcessing: false);
      }
    }
  }

  Future<ScanNavigationDecision> _handleTakeAttendance(
    CurrentExamRepository repo,
    String matricId,
  ) async {
    final randomSeatAssignment = ref.read(randomSeatAssignmentEnabledProvider);
    final outcome = await repo.checkInStudent(
      examId: sessionKey.examId,
      rawMatricId: matricId,
      randomSeatAssignment: randomSeatAssignment,
    );

    switch (outcome) {
      case CheckInSuccess(:final attendance, :final session):
        await _playCue(SoundCue.success);
        return NavigateToTicketInfo(
          TicketInfoArgs.fromCheckIn(attendance: attendance, session: session),
        );

      case CheckInAlreadyCheckedIn(:final attendance):
        await _playCue(SoundCue.info);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.info,
            iconKind: OutcomeIconKind.info,
            title: 'Already Checked In',
            message: 'This student already has an assigned seat for this exam.',
            detailRows: [
              ('Student', formatStudentIdentity(attendance.studentName, attendance.matricId)),
              ('Seat Number', attendance.seatCode),
            ],
            returnTarget: OutcomeReturnTarget.scanNfc,
            returnScanMode: ScanActionMode.takeAttendance,
          ),
        );

      case CheckInInfoMismatched(:final stage, :final matricId, :final message, :final studentSection):
        await _playCue(SoundCue.error);
        final stageLabel = stage == VerificationStage.stage1CourseEnrollment
            ? 'Course Enrollment (Stage 1)'
            : 'Section Assignment (Stage 2)';
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.error,
            iconKind: OutcomeIconKind.error,
            title: 'Info Mismatched',
            message: message,
            detailRows: [
              ('Matric ID', matricId),
              ('Failed Check', stageLabel),
              if (studentSection != null && studentSection.isNotEmpty)
                ('Enrolled Section', 'Section $studentSection'),
            ],
            returnTarget: OutcomeReturnTarget.scanNfc,
            returnScanMode: ScanActionMode.takeAttendance,
          ),
        );

      case CheckInHallFull(:final matricId, :final venueDisplay):
        await _playCue(SoundCue.error);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.error,
            iconKind: OutcomeIconKind.error,
            title: 'No Seats Available',
            message: 'All seats in $venueDisplay are currently occupied.',
            detailRows: [('Matric ID', matricId)],
            returnTarget: OutcomeReturnTarget.scanNfc,
            returnScanMode: ScanActionMode.takeAttendance,
          ),
        );
    }
  }

  Future<ScanNavigationDecision> _handleCheckOut(
    CurrentExamRepository repo,
    String matricId,
  ) async {
    final outcome = await repo.checkOutStudent(
      examId: sessionKey.examId,
      rawMatricId: matricId,
    );

    switch (outcome) {
      case CheckOutSuccess(:final attendance):
        await _playCue(SoundCue.success);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.success,
            iconKind: OutcomeIconKind.check,
            title: 'Check Out Successful',
            message: 'Student exam submission and hall exit have been recorded.',
            detailRows: [
              ('Student', formatStudentIdentity(attendance.studentName, attendance.matricId)),
              ('Seat Number', attendance.seatCode.isEmpty ? 'Unassigned' : attendance.seatCode),
              (
                'Checked Out',
                Fmt.time(attendance.checkedOutAt ?? DateTime.now()),
              ),
            ],
            returnTarget: OutcomeReturnTarget.scanNfc,
            returnScanMode: ScanActionMode.checkOut,
          ),
        );

      case CheckOutAlreadyCheckedOut(:final attendance):
        await _playCue(SoundCue.info);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.info,
            iconKind: OutcomeIconKind.info,
            title: 'Already Checked Out',
            message: 'This student has already submitted their exam and checked out.',
            detailRows: [
              ('Student', formatStudentIdentity(attendance.studentName, attendance.matricId)),
              ('Seat Number', attendance.seatCode.isEmpty ? 'Unassigned' : attendance.seatCode),
              if (attendance.checkedOutAt != null)
                ('Checked Out', Fmt.time(attendance.checkedOutAt!)),
            ],
            returnTarget: OutcomeReturnTarget.scanNfc,
            returnScanMode: ScanActionMode.checkOut,
          ),
        );

      case CheckOutStudentNotFound(:final matricId):
        await _playCue(SoundCue.error);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.error,
            iconKind: OutcomeIconKind.userOff,
            title: 'Student Not Found',
            message:
                'This Matric ID is not checked in for this exam and cannot be checked out.',
            detailRows: [('Matric ID', matricId)],
            returnTarget: OutcomeReturnTarget.scanNfc,
            returnScanMode: ScanActionMode.checkOut,
          ),
        );
    }
  }

  Future<ScanNavigationDecision> _handleVerifySeat(
    CurrentExamRepository repo,
    String matricId,
  ) async {
    final seatCode = sessionKey.targetSeatCode ?? '';
    final outcome = await repo.verifySeat(
      examId: sessionKey.examId,
      seatCode: seatCode,
      rawMatricId: matricId,
    );

    switch (outcome) {
      case VerifySeatMatched(:final attendance):
        await _playCue(SoundCue.success);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.success,
            iconKind: OutcomeIconKind.verify,
            title: 'Info Matched',
            message:
                'Scanned matric card matches the student assigned to Seat ${attendance.seatCode}.',
            detailRows: [
              ('Student', formatStudentIdentity(attendance.studentName, attendance.matricId)),
              ('Seat Number', attendance.seatCode),
            ],
            returnTarget: OutcomeReturnTarget.currentExam,
          ),
        );

      case VerifySeatMismatched(
          :final seatCode,
          :final expected,
          :final scannedMatricId,
          :final scannedStudentName,
        ):
        await _playCue(SoundCue.error);
        final scannedLabel =
            (scannedStudentName == null || scannedStudentName.isEmpty)
                ? scannedMatricId
                : formatStudentIdentity(scannedStudentName, scannedMatricId);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.error,
            iconKind: OutcomeIconKind.error,
            title: 'Info Mismatched',
            message:
                'The scanned matric card does not match the student assigned to Seat $seatCode.',
            detailRows: [
              ('Expected', formatStudentIdentity(expected.studentName, expected.matricId)),
              ('Scanned', scannedLabel),
            ],
            returnTarget: OutcomeReturnTarget.currentExam,
          ),
        );

      case VerifySeatStudentNotFound(:final scannedMatricId):
        await _playCue(SoundCue.error);
        return NavigateToScanOutcome(
          ScanOutcomeArgs(
            examId: sessionKey.examId,
            tone: StatusTone.error,
            iconKind: OutcomeIconKind.userOff,
            title: 'Student Not Found',
            message: 'No active check-in record was found for this Matric ID in this exam.',
            detailRows: [('Scanned Matric ID', scannedMatricId)],
            returnTarget: OutcomeReturnTarget.currentExam,
          ),
        );
    }
  }

  Future<void> _playCue(SoundCue cue) async {
    final enabled = ref.read(soundEffectsEnabledProvider);
    await ref.read(soundEffectServiceProvider).play(cue, enabled: enabled);
  }
}

final scanNfcViewModelProvider =
    NotifierProvider.autoDispose.family<ScanNfcViewModel, ScanNfcState, ScanSessionKey>(
  ScanNfcViewModel.new,
);
