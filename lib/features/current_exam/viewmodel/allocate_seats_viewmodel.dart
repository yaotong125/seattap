import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/sound_effect_service.dart';
import '../../../core/widgets/status_view.dart';
import '../model/current_exam_repository.dart';
import '../model/scan_outcome_data.dart';
import '../model/seat_map_utils.dart';
import '../model/sprint2_models.dart';

final examSeatPlansStreamProvider =
    StreamProvider.autoDispose.family<List<SeatPlanEntry>, String>((ref, examId) {
  return ref.watch(currentExamRepositoryProvider).watchSeatPlans(examId);
});

class AllocateSeatsUiState {
  const AllocateSeatsUiState({
    this.selectedEmptySeats = const [],
    this.selectedOccupiedSeats = const [],
    this.selectedStudentMatricIds = const [],
    this.studentSearchQuery = '',
    this.isSheetHidden = false,
    this.isFullSheet = false,
    this.hintDismissed = false,
    this.isBusy = false,
  });

  final List<String> selectedEmptySeats;
  final List<String> selectedOccupiedSeats;
  final List<String> selectedStudentMatricIds;
  final String studentSearchQuery;
  final bool isSheetHidden;
  final bool isFullSheet;
  final bool hintDismissed;
  final bool isBusy;

  bool get showStudentSheet => selectedEmptySeats.isNotEmpty && !isSheetHidden;

  bool get hasHiddenSheetSelections =>
      selectedEmptySeats.isNotEmpty && isSheetHidden;

  bool get canAssign =>
      !isBusy &&
      selectedEmptySeats.isNotEmpty &&
      selectedStudentMatricIds.length == selectedEmptySeats.length;

  List<String> get activeSelectedSeats =>
      selectedEmptySeats.isNotEmpty ? selectedEmptySeats : selectedOccupiedSeats;

