import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/active_view_tracker.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../model/scan_outcome_data.dart';
import '../model/seat_map_utils.dart';
import '../model/sprint2_models.dart';
import '../viewmodel/current_exam_viewmodel.dart';
import 'allocate_seats_page.dart';
import 'attendance_page.dart';
import 'chat_room_page.dart';
import 'scan_nfc_page.dart';
import 'scan_outcome_page.dart';
import 'widgets/current_exam_modals.dart';
import 'widgets/seat_map_renderer.dart';

enum _CurrentExamMenuAction {
  allocateSeatsManually,
  viewMapLegend,
}

/// Live exam management screen with seat map, action bottom sheet, and
/// Attendance / Scan / Chat bottom bar.
class CurrentExamPage extends ConsumerStatefulWidget {
  const CurrentExamPage({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<CurrentExamPage> createState() => _CurrentExamPageState();
}

class _CurrentExamPageState extends ConsumerState<CurrentExamPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _wasLandscape = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openAllocateSeats() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => AllocateSeatsPage(examId: widget.examId)),
    );
  }

  void _openMapLegend(Venue? venue) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MapLegendModalPage(
          mode: MapLegendMode.currentExam,
          venue: venue,
        ),
      ),
    );
  }

  void _openAttendance() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => AttendancePage(examId: widget.examId)),
    );
  }

  void _openChat() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ChatRoomPage(examId: widget.examId)),
    );
  }

  Future<void> _openSelectAction() async {
    FocusScope.of(context).unfocus();
    final mode = await showSelectActionSheet(context);
    if (!mounted || mode == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ScanNfcPage(examId: widget.examId, mode: mode),
      ),
    );
  }

  Future<void> _openVerifySeat(String seatCode) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ScanNfcPage(
          examId: widget.examId,
          mode: ScanActionMode.verifySeat,
          targetSeatCode: seatCode,
        ),
      ),
    );
  }

  Future<void> _handleRemove(ExamAttendance occupant) async {
    final confirmed = await showRemoveConfirmDialog(context, occupant: occupant);
    if (!mounted || !confirmed) return;
    final outcome = await ref
        .read(currentExamViewModelProvider(widget.examId).notifier)
        .confirmRemove(occupant.seatCode);
    if (!mounted || outcome == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ScanOutcomePage(args: outcome)),
    );
  }

  Future<void> _handleSwap(Map<String, ExamAttendance> bySeat, List<String> selected) async {
    if (selected.length != 2) return;
    final seatA = selected[0];
    final seatB = selected[1];
    final confirmed = await showSwapConfirmDialog(
      context,
      seatA: seatA,
      seatB: seatB,
      occupantA: bySeat[seatA],
      occupantB: bySeat[seatB],
    );
    if (!mounted || !confirmed) return;
    final outcome = await ref
        .read(currentExamViewModelProvider(widget.examId).notifier)
        .confirmSwap(bySeat);
    if (!mounted || outcome == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ScanOutcomePage(args: outcome)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(examSessionStreamProvider(widget.examId));
    final attendancesAsync = ref.watch(examAttendancesStreamProvider(widget.examId));
    final uiState = ref.watch(currentExamViewModelProvider(widget.examId));
    final vm = ref.read(currentExamViewModelProvider(widget.examId).notifier);

    final session = sessionAsync.value;
    if (session != null && !uiState.fiamTriggered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) vm.notifySessionOpened(session.code);
      });
    }

    final attendances = attendancesAsync.value ?? const <ExamAttendance>[];
    final unreadChatCount = ref.watch(unreadChatCountProvider(widget.examId));
    final bySeat = <String, ExamAttendance>{
      for (final a in attendances)
        if (a.seatCode.isNotEmpty) a.seatCode: a,
    };
    final sheetMode = vm.sheetModeFor(bySeat);
    final isLandscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    if (isLandscape && !_wasLandscape) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        FocusManager.instance.primaryFocus?.unfocus();
      });
    }
    _wasLandscape = isLandscape;
    final navTotalHeight = _CurrentExamBottomNav.height + MediaQuery.paddingOf(context).bottom;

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
                key: const ValueKey('current-exam-landscape-map'),
                examId: widget.examId,
                venue: sessionData.venue,
                bySeat: bySeat,
                selectedSeats: const [],
                searchQuery: '',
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
        title: const Text('Current Exam'),
        actions: [
          PopupMenuButton<_CurrentExamMenuAction>(
            key: const ValueKey('current-exam-ellipsis-menu'),
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (action) {
              switch (action) {
                case _CurrentExamMenuAction.allocateSeatsManually:
                  _openAllocateSeats();
                case _CurrentExamMenuAction.viewMapLegend:
                  _openMapLegend(session?.venue);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _CurrentExamMenuAction.allocateSeatsManually,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.grid_view_rounded, size: 19, color: AppColors.ink),
                    SizedBox(width: Gap.sm),
                    Flexible(
                      child: Text(
                        'Allocate Seats Manually',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _CurrentExamMenuAction.viewMapLegend,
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
        loading: () => const SeatMapPageSkeleton(
          showSearchBar: true,
          showBottomNav: true,
        ),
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

          return LayoutBuilder(
            builder: (context, constraints) {
              final availableAboveNav = math.max(0.0, constraints.maxHeight - navTotalHeight);

              return Stack(
                children: [
                  Positioned.fill(
                    bottom: navTotalHeight,
                    child: Column(
                      children: [
                        _SeatSearchBar(
                          controller: _searchCtrl,
                          query: uiState.searchQuery,
                          venue: sessionData.venue,
                          bySeat: bySeat,
                          onChanged: vm.setSearchQuery,
                          onClear: () {
                            _searchCtrl.clear();
                            vm.clearSearch();
                            FocusScope.of(context).unfocus();
                          },
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: SeatMapRenderer(
                              examId: widget.examId,
                              venue: sessionData.venue,
                              bySeat: bySeat,
                              selectedSeats: uiState.selectedSeats,
                              searchQuery: uiState.searchQuery,
                              onSeatTap: (code) {
                                FocusScope.of(context).unfocus();
                                vm.toggleSeat(code, bySeat);
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: navTotalHeight,
                    child: _AnimatedSeatActionSheet(
                      mode: sheetMode,
                      maxHeight: availableAboveNav,
                      selectedSeats: uiState.selectedSeats,
                      bySeat: bySeat,
                      isBusy: uiState.isBusy,
                      onSetExpanded: (expanded) {
                        FocusScope.of(context).unfocus();
                        vm.setFullSheet(expanded);
                      },
                      onDismiss: vm.clearSelection,
                      onVerify: () {
                        if (uiState.selectedSeats.isNotEmpty) {
                          _openVerifySeat(uiState.selectedSeats.first);
                        }
                      },
                      onRemove: () {
                        if (uiState.selectedSeats.isEmpty) return;
                        final occ = bySeat[uiState.selectedSeats.first];
                        if (occ != null) _handleRemove(occ);
                      },
                      onSwap: () => _handleSwap(bySeat, uiState.selectedSeats),
                    ),
                  ),

                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _CurrentExamBottomNav(
                      onAttendanceTap: _openAttendance,
                      onScanTap: _openSelectAction,
                      onChatTap: _openChat,
                      hasUnreadChat: unreadChatCount > 0,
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

/// Interactive, smoothly animated contextual bottom sheet supporting:
/// - Smooth slide-up entry & slide-down exit (`_presenceCtrl`)
/// - Continuous finger-tracking height expansion (`_expandCtrl`)
/// - Swipe-down dismissal and velocity-aware detent snapping
class _AnimatedSeatActionSheet extends StatefulWidget {
  const _AnimatedSeatActionSheet({
    required this.mode,
    required this.maxHeight,
    required this.selectedSeats,
    required this.bySeat,
    required this.isBusy,
    required this.onSetExpanded,
    required this.onDismiss,
    required this.onVerify,
    required this.onRemove,
    required this.onSwap,
  });

  final SeatSheetMode mode;
  final double maxHeight;
  final List<String> selectedSeats;
  final Map<String, ExamAttendance> bySeat;
  final bool isBusy;
  final ValueChanged<bool> onSetExpanded;
  final VoidCallback onDismiss;
  final VoidCallback onVerify;
  final VoidCallback onRemove;
  final VoidCallback onSwap;

  @override
  State<_AnimatedSeatActionSheet> createState() => _AnimatedSeatActionSheetState();
}

class _AnimatedSeatActionSheetState extends State<_AnimatedSeatActionSheet>
    with TickerProviderStateMixin {
  static const double _compactHeight = 172.0;
  static const double _swapHeight = 182.0;

  late final AnimationController _presenceCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 220),
    value: widget.mode == SeatSheetMode.hidden ? 0.0 : 1.0,
  );

  late final AnimationController _expandCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 260),
    value: widget.mode == SeatSheetMode.singleFull ? 1.0 : 0.0,
  );

  late SeatSheetMode _lastVisibleMode =
      widget.mode == SeatSheetMode.hidden ? SeatSheetMode.singleCompact : widget.mode;
  late List<String> _lastSeats = List<String>.of(widget.selectedSeats);
  late Map<String, ExamAttendance> _lastBySeat = Map<String, ExamAttendance>.of(widget.bySeat);

  bool _isDragging = false;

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
  void didUpdateWidget(covariant _AnimatedSeatActionSheet oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.mode != SeatSheetMode.hidden) {
      _lastVisibleMode = widget.mode;
      _lastSeats = List<String>.of(widget.selectedSeats);
      _lastBySeat = Map<String, ExamAttendance>.of(widget.bySeat);
    }

    if (!_isDragging) {
      final disableAnim = MediaQuery.disableAnimationsOf(context);
      _presenceCtrl.duration = AppMotion.of(context, const Duration(milliseconds: 280));
      _presenceCtrl.reverseDuration = AppMotion.of(context, const Duration(milliseconds: 220));
      _expandCtrl.duration = AppMotion.of(context, const Duration(milliseconds: 300));
      _expandCtrl.reverseDuration = AppMotion.of(context, const Duration(milliseconds: 260));
      if (widget.mode == SeatSheetMode.hidden) {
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
        final targetExpand = widget.mode == SeatSheetMode.singleFull ? 1.0 : 0.0;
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

  double get _baseHeight =>
      math.min(_lastVisibleMode == SeatSheetMode.swapPair ? _swapHeight : _compactHeight, widget.maxHeight);

  double get _expandSpan => math.max(1.0, widget.maxHeight - _baseHeight);

  void _handleVerticalDragStart(DragStartDetails _) {
    _isDragging = true;
    _presenceCtrl.stop();
    _expandCtrl.stop();
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    final dy = details.delta.dy; // negative = dragging up, positive = dragging down
    final canExpand = _lastVisibleMode != SeatSheetMode.swapPair;

    if (canExpand && (_expandCtrl.value > 0 || (dy < 0 && _presenceCtrl.value >= 0.99))) {
      final nextExpand = _expandCtrl.value - (dy / _expandSpan);
      if (nextExpand < 0) {
        _expandCtrl.value = 0;
        final leftoverDown = -nextExpand * _expandSpan;
        _presenceCtrl.value =
            (_presenceCtrl.value - (leftoverDown / _compactHeight)).clamp(0.0, 1.0);
      } else {
        _expandCtrl.value = nextExpand.clamp(0.0, 1.0);
        _presenceCtrl.value = 1.0;
      }
    } else {
      _presenceCtrl.value = (_presenceCtrl.value - (dy / _baseHeight)).clamp(0.0, 1.0);
    }
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0.0; // negative = fast up, positive = fast down
    final canExpand = _lastVisibleMode != SeatSheetMode.swapPair;

    // 1. Check dismiss gesture (pulled down below compact or fast downward flick while compact)
    if (_presenceCtrl.value < 0.72 || (_expandCtrl.value <= 0.05 && velocity > 380)) {
      _expandCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
      _presenceCtrl.animateTo(0.0, curve: Curves.easeInCubic);
      widget.onDismiss();
      return;
    }

    // Ensure sheet stays fully presented
    _presenceCtrl.animateTo(1.0, curve: Curves.easeOutCubic);

    if (!canExpand) return;

    // 2. Snap between compact and full details
    final shouldExpand = velocity < -260 || (velocity <= 260 && _expandCtrl.value >= 0.35);
    _expandCtrl.animateTo(shouldExpand ? 1.0 : 0.0, curve: Curves.easeOutCubic);
    widget.onSetExpanded(shouldExpand);
  }

  void _handleTapHandle() {
    if (_lastVisibleMode == SeatSheetMode.swapPair) {
      widget.onDismiss();
      return;
    }
    final nextExpanded = _expandCtrl.value < 0.5;
    _expandCtrl.animateTo(nextExpanded ? 1.0 : 0.0, curve: Curves.easeOutCubic);
    widget.onSetExpanded(nextExpanded);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mode == SeatSheetMode.hidden && _presenceCtrl.isDismissed) {
      return const SizedBox.shrink();
    }

    final activeMode = widget.mode == SeatSheetMode.hidden ? _lastVisibleMode : widget.mode;
    final seats = widget.mode == SeatSheetMode.hidden ? _lastSeats : widget.selectedSeats;
    final bySeat = widget.mode == SeatSheetMode.hidden ? _lastBySeat : widget.bySeat;

    return AnimatedBuilder(
      animation: Listenable.merge([_presenceCtrl, _expandCtrl]),
      builder: (context, _) {
        final presence = _presenceCtrl.value;
        final expand = activeMode == SeatSheetMode.swapPair ? 0.0 : _expandCtrl.value;
        final currentHeight = activeMode == SeatSheetMode.swapPair
            ? math.min(_swapHeight, widget.maxHeight)
            : (_baseHeight + (_expandSpan * expand)).clamp(0.0, widget.maxHeight);
        final translateY = (1.0 - presence) * (currentHeight + 16.0);
        final topRadius = Radii.sheet + (4.0 * expand);

        return IgnorePointer(
          ignoring: widget.mode == SeatSheetMode.hidden,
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
                    border: const Border(top: BorderSide(color: AppColors.divider)),
                    boxShadow: Shadows.level3,
                  ),
                  child: SizedBox(
                    height: currentHeight,
                    child: Column(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragStart: _handleVerticalDragStart,
                          onVerticalDragUpdate: _handleVerticalDragUpdate,
                          onVerticalDragEnd: _handleVerticalDragEnd,
                          child: _buildHandle(
                            semanticLabel: activeMode == SeatSheetMode.swapPair
                                ? 'Clear seat selection'
                                : (expand >= 0.5
                                    ? 'Collapse seat details'
                                    : 'Expand seat details'),
                          ),
                        ),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: AppMotion.of(context, const Duration(milliseconds: 180)),
                            switchInCurve: Curves.easeOut,
                            switchOutCurve: Curves.easeIn,
                            child: _buildSheetBody(
                              context,
                              activeMode: activeMode,
                              showFullContent: expand >= 0.45,
                              seats: seats,
                              bySeat: bySeat,
                            ),
                          ),
                        ),
                        _buildPinnedFooter(
                          activeMode: activeMode,
                          seats: seats,
                          bySeat: bySeat,
                        ),
                      ],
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

  Widget _buildHandle({required String semanticLabel}) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        key: const ValueKey('sheet-handle'),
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
    );
  }

  Widget _buildSheetBody(
    BuildContext context, {
    required SeatSheetMode activeMode,
    required bool showFullContent,
    required List<String> seats,
    required Map<String, ExamAttendance> bySeat,
  }) {
    if (activeMode == SeatSheetMode.swapPair && seats.length == 2) {
      return KeyedSubtree(
        key: ValueKey('swap-${seats[0]}-${seats[1]}'),
        child: _buildSwapPair(context, seats: seats, bySeat: bySeat),
      );
    }

    if (seats.isEmpty) return const SizedBox.shrink();
    final occ = bySeat[seats.first];
    if (occ == null) return const SizedBox.shrink();

    if (showFullContent) {
      return KeyedSubtree(
        key: ValueKey('full-${seats.first}'),
        child: _buildSingleFull(context, seatCode: seats.first, occ: occ),
      );
    }

    return KeyedSubtree(
      key: ValueKey('compact-${seats.first}'),
      child: _buildSingleCompact(context, seatCode: seats.first, occ: occ),
    );
  }

  Widget _buildPinnedFooter({
    required SeatSheetMode activeMode,
    required List<String> seats,
    required Map<String, ExamAttendance> bySeat,
  }) {
    if (activeMode == SeatSheetMode.swapPair && seats.length == 2) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              maximumSize: const Size.fromHeight(48),
            ),
            onPressed: widget.isBusy ? null : widget.onSwap,
            icon: const Icon(Icons.swap_vert_rounded, size: 18),
            label: const Text('Swap'),
          ),
        ),
      );
    }

    if (seats.isEmpty || !bySeat.containsKey(seats.first)) {
      return const SizedBox.shrink();
    }

    return Padding(
      key: const ValueKey('sheet-fixed-action-footer'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: _VerifyRemoveButtonRow(
        isBusy: widget.isBusy,
        onVerify: widget.onVerify,
        onRemove: widget.onRemove,
        height: 48,
      ),
    );
  }

  Widget _buildSingleCompact(
    BuildContext context, {
    required String seatCode,
    required ExamAttendance occ,
  }) {
    final t = Theme.of(context).textTheme;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: _handleVerticalDragStart,
      onVerticalDragUpdate: _handleVerticalDragUpdate,
      onVerticalDragEnd: _handleVerticalDragEnd,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              UserAvatar(name: occ.studentName, size: 40),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      occ.studentName,
                      style: t.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      CurrentExamViewModel.formatCheckInMeta(occ),
                      style: t.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Gap.sm),
              StatusBadge(
                label: 'Seat $seatCode',
                tone: occ.isCheckedOut ? BadgeTone.success : BadgeTone.info,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSingleFull(
    BuildContext context, {
    required String seatCode,
    required ExamAttendance occ,
  }) {
    final t = Theme.of(context).textTheme;
    final rows = <(String, String)>[
      ('Matric ID', occ.matricId),
      ('Section', occ.section.isEmpty ? 'Not set' : formatSectionLabel(occ.section)),
      ('Seat Number', occ.seatCode),
      ('Checked In At', Fmt.time(occ.checkedInAt)),
      ('Verification', occ.isVerified ? 'Verified' : 'Pending'),
      if (occ.checkedOutAt != null) ('Checked Out At', Fmt.time(occ.checkedOutAt!)),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 4, Gap.xl, 4),
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: Gap.sm),
        children: [
          Center(child: UserAvatar(name: occ.studentName, size: 68)),
          const SizedBox(height: Gap.sm),
          Text(
            occ.studentName,
            textAlign: TextAlign.center,
            style: t.headlineSmall?.copyWith(fontSize: 22),
          ),
          const SizedBox(height: Gap.sm),
          Center(
            child: StatusBadge(
              label: occ.isCheckedOut ? 'Checked Out' : 'Checked In',
              tone: BadgeTone.success,
            ),
          ),
          const SizedBox(height: Gap.lg),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.card),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(rows[i].$1,
                              style: t.bodyMedium?.copyWith(color: AppColors.gray)),
                          const SizedBox(width: Gap.md),
                          Flexible(
                            child: Text(
                              rows[i].$2,
                              textAlign: TextAlign.end,
                              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwapPair(
    BuildContext context, {
    required List<String> seats,
    required Map<String, ExamAttendance> bySeat,
  }) {
    final seatA = seats[0];
    final seatB = seats[1];
    final occA = bySeat[seatA];
    final occB = bySeat[seatB];

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: _handleVerticalDragStart,
      onVerticalDragUpdate: _handleVerticalDragUpdate,
      onVerticalDragEnd: _handleVerticalDragEnd,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: Align(
          alignment: Alignment.center,
          child: Row(
            children: [
              Expanded(child: _SwapSeatPill(seatCode: seatA, occupant: occA)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.swap_horiz_rounded, color: AppColors.gray, size: 22),
              ),
              Expanded(child: _SwapSeatPill(seatCode: seatB, occupant: occB)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwapSeatPill extends StatelessWidget {
  const _SwapSeatPill({required this.seatCode, required this.occupant});

  final String seatCode;
  final ExamAttendance? occupant;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Seat $seatCode',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            occupant == null ? 'Empty seat' : occupant!.studentName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: occupant == null ? AppColors.gray : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerifyRemoveButtonRow extends StatelessWidget {
  const _VerifyRemoveButtonRow({
    required this.isBusy,
    required this.onVerify,
    required this.onRemove,
    required this.height,
  });

  final bool isBusy;
  final VoidCallback onVerify;
  final VoidCallback onRemove;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              key: const ValueKey('sheet-verify-btn'),
              style: FilledButton.styleFrom(
                minimumSize: Size.fromHeight(height),
                maximumSize: Size.fromHeight(height),
              ),
              onPressed: isBusy ? null : onVerify,
              icon: const Icon(Icons.verified_user_outlined, size: 18),
              label: const Text('Verify'),
            ),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('sheet-remove-btn'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                minimumSize: Size.fromHeight(height),
                maximumSize: Size.fromHeight(height),
              ),
              onPressed: isBusy ? null : onRemove,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Remove'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SeatSearchBar extends StatelessWidget {
  const _SeatSearchBar({
    required this.controller,
    required this.query,
    required this.venue,
    required this.bySeat,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String query;
  final Venue venue;
  final Map<String, ExamAttendance> bySeat;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  int _countMatches() {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return 0;
    var count = 0;
    for (final code in venue.generateSeatCodes()) {
      if (SeatSearchMatcher.matchesQuery(
        rawQuery: trimmed,
        seatCode: code,
        occupant: bySeat[code],
      )) {
        count++;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = query.trim().isNotEmpty;
    final matches = hasQuery ? _countMatches() : 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
      child: AppSearchBar(
        fieldKey: const ValueKey('current-exam-search-field'),
        clearButtonKey: const ValueKey('current-exam-search-clear'),
        controller: controller,
        query: query,
        hintText: 'Search seat, name, or Matric ID',
        showMatchCount: true,
        matchCount: matches,
        onChanged: onChanged,
        onClear: onClear,
      ),
    );
  }
}

class _CurrentExamBottomNav extends StatelessWidget {
  const _CurrentExamBottomNav({
    required this.onAttendanceTap,
    required this.onScanTap,
    required this.onChatTap,
    this.hasUnreadChat = false,
  });

  static const double height = 74;

  final VoidCallback onAttendanceTap;
  final VoidCallback onScanTap;
  final VoidCallback onChatTap;
  final bool hasUnreadChat;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      height: height + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _BottomNavButton(
                  icon: Icons.fact_check_outlined,
                  label: 'Attendance',
                  onTap: onAttendanceTap,
                ),
                const SizedBox(width: 72),
                _BottomNavButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Chat',
                  showBadge: hasUnreadChat,
                  semanticLabel: hasUnreadChat ? 'Chat, unread messages' : 'Chat',
                  badgeKey: const ValueKey('chat-unread-badge'),
                  onTap: onChatTap,
                ),
              ],
            ),
          ),
          Positioned(
            top: -18,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  button: true,
                  label: 'Scan NFC',
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      key: const ValueKey('nav-scan-fab'),
                      customBorder: const CircleBorder(),
                      onTap: onScanTap,
                      child: Ink(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.action,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.white, width: 3),
                        ),
                        child: const Icon(Icons.nfc_rounded, color: AppColors.white, size: 25),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Scan',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.gray,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNavButton extends StatelessWidget {
  const _BottomNavButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.showBadge = false,
    this.badgeKey,
    this.semanticLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool showBadge;
  final Key? badgeKey;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.button),
        onTap: onTap,
        child: SizedBox(
          width: 112,
          height: 60,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, size: 22, color: AppColors.gray),
                  if (showBadge)
                    Positioned(
                      top: -2,
                      right: -4,
                      child: Container(
                        key: badgeKey,
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: AppColors.action,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.white, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, height: 1.2, color: AppColors.gray),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
