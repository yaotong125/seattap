import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../model/sprint2_models.dart';
import '../viewmodel/allocate_seats_viewmodel.dart';
import '../viewmodel/attendance_viewmodel.dart';
import '../viewmodel/current_exam_viewmodel.dart';
import 'scan_outcome_page.dart';
import 'widgets/current_exam_modals.dart';
import 'widgets/seat_map_renderer.dart';

enum _AllocateSeatsMenuAction {
  viewMapLegend,
}

/// Manual seat allocation plan screen backed by `seat_plans` so live
/// exam attendance is never modified while planning.
/// Supports multi-seat assignment and long-press removal (single or batch).
class AllocateSeatsPage extends ConsumerStatefulWidget {
  const AllocateSeatsPage({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<AllocateSeatsPage> createState() => _AllocateSeatsPageState();
}

class _AllocateSeatsPageState extends ConsumerState<AllocateSeatsPage> {
  final TextEditingController _studentSearchCtrl = TextEditingController();
  bool _wasLandscape = false;

  @override
  void dispose() {
    _studentSearchCtrl.dispose();
    super.dispose();
  }

  void _openMapLegend(Venue? venue) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MapLegendModalPage(
          mode: MapLegendMode.allocateSeats,
          venue: venue,
        ),
      ),
    );
  }

  Future<void> _handleAssign(List<EnrolledStudentEntry> roster) async {
    final vm = ref.read(allocateSeatsViewModelProvider(widget.examId).notifier);
    final planned = vm.buildPlannedAssignments(roster);
    if (planned.isEmpty) return;

    final confirmed = await showAssignSeatsConfirmDialog(
      context,
      assignments: planned,
    );
    if (!mounted || !confirmed) return;

    final outcome = await vm.confirmAssign(planned);
    if (!mounted) return;
    if (outcome == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not assign selected seats. Please try again.'),
        ),
      );
      return;
    }

    _studentSearchCtrl.clear();
    vm.setStudentSearchQuery('');
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ScanOutcomePage(args: outcome, primaryLabel: 'Back'),
      ),
    );
  }

  Future<void> _handleSeatLongPress(
    String seatCode,
    Map<String, ExamAttendance> plannedBySeat,
  ) async {
    final vm = ref.read(allocateSeatsViewModelProvider(widget.examId).notifier);
    final targets = vm.resolveRemoveTargets(seatCode, plannedBySeat);
    if (targets.isEmpty) return;

    HapticFeedback.mediumImpact();
    final confirmed = await showBatchRemoveSeatsConfirmDialog(
      context,
      occupants: targets,
    );
    if (!mounted || !confirmed) return;

    final outcome = await vm.confirmRemove(targets);
    if (!mounted) return;
    if (outcome == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not remove ${targets.length == 1 ? 'the selected student' : 'selected students'}. Please try again.',
          ),
        ),
      );
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ScanOutcomePage(args: outcome, primaryLabel: 'Back'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(examSessionStreamProvider(widget.examId));
    final plansAsync = ref.watch(examSeatPlansStreamProvider(widget.examId));
    final rosterAsync = ref.watch(enrolledRosterProvider(widget.examId));
    final uiState = ref.watch(allocateSeatsViewModelProvider(widget.examId));
    final vm = ref.read(allocateSeatsViewModelProvider(widget.examId).notifier);

    final session = sessionAsync.value;
    final plans = plansAsync.value ?? const <SeatPlanEntry>[];
    final roster = rosterAsync.value ?? const <EnrolledStudentEntry>[];

    final plannedBySeat = <String, ExamAttendance>{
      for (final p in plans) p.seatCode.trim().toUpperCase(): p.toSeatMapOccupant(),
    };
    final plannedMatrics = {
      for (final p in plans) p.matricId.trim().toUpperCase(),
    };
    final unassignedRoster = roster
        .where((e) => !plannedMatrics.contains(e.student.matricId.trim().toUpperCase()))
        .toList();

    final isLandscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    if (isLandscape && !_wasLandscape) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        FocusManager.instance.primaryFocus?.unfocus();
      });
    }
    _wasLandscape = isLandscape;

    if (isLandscape) {
      return Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(
          child: sessionAsync.when(
            loading: () => const SeatMapPageSkeleton(isLandscape: true),
            error: (_, _) => Center(
              child: EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn\'t load exam session',
                message: 'Check your connection and try again.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(examSessionStreamProvider(widget.examId)),
              ),
            ),
            data: (sessionData) {
              if (sessionData == null) {
                return const Center(
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Exam not found',
                    message: 'This exam session may have been removed.',
                  ),
                );
              }
              return SeatMapRenderer(
                key: const ValueKey('allocate-seats-landscape-map'),
                examId: widget.examId,
                venue: sessionData.venue,
                bySeat: plannedBySeat,
                selectedSeats: const [],
                readOnly: true,
                showEmptySeatMoveHint: false,
                autoFocusSearchMatch: false,
                onSeatTap: (_) {},
              );
            },
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: const Text('Allocate Seats'),
        actions: [
          PopupMenuButton<_AllocateSeatsMenuAction>(
            key: const ValueKey('allocate-seats-ellipsis-menu'),
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (action) {
              switch (action) {
                case _AllocateSeatsMenuAction.viewMapLegend:
                  _openMapLegend(session?.venue);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _AllocateSeatsMenuAction.viewMapLegend,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.map_outlined, size: 19, color: AppColors.ink),
                    SizedBox(width: Gap.sm),
                    Flexible(
                      child: Text(
                        'View Map Legend',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: sessionAsync.when(
        loading: () => const SeatMapPageSkeleton(showBottomAssignBar: true),
        error: (_, _) => Center(
          child: EmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn\'t load exam session',
            message: 'Check your connection and try again.',
            actionLabel: 'Retry',
            onAction: () => ref.invalidate(examSessionStreamProvider(widget.examId)),
          ),
        ),
        data: (sessionData) {
          if (sessionData == null) {
            return const Center(
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'Exam not found',
                message: 'This exam session may have been removed.',
              ),
            );
          }

          final bottomBarHeight =
              _BottomAssignBar.baseHeight + MediaQuery.paddingOf(context).bottom;

          return LayoutBuilder(
            builder: (context, constraints) {
              final availableAboveBar =
                  math.max(0.0, constraints.maxHeight - bottomBarHeight);

              return Stack(
                children: [
                  Positioned.fill(
                    bottom: bottomBarHeight,
                    child: Column(
                      children: [
                        if (uiState.selectedOccupiedSeats.length >= 2)
                          _BatchRemoveContextBanner(
                            count: uiState.selectedOccupiedSeats.length,
                            onClear: vm.clearSelection,
                          ),
                        Expanded(
                          child: SeatMapRenderer(
                            examId: widget.examId,
                            venue: sessionData.venue,
                            bySeat: plannedBySeat,
                            selectedSeats: uiState.activeSelectedSeats,
                            showEmptySeatMoveHint: false,
                            autoFocusSearchMatch: false,
                            onSeatTap: (code) {
                              FocusScope.of(context).unfocus();
                              vm.toggleSeat(code, plannedBySeat);
                            },
                            onSeatLongPress: (code) =>
                                _handleSeatLongPress(code, plannedBySeat),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (uiState.hasHiddenSheetSelections)
                    Positioned(
                      left: Gap.xl,
                      right: Gap.xl,
                      bottom: bottomBarHeight + Gap.md,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(Radii.pill),
                            border: Border.all(
                              color: AppColors.blue.withValues(alpha: 0.35),
                            ),
                            boxShadow: Shadows.level2,
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              key: const ValueKey('allocate-reopen-sheet-btn'),
                              customBorder: const StadiumBorder(),
                              onTap: vm.showSheet,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 9,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.keyboard_arrow_up_rounded,
                                      size: 18,
                                      color: AppColors.blue,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Show Students (${uiState.selectedStudentMatricIds.length}/${uiState.selectedEmptySeats.length})',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: bottomBarHeight,
                    child: _AnimatedStudentSelectionSheet(
                      isVisible: uiState.showStudentSheet,
                      isExpanded: uiState.isFullSheet,
                      maxHeight: availableAboveBar,
                      selectedSeats: uiState.selectedEmptySeats,
                      selectedMatricIds: uiState.selectedStudentMatricIds,
                      unassignedRoster: unassignedRoster,
                      sessionSections: sessionData.sections,
                      isLoadingRoster: rosterAsync.isLoading,
                      searchController: _studentSearchCtrl,
                      searchQuery: uiState.studentSearchQuery,
                      onSearchChanged: vm.setStudentSearchQuery,
                      onToggleStudent: vm.toggleStudent,
                      onSetExpanded: (expanded) {
                        FocusScope.of(context).unfocus();
                        vm.setFullSheet(expanded);
                      },
                      onHideSheet: () {
                        FocusScope.of(context).unfocus();
                        vm.hideSheet();
                      },
                      onClearSeats: vm.clearSelection,
                    ),
                  ),

                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _BottomAssignBar(
                      selectedSeatCount: uiState.selectedEmptySeats.length,
                      selectedStudentCount: uiState.selectedStudentMatricIds.length,
                      canAssign: uiState.canAssign,
                      isBusy: uiState.isBusy,
                      onAssign: () => _handleAssign(unassignedRoster),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _BatchRemoveContextBanner extends StatelessWidget {
  const _BatchRemoveContextBanner({
    required this.count,
    required this.onClear,
  });

  final int count;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
      child: Container(
        key: const ValueKey('allocate-batch-remove-banner'),
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(Radii.input),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            const Icon(Icons.delete_sweep_outlined, size: 16, color: AppColors.error),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                '$count occupied seats selected — long-press any selected seat to batch remove.',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.error,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Clear selection',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.error),
              onPressed: onClear,
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive, smoothly animated student selection sheet mirroring
/// `_AnimatedSeatActionSheet` on `CurrentExamPage`:
/// - Smooth slide-up entry & slide-down exit (`_presenceCtrl`)
/// - Continuous finger-tracking expansion between compact & full (`_expandCtrl`)
/// - Swipe-down to hide without clearing selected seats, or tap handle to toggle
class _AnimatedStudentSelectionSheet extends StatefulWidget {
  const _AnimatedStudentSelectionSheet({
    required this.isVisible,
    required this.isExpanded,
    required this.maxHeight,
    required this.selectedSeats,
    required this.selectedMatricIds,
    required this.unassignedRoster,
    required this.sessionSections,
    required this.isLoadingRoster,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onToggleStudent,
    required this.onSetExpanded,
    required this.onHideSheet,
    required this.onClearSeats,
  });

  final bool isVisible;
  final bool isExpanded;
  final double maxHeight;
  final List<String> selectedSeats;
  final List<String> selectedMatricIds;
  final List<EnrolledStudentEntry> unassignedRoster;
  final List<String> sessionSections;
  final bool isLoadingRoster;
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onToggleStudent;
  final ValueChanged<bool> onSetExpanded;
  final VoidCallback onHideSheet;
  final VoidCallback onClearSeats;

  @override
  State<_AnimatedStudentSelectionSheet> createState() =>
      _AnimatedStudentSelectionSheetState();
}

class _AnimatedStudentSelectionSheetState
    extends State<_AnimatedStudentSelectionSheet> with TickerProviderStateMixin {
  static const double _compactHeight = 264.0;

  late final AnimationController _presenceCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 220),
    value: widget.isVisible ? 1.0 : 0.0,
  );

  late final AnimationController _expandCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 260),
    value: widget.isExpanded ? 1.0 : 0.0,
  );

  bool _isDragging = false;
  late List<String> _lastSeats = List<String>.of(widget.selectedSeats);

  @override
  void initState() {
    super.initState();
    _presenceCtrl.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant _AnimatedStudentSelectionSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedSeats.isNotEmpty) {
      _lastSeats = List<String>.of(widget.selectedSeats);
    }

    if (!_isDragging) {
      final disableAnim = MediaQuery.disableAnimationsOf(context);
      _presenceCtrl.duration = AppMotion.of(context, const Duration(milliseconds: 280));
      _presenceCtrl.reverseDuration = AppMotion.of(context, const Duration(milliseconds: 220));
      _expandCtrl.duration = AppMotion.of(context, const Duration(milliseconds: 300));
      _expandCtrl.reverseDuration = AppMotion.of(context, const Duration(milliseconds: 260));
      if (!widget.isVisible) {
        if (disableAnim) {
          _presenceCtrl.value = 0.0;
          _expandCtrl.value = 0.0;
        } else {
          if (_presenceCtrl.value > 0) {
            _presenceCtrl.animateTo(0.0, curve: Curves.easeInCubic);
          }
          if (_expandCtrl.value > 0) {
            _expandCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
          }
        }
      } else {
        final targetExpand = widget.isExpanded ? 1.0 : 0.0;
        if (disableAnim) {
          _presenceCtrl.value = 1.0;
          _expandCtrl.value = targetExpand;
        } else {
          if (_presenceCtrl.value < 1.0) {
            _presenceCtrl.animateTo(1.0, curve: Curves.easeOutCubic);
          }
          if ((_expandCtrl.value - targetExpand).abs() > 0.001) {
            _expandCtrl.animateTo(targetExpand, curve: Curves.easeOutCubic);
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _presenceCtrl.dispose();
    _expandCtrl.dispose();
    super.dispose();
  }

  double get _baseCompact =>
      math.min(_compactHeight, widget.maxHeight);

  double get _expandSpan =>
      math.max(1.0, widget.maxHeight - _baseCompact);

  void _handleVerticalDragStart(DragStartDetails _) {
    _isDragging = true;
    _presenceCtrl.stop();
    _expandCtrl.stop();
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    final dy = details.delta.dy;
    if (_expandCtrl.value > 0 || (dy < 0 && _presenceCtrl.value >= 0.99)) {
      final nextExpand = _expandCtrl.value - (dy / _expandSpan);
      if (nextExpand < 0) {
        _expandCtrl.value = 0;
        final leftoverDown = -nextExpand * _expandSpan;
        _presenceCtrl.value =
            (_presenceCtrl.value - (leftoverDown / _baseCompact)).clamp(0.0, 1.0);
      } else {
        _expandCtrl.value = nextExpand.clamp(0.0, 1.0);
        _presenceCtrl.value = 1.0;
      }
    } else {
      _presenceCtrl.value =
          (_presenceCtrl.value - (dy / _baseCompact)).clamp(0.0, 1.0);
    }
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0.0;

    if (_presenceCtrl.value < 0.72 || (_expandCtrl.value <= 0.05 && velocity > 380)) {
      _expandCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
      _presenceCtrl.animateTo(0.0, curve: Curves.easeInCubic);
      widget.onHideSheet();
      return;
    }

    _presenceCtrl.animateTo(1.0, curve: Curves.easeOutCubic);
    final shouldExpand = velocity < -260 || (velocity <= 260 && _expandCtrl.value >= 0.35);
    _expandCtrl.animateTo(shouldExpand ? 1.0 : 0.0, curve: Curves.easeOutCubic);
    widget.onSetExpanded(shouldExpand);
  }

  void _handleTapHandle() {
    final nextExpanded = _expandCtrl.value < 0.5;
    _expandCtrl.animateTo(nextExpanded ? 1.0 : 0.0, curve: Curves.easeOutCubic);
    widget.onSetExpanded(nextExpanded);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isVisible && _presenceCtrl.isDismissed) {
      return const SizedBox.shrink();
    }

    final t = Theme.of(context).textTheme;
    final seats = widget.selectedSeats.isNotEmpty ? widget.selectedSeats : _lastSeats;
    final selectedSet = widget.selectedMatricIds.toSet();
    final requiredCount = seats.length;
    final isExactMatch = widget.selectedMatricIds.length == requiredCount && requiredCount > 0;

    final sectionSet = <String>{
      for (final s in widget.sessionSections)
        if (normalizeSectionCode(s).isNotEmpty) normalizeSectionCode(s),
      for (final entry in widget.unassignedRoster)
        if (entry.section.isNotEmpty) entry.section,
    };
    final sectionCodes = sectionSet.toList()..sort();
    final tabs = sectionCodes.isEmpty ? const ['01'] : sectionCodes;

    final q = widget.searchQuery.trim().toLowerCase();
    final filteredAll = widget.unassignedRoster.where((entry) {
      if (q.isEmpty) return true;
      return entry.student.name.toLowerCase().contains(q) ||
          entry.student.matricId.toLowerCase().contains(q);
    }).toList();

    return AnimatedBuilder(
      animation: Listenable.merge([_presenceCtrl, _expandCtrl]),
      builder: (context, _) {
        final presence = _presenceCtrl.value;
        final expand = _expandCtrl.value;
        final currentHeight =
            (_baseCompact + (_expandSpan * expand)).clamp(0.0, widget.maxHeight);
        final translateY = (1.0 - presence) * (currentHeight + 16.0);
        final topRadius = Radii.sheet + (4.0 * expand);

        return IgnorePointer(
          ignoring: !widget.isVisible,
          child: Transform.translate(
            offset: Offset(0, translateY),
            child: Opacity(
              opacity: presence.clamp(0.0, 1.0),
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
                    border: Border.all(color: AppColors.divider),
                    boxShadow: Shadows.level3,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: SizedBox(
                    key: const ValueKey('allocate-student-sheet'),
                    height: currentHeight,
                    child: DefaultTabController(
                      key: ValueKey('tabs-${tabs.join("-")}'),
                      length: tabs.length,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Draggable Sheet Header & Handle
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: _handleVerticalDragStart,
                            onVerticalDragUpdate: _handleVerticalDragUpdate,
                            onVerticalDragEnd: _handleVerticalDragEnd,
                            child: Column(
                              children: [
                                Semantics(
                                  button: true,
                                  label: expand >= 0.5
                                      ? 'Collapse student list'
                                      : 'Expand student list',
                                  child: InkWell(
                                    key: const ValueKey('allocate-sheet-handle'),
                                    onTap: _handleTapHandle,
                                    child: SizedBox(
                                      width: double.infinity,
                                      height: 36,
                                      child: Center(
                                        child: Container(
                                          width: 36,
                                          height: 4,
                                          decoration: BoxDecoration(
                                            color: AppColors.border,
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    Gap.xl,
                                    2,
                                    Gap.md,
                                    8,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Select Students',
                                              style: t.titleMedium
                                                  ?.copyWith(color: AppColors.ink),
                                            ),
                                            Text(
                                              'Seats: ${seats.join(', ')}',
                                              style: t.bodySmall,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      StatusBadge(
                                        label:
                                            '${widget.selectedMatricIds.length} / $requiredCount',
                                        tone: isExactMatch
                                            ? BadgeTone.success
                                            : BadgeTone.info,
                                      ),
                                      const SizedBox(width: 2),
                                      IconButton(
                                        key: const ValueKey('allocate-sheet-hide-btn'),
                                        tooltip: 'Hide sheet',
                                        constraints: const BoxConstraints(
                                          minWidth: 48,
                                          minHeight: 48,
                                        ),
                                        icon: const Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 20,
                                          color: AppColors.gray,
                                        ),
                                        onPressed: widget.onHideSheet,
                                      ),
                                      IconButton(
                                        key: const ValueKey('allocate-sheet-clear-btn'),
                                        tooltip: 'Clear selected seats',
                                        constraints: const BoxConstraints(
                                          minWidth: 48,
                                          minHeight: 48,
                                        ),
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: AppColors.gray,
                                        ),
                                        onPressed: widget.onClearSeats,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Standardized pill student search field
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, 8),
                            child: AppSearchBar(
                              fieldKey: const ValueKey('allocate-student-search'),
                              controller: widget.searchController,
                              query: widget.searchQuery,
                              hintText: 'Search student name or Matric ID',
                              clearTooltip: 'Clear student search',
                              onChanged: widget.onSearchChanged,
                              onClear: () {
                                widget.searchController.clear();
                                widget.onSearchChanged('');
                              },
                            ),
                          ),
                          // Eye-friendly Section TabBar with distinct count pills
                          Builder(
                            builder: (tabContext) {
                              final controller = DefaultTabController.of(tabContext);
                              return AnimatedBuilder(
                                animation: controller,
                                builder: (context, _) {
                                  return TabBar(
                                    isScrollable: true,
                                    tabAlignment: TabAlignment.start,
                                    padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                                    labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                                    indicatorSize: TabBarIndicatorSize.label,
                                    indicatorWeight: 2.5,
                                    indicatorColor: AppColors.action,
                                    dividerColor: AppColors.divider,
                                    tabs: [
                                      for (var i = 0; i < tabs.length; i++)
                                        _SectionTabPill(
                                          label: formatSectionLabel(tabs[i]),
                                          count: filteredAll
                                              .where((e) => e.section == tabs[i])
                                              .length,
                                          isActive: controller.index == i,
                                        ),
                                    ],
                                  );
                                },
                              );
                            },
                          ),
                          // Section Student Lists
                          Expanded(
                            child: widget.isLoadingRoster
                                ? const StudentListSkeleton()
                                : TabBarView(
                                    children: [
                                      for (final sec in tabs)
                                        _SectionStudentList(
                                          students: filteredAll
                                              .where((e) => e.section == sec)
                                              .toList(),
                                          searchQuery: widget.searchQuery,
                                          selectedSet: selectedSet,
                                          limitReached:
                                              widget.selectedMatricIds.length >=
                                                  requiredCount,
                                          onToggleStudent: widget.onToggleStudent,
                                        ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionTabPill extends StatelessWidget {
  const _SectionTabPill({
    required this.label,
    required this.count,
    required this.isActive,
  });

  final String label;
  final int count;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Tab(
      height: 40,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              color: isActive ? AppColors.ink : AppColors.gray,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: isActive
                  ? AppColors.action.withValues(alpha: 0.12)
                  : AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isActive ? AppColors.action : AppColors.gray,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionStudentList extends StatefulWidget {
  const _SectionStudentList({
    required this.students,
    required this.searchQuery,
    required this.selectedSet,
    required this.limitReached,
    required this.onToggleStudent,
  });

  final List<EnrolledStudentEntry> students;
  final String searchQuery;
  final Set<String> selectedSet;
  final bool limitReached;
  final ValueChanged<String> onToggleStudent;

  @override
  State<_SectionStudentList> createState() => _SectionStudentListState();
}

class _SectionStudentListState extends State<_SectionStudentList> {
  static const int _pageSize = 25;

  final ScrollController _scrollCtrl = ScrollController();
  int _visibleCount = _pageSize;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant _SectionStudentList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchQuery != widget.searchQuery) {
      _visibleCount = _pageSize;
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients || _visibleCount >= widget.students.length) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 180) {
      setState(() {
        _visibleCount = (_visibleCount + _pageSize).clamp(0, widget.students.length);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (widget.students.isEmpty) {
      return Center(
        child: Text(
          'No unassigned students in this section.',
          style: t.bodySmall?.copyWith(color: AppColors.gray),
        ),
      );
    }

    final shownCount = _visibleCount.clamp(0, widget.students.length);
    final hasMore = shownCount < widget.students.length;

    return ListView.separated(
      controller: _scrollCtrl,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: shownCount + (hasMore ? 1 : 0),
      separatorBuilder: (_, _) =>
          const Divider(height: 1, indent: Gap.xl, endIndent: Gap.xl),
      itemBuilder: (context, index) {
        if (index >= shownCount) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.sm),
            child: Center(
              child: TextButton(
                onPressed: () {
                  setState(() {
                    _visibleCount =
                        (_visibleCount + _pageSize).clamp(0, widget.students.length);
                  });
                },
                child: Text(
                  'Load more (${widget.students.length - shownCount} remaining)',
                ),
              ),
            ),
          );
        }
        final entry = widget.students[index];
        final matric = entry.student.matricId.trim().toUpperCase();
        final isSelected = widget.selectedSet.contains(matric);
        final isDisabled = !isSelected && widget.limitReached;

        return Opacity(
          opacity: isDisabled ? 0.45 : 1.0,
          child: ListTile(
            key: ValueKey('allocate-student-$matric'),
            dense: true,
            enabled: !isDisabled,
            tileColor: isSelected
                ? AppColors.infoBg.withValues(alpha: 0.45)
                : Colors.transparent,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: Gap.xl,
              vertical: 3,
            ),
            leading: UserAvatar(name: entry.student.name, size: 36),
            title: Text(
              entry.student.name,
              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              entry.student.matricId,
              style: t.bodySmall,
            ),
            trailing: Checkbox(
              value: isSelected,
              onChanged: isDisabled ? null : (_) => widget.onToggleStudent(matric),
            ),
            onTap: isDisabled ? null : () => widget.onToggleStudent(matric),
          ),
        );
      },
    );
  }
}

class _BottomAssignBar extends StatelessWidget {
  const _BottomAssignBar({
    required this.selectedSeatCount,
    required this.selectedStudentCount,
    required this.canAssign,
    required this.isBusy,
    required this.onAssign,
  });

  static const double baseHeight = 76.0;

  final int selectedSeatCount;
  final int selectedStudentCount;
  final bool canAssign;
  final bool isBusy;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final label = selectedSeatCount <= 1
        ? 'Assign'
        : 'Assign ($selectedStudentCount / $selectedSeatCount)';

    return Container(
      height: baseHeight + bottomInset,
      padding: EdgeInsets.fromLTRB(Gap.xl, 14, Gap.xl, 14 + bottomInset),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton(
          key: const ValueKey('allocate-assign-btn'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            maximumSize: const Size.fromHeight(48),
          ),
          onPressed: canAssign ? onAssign : null,
          child: isBusy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.white,
                  ),
                )
              : Text(label),
        ),
      ),
    );
  }
}