  AllocateSeatsUiState copyWith({
    List<String>? selectedEmptySeats,
    List<String>? selectedOccupiedSeats,
    List<String>? selectedStudentMatricIds,
    String? studentSearchQuery,
    bool? isSheetHidden,
    bool? isFullSheet,
    bool? hintDismissed,
    bool? isBusy,
  }) {
    return AllocateSeatsUiState(
      selectedEmptySeats: selectedEmptySeats ?? this.selectedEmptySeats,
      selectedOccupiedSeats: selectedOccupiedSeats ?? this.selectedOccupiedSeats,
      selectedStudentMatricIds:
          selectedStudentMatricIds ?? this.selectedStudentMatricIds,
      studentSearchQuery: studentSearchQuery ?? this.studentSearchQuery,
      isSheetHidden: isSheetHidden ?? this.isSheetHidden,
      isFullSheet: isFullSheet ?? this.isFullSheet,
      hintDismissed: hintDismissed ?? this.hintDismissed,
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

class AllocateSeatsViewModel extends Notifier<AllocateSeatsUiState> {
  AllocateSeatsViewModel(this.examId);
  final String examId;

  @override
  AllocateSeatsUiState build() => const AllocateSeatsUiState();

  void dismissHint() {
    if (!state.hintDismissed) {
      state = state.copyWith(hintDismissed: true);
    }
  }

  void setStudentSearchQuery(String query) {
    if (state.studentSearchQuery == query) return;
    state = state.copyWith(studentSearchQuery: query);
  }

  void setFullSheet(bool expanded) {
    if (state.selectedEmptySeats.isEmpty) return;
    if (state.isFullSheet == expanded && !state.isSheetHidden) return;
    state = state.copyWith(isFullSheet: expanded, isSheetHidden: false);
  }

  void hideSheet() {
    if (state.isSheetHidden && !state.isFullSheet) return;
    state = state.copyWith(isSheetHidden: true, isFullSheet: false);
  }

  void showSheet() {
    if (state.selectedEmptySeats.isEmpty) return;
    state = state.copyWith(isSheetHidden: false);
  }

  void clearSelection() {
    state = state.copyWith(
      selectedEmptySeats: const [],
      selectedOccupiedSeats: const [],
      selectedStudentMatricIds: const [],
      isSheetHidden: false,
      isFullSheet: false,
    );
  }

  /// Toggles a seat in multi-select mode against the exam's manual seat plan.
  ///
  /// - Tapping an empty seat switches to Assign mode, toggles it in
  ///   `selectedEmptySeats`, and reveals the student list bottom sheet.
  ///   Deselecting trims excess selected students so the count never exceeds
  ///   the selected seat count.
  /// - Tapping an occupied planned seat switches to Batch Remove selection mode
  ///   and toggles it in `selectedOccupiedSeats`.
  void toggleSeat(String rawSeatCode, Map<String, ExamAttendance> plannedBySeat) {
    final code = RandomSeatAllocator.normalizeSeatCode(rawSeatCode);
    if (code.isEmpty) return;

    final isOccupied = plannedBySeat.containsKey(code);
    if (isOccupied) {
      final nextOccupied = List<String>.of(state.selectedOccupiedSeats);
      if (nextOccupied.contains(code)) {
        nextOccupied.remove(code);
      } else {
        nextOccupied.add(code);
      }
      state = state.copyWith(
        selectedEmptySeats: const [],
        selectedStudentMatricIds: const [],
        selectedOccupiedSeats: nextOccupied,
        isSheetHidden: false,
        isFullSheet: false,
      );
      return;
    }

    final nextEmpty = List<String>.of(state.selectedEmptySeats);
    if (nextEmpty.contains(code)) {
      nextEmpty.remove(code);
    } else {
      nextEmpty.add(code);
    }

    var nextStudents = List<String>.of(state.selectedStudentMatricIds);
    if (nextStudents.length > nextEmpty.length) {
      nextStudents = nextStudents.sublist(0, nextEmpty.length);
    }

    state = state.copyWith(
      selectedEmptySeats: nextEmpty,
      selectedOccupiedSeats: const [],
      selectedStudentMatricIds: nextStudents,
      isSheetHidden: false,
      isFullSheet: nextEmpty.isEmpty ? false : state.isFullSheet,
    );
  }

  /// Toggles an unassigned student while enforcing the strict cap:
  /// `selectedStudentMatricIds.length <= selectedEmptySeats.length`.
  void toggleStudent(String rawMatricId) {
    final matricId = rawMatricId.trim().toUpperCase();
    if (matricId.isEmpty) return;

    final nextStudents = List<String>.of(state.selectedStudentMatricIds);
    if (nextStudents.contains(matricId)) {
      nextStudents.remove(matricId);
      state = state.copyWith(selectedStudentMatricIds: nextStudents);
      return;
    }

    if (nextStudents.length >= state.selectedEmptySeats.length) {
      // Cannot select more students than the number of selected seats.
      return;
    }
    nextStudents.add(matricId);
    state = state.copyWith(selectedStudentMatricIds: nextStudents);
  }

  /// Pairs selected seats with selected students strictly in manual selection
  /// order (random seat assignment never shuffles manual batch allocations).
  List<ManualSeatAssignment> buildPlannedAssignments(
    List<EnrolledStudentEntry> roster,
  ) {
    if (!state.canAssign) return const [];

    final rosterByMatric = <String, EnrolledStudentEntry>{
      for (final entry in roster) entry.student.matricId.trim().toUpperCase(): entry,
    };

    final seats = state.selectedEmptySeats;
    final students = <EnrolledStudentEntry>[];
    for (final matric in state.selectedStudentMatricIds) {
      final entry = rosterByMatric[matric];
      if (entry != null) students.add(entry);
    }
    if (seats.length != students.length || seats.isEmpty) return const [];

    return [
      for (var i = 0; i < seats.length; i++)
        ManualSeatAssignment(
          seatCode: seats[i],
          student: students[i].student,
          section: students[i].section,
        ),
    ];
  }

  /// Resolves occupied seats targeted by a long-press gesture on the seat plan.
  List<ExamAttendance> resolveRemoveTargets(
    String rawSeatCode,
    Map<String, ExamAttendance> plannedBySeat,
  ) {
    final code = RandomSeatAllocator.normalizeSeatCode(rawSeatCode);
    final direct = plannedBySeat[code];
    if (direct == null) return const [];

    final validSelected = state.selectedOccupiedSeats
        .where((s) => plannedBySeat.containsKey(s))
        .toList();

    if (validSelected.length > 1) {
      final ordered = <String>[
        ...validSelected,
        if (!validSelected.contains(code)) code,
      ];
      return [for (final s in ordered) plannedBySeat[s]!];
    }

    return [direct];
  }

  Future<ScanOutcomeArgs?> confirmAssign(
    List<ManualSeatAssignment> assignments,
  ) async {
    if (state.isBusy || assignments.isEmpty) return null;
    state = state.copyWith(isBusy: true);
    try {
      final result = await ref
          .read(currentExamRepositoryProvider)
          .assignSeatsManually(examId: examId, assignments: assignments);
      if (!ref.mounted) return null;
      await _playCue(SoundCue.success);
      state = state.copyWith(
        selectedEmptySeats: const [],
        selectedOccupiedSeats: const [],
        selectedStudentMatricIds: const [],
        isSheetHidden: false,
        isFullSheet: false,
        isBusy: false,
      );

      final count = result.assignedPlans.length;
      return ScanOutcomeArgs(
        examId: examId,
        tone: StatusTone.success,
        iconKind: OutcomeIconKind.check,
        title: count == 1 ? 'Seat Assigned' : 'Seats Assigned',
        message: count == 1
            ? '${formatStudentIdentity(result.assignedPlans.first.studentName, result.assignedPlans.first.matricId)} has been assigned to Seat ${result.assignedPlans.first.seatCode} in the plan.'
            : '$count students have been assigned to their selected seats in the manual plan.',
        detailRows: [
          for (final a in result.assignedPlans.take(5))
            ('Seat ${a.seatCode}', formatStudentIdentity(a.studentName, a.matricId)),
          if (count > 5) ('Additional', '+${count - 5} more assigned'),
          ('Planned Seats', '${result.totalPlanned} / ${result.totalCapacity}'),
        ],
        returnTarget: OutcomeReturnTarget.currentExam,
      );
    } catch (_) {
      if (ref.mounted) state = state.copyWith(isBusy: false);
      await _playCue(SoundCue.error);
      return null;
    }
  }

  Future<ScanOutcomeArgs?> confirmRemove(List<ExamAttendance> targets) async {
    if (state.isBusy || targets.isEmpty) return null;
    state = state.copyWith(isBusy: true);
    try {
      final seatCodes = targets.map((t) => t.seatCode).toList();
      final result = await ref
          .read(currentExamRepositoryProvider)
          .removeStudentsFromSeats(examId: examId, seatCodes: seatCodes);
      if (!ref.mounted) return null;
      await _playCue(SoundCue.success);
      state = state.copyWith(
        selectedEmptySeats: const [],
        selectedOccupiedSeats: const [],
        selectedStudentMatricIds: const [],
        isSheetHidden: false,
        isFullSheet: false,
        isBusy: false,
      );

      final count = result.removedPlans.length;
      return ScanOutcomeArgs(
        examId: examId,
        tone: StatusTone.success,
        iconKind: OutcomeIconKind.check,
        title: count == 1 ? 'Seat Removed' : 'Seats Removed',
        message: count == 1
            ? '${formatStudentIdentity(result.removedPlans.first.studentName, result.removedPlans.first.matricId)} has been removed from Seat ${result.removedPlans.first.seatCode} in the plan.'
            : '$count students have been removed from the selected seats in the plan.',
        detailRows: [
          for (final a in result.removedPlans.take(5))
            ('Cleared Seat ${a.seatCode}', formatStudentIdentity(a.studentName, a.matricId)),
          if (count > 5) ('Additional', '+${count - 5} more cleared'),
          ('Planned Seats', '${result.remainingPlanned} / ${result.totalCapacity}'),
        ],
        returnTarget: OutcomeReturnTarget.currentExam,
      );
    } catch (_) {
      if (ref.mounted) state = state.copyWith(isBusy: false);
      await _playCue(SoundCue.error);
      return null;
    }
  }

  Future<void> _playCue(SoundCue cue) async {
    final enabled = ref.read(soundEffectsEnabledProvider);
    await ref.read(soundEffectServiceProvider).play(cue, enabled: enabled);
  }
}

final allocateSeatsViewModelProvider = NotifierProvider.autoDispose
    .family<AllocateSeatsViewModel, AllocateSeatsUiState, String>(
  AllocateSeatsViewModel.new,
);
