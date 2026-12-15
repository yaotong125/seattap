import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/in_app_messaging_service.dart';
import '../../../core/services/sound_effect_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/status_view.dart';
import '../model/current_exam_repository.dart';
import '../model/scan_outcome_data.dart';
import '../model/sprint2_models.dart';

enum SeatSheetMode {
  hidden,
  singleCompact,
  singleFull,
  swapPair,
}

final examSessionStreamProvider =
    StreamProvider.autoDispose.family<ExamSessionInfo?, String>((ref, examId) {
  return ref.watch(currentExamRepositoryProvider).watchSession(examId);
});

final examAttendancesStreamProvider =
    StreamProvider.autoDispose.family<List<ExamAttendance>, String>((ref, examId) {
  return ref.watch(currentExamRepositoryProvider).watchAttendances(examId);
});

class CurrentExamUiState {
  const CurrentExamUiState({
    this.selectedSeats = const [],
    this.isFullSheet = false,
    this.isBusy = false,
    this.searchQuery = '',
    this.fiamTriggered = false,
  });

  final List<String> selectedSeats;
  final bool isFullSheet;
  final bool isBusy;
  final String searchQuery;
  final bool fiamTriggered;

  CurrentExamUiState copyWith({
    List<String>? selectedSeats,
    bool? isFullSheet,
    bool? isBusy,
    String? searchQuery,
    bool? fiamTriggered,
  }) {
    return CurrentExamUiState(
      selectedSeats: selectedSeats ?? this.selectedSeats,
      isFullSheet: isFullSheet ?? this.isFullSheet,
      isBusy: isBusy ?? this.isBusy,
      searchQuery: searchQuery ?? this.searchQuery,
      fiamTriggered: fiamTriggered ?? this.fiamTriggered,
    );
  }
}

class CurrentExamViewModel extends Notifier<CurrentExamUiState> {
  CurrentExamViewModel(this.examId);
  final String examId;

  @override
  CurrentExamUiState build() => const CurrentExamUiState();

  /// Fires a Firebase In-App Messaging event once when an active exam session opens.
  Future<void> notifySessionOpened(String courseCode) async {
    if (state.fiamTriggered) return;
    state = state.copyWith(fiamTriggered: true);
    await ref.read(inAppMessagingServiceProvider).triggerExamSessionOpened(courseCode);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void clearSelection() {
    state = state.copyWith(selectedSeats: const [], isFullSheet: false);
  }

  void setFullSheet(bool expanded) {
    if (state.selectedSeats.length != 1) return;
    if (state.isFullSheet == expanded) return;
    state = state.copyWith(isFullSheet: expanded);
  }

  void toggleFullSheet() {
    if (state.selectedSeats.length != 1) return;
    state = state.copyWith(isFullSheet: !state.isFullSheet);
  }

  /// Computes which bottom sheet mode should render given live [attendances].
  SeatSheetMode sheetModeFor(Map<String, ExamAttendance> bySeat) {
    final sel = state.selectedSeats;
    if (sel.isEmpty) return SeatSheetMode.hidden;
    if (sel.length == 1) {
      final isOccupied = bySeat.containsKey(sel.first);
      if (!isOccupied) return SeatSheetMode.hidden;
      return state.isFullSheet ? SeatSheetMode.singleFull : SeatSheetMode.singleCompact;
    }
    if (sel.length == 2) {
      final hasAtLeastOneOccupied =
          bySeat.containsKey(sel[0]) || bySeat.containsKey(sel[1]);
      return hasAtLeastOneOccupied ? SeatSheetMode.swapPair : SeatSheetMode.hidden;
    }
    return SeatSheetMode.hidden;
  }

  /// Handles seat taps enforcing the prototype rules:
  /// - 1 allocated seat -> Verify & Remove
  /// - 2 seats (not both empty) -> Swap
  void toggleSeat(String rawSeatCode, Map<String, ExamAttendance> bySeat) {
    final seatCode = rawSeatCode.trim().toUpperCase();
    final current = List<String>.of(state.selectedSeats);

    // Deselect if already selected.
    if (current.contains(seatCode)) {
      current.remove(seatCode);
      state = state.copyWith(
        selectedSeats: current,
        isFullSheet: false,
      );
      return;
    }

    final tappedOccupied = bySeat.containsKey(seatCode);

    if (current.isEmpty) {
      state = state.copyWith(
        selectedSeats: [seatCode],
        isFullSheet: false,
      );
      return;
    }

    if (current.length == 1) {
      final first = current.first;
      final firstOccupied = bySeat.containsKey(first);

      if (!firstOccupied && !tappedOccupied) {
        // Never allow two empty seats to enter Swap; replace candidate empty seat.
        state = state.copyWith(selectedSeats: [seatCode], isFullSheet: false);
        return;
      }

      state = state.copyWith(
        selectedSeats: [first, seatCode],
        isFullSheet: false,
      );
      return;
    }

    // When 2 seats are already selected, tapping a 3rd starts a fresh selection.
    state = state.copyWith(
      selectedSeats: [seatCode],
      isFullSheet: false,
    );
  }

  /// Syncs multi-selection emitted by an external `SeatLayerController`.
  void syncExternalSelection(
    List<String> externalSeats,
    Map<String, ExamAttendance> bySeat,
  ) {
    final normalized = externalSeats
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .take(2)
        .toList();
    if (normalized.length == 2 &&
        !bySeat.containsKey(normalized[0]) &&
        !bySeat.containsKey(normalized[1])) {
      state = state.copyWith(selectedSeats: [normalized.last], isFullSheet: false);
      return;
    }
    state = state.copyWith(selectedSeats: normalized, isFullSheet: false);
  }

  Future<ScanOutcomeArgs?> confirmSwap(Map<String, ExamAttendance> bySeat) async {
    if (state.isBusy || state.selectedSeats.length != 2) return null;
    final seatA = state.selectedSeats[0];
    final seatB = state.selectedSeats[1];
    if (!bySeat.containsKey(seatA) && !bySeat.containsKey(seatB)) return null;

    state = state.copyWith(isBusy: true);
    try {
      final result = await ref.read(currentExamRepositoryProvider).swapSeats(
            examId: examId,
            seatA: seatA,
            seatB: seatB,
          );
      if (!ref.mounted) return null;
      await _playCue(SoundCue.success);
      state = state.copyWith(selectedSeats: const [], isFullSheet: false, isBusy: false);

      final occA = result.occupantAfterSeatA;
      final occB = result.occupantAfterSeatB;
      final isTwoStudents = occA != null && occB != null;

      return ScanOutcomeArgs(
        examId: examId,
        tone: StatusTone.success,
        iconKind: OutcomeIconKind.check,
        title: 'Swap Successful',
        message: isTwoStudents
            ? 'Seat assignments have been updated for both students.'
            : 'The student has been moved to their new seat.',
        detailRows: [
          (
            'Seat ${result.seatA}',
            occA == null ? 'Empty' : formatStudentIdentity(occA.studentName, occA.matricId),
          ),
          (
            'Seat ${result.seatB}',
            occB == null ? 'Empty' : formatStudentIdentity(occB.studentName, occB.matricId),
          ),
        ],
        returnTarget: OutcomeReturnTarget.currentExam,
      );
    } catch (_) {
      if (ref.mounted) state = state.copyWith(isBusy: false);
      await _playCue(SoundCue.error);
      return null;
    }
  }

  Future<ScanOutcomeArgs?> confirmRemove(String seatCode) async {
    if (state.isBusy) return null;
    state = state.copyWith(isBusy: true);
    try {
      final result = await ref.read(currentExamRepositoryProvider).removeStudentFromSeat(
            examId: examId,
            seatCode: seatCode,
          );
      if (!ref.mounted) return null;
      await _playCue(SoundCue.success);
      state = state.copyWith(selectedSeats: const [], isFullSheet: false, isBusy: false);

      final removed = result.removedAttendance;
      return ScanOutcomeArgs(
        examId: examId,
        tone: StatusTone.success,
        iconKind: OutcomeIconKind.check,
        title: 'Student Removed',
        message:
            '${formatStudentIdentity(removed.studentName, removed.matricId)} has been removed from Seat ${result.clearedSeatCode}.',
        detailRows: [
          ('Cleared Seat', result.clearedSeatCode),
          ('Checked In', '${result.remainingCheckedIn} / ${result.totalCapacity}'),
        ],
        returnTarget: OutcomeReturnTarget.currentExam,
      );
    } catch (_) {
      if (ref.mounted) state = state.copyWith(isBusy: false);
      await _playCue(SoundCue.error);
      return null;
    }
  }

  static String formatCheckInMeta(ExamAttendance a) =>
      'Matric ID ${a.matricId} · Checked in ${Fmt.time(a.checkedInAt)}';

  Future<void> _playCue(SoundCue cue) async {
    final enabled = ref.read(soundEffectsEnabledProvider);
    await ref.read(soundEffectServiceProvider).play(cue, enabled: enabled);
  }
}

final currentExamViewModelProvider =
    NotifierProvider.autoDispose.family<CurrentExamViewModel, CurrentExamUiState, String>(
  CurrentExamViewModel.new,
);
