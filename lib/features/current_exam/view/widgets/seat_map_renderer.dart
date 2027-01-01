import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../model/seat_map_utils.dart';
import '../../model/sprint2_models.dart';

/// Exam hall seat map renderer with front-of-hall indicator, auto-fit scaling,
/// pinch/pan zoom, recentering, and search highlighting.
class SeatMapRenderer extends StatefulWidget {
  const SeatMapRenderer({
    super.key,
    required this.venue,
    required this.bySeat,
    required this.selectedSeats,
    required this.onSeatTap,
    this.onSeatLongPress,
    this.searchQuery = '',
    this.highlightedSeatCode,
    this.readOnly = false,
    this.showEmptySeatMoveHint = true,
    this.autoFocusSearchMatch = true,
    this.showInlineLegend = false,
    this.showVenueChip = false,
    this.examId,
  });

  final Venue venue;
  final Map<String, ExamAttendance> bySeat;
  final List<String> selectedSeats;
  final ValueChanged<String> onSeatTap;
  final ValueChanged<String>? onSeatLongPress;
  final String searchQuery;
  final String? highlightedSeatCode;
  final bool readOnly;
  final bool showEmptySeatMoveHint;
  final bool autoFocusSearchMatch;
  final bool showInlineLegend;
  final bool showVenueChip;
  final String? examId;

  @override
  State<SeatMapRenderer> createState() => _SeatMapRendererState();
}

class _SeatMapRendererState extends State<SeatMapRenderer>
    with SingleTickerProviderStateMixin {
  final TransformationController _transformCtrl = TransformationController();
  late final AnimationController _cameraAnimCtrl = AnimationController(
    vsync: this,
    duration: AppMotion.normal,
  );
  Animation<Matrix4>? _cameraAnimation;

  Matrix4 _fitMatrix = Matrix4.identity();
  bool _hasInitialFit = false;
  bool _suppressTransformEvents = false;
  bool _isDefaultView = true;
  bool? _lastWasLandscape;
  String _lastGeometryKey = '';
  String _lastFitSignature = '';
  String _lastFocusQuery = '';
  Size _lastViewportSize = Size.zero;
  _SeatGridGeometry? _lastGeometry;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_onTransformChanged);
    _cameraAnimCtrl.addListener(() {
      final anim = _cameraAnimation;
      if (anim != null) {
        _transformCtrl.value = anim.value;
      }
    });
  }

  @override
  void didUpdateWidget(covariant SeatMapRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoFocusSearchMatch &&
        widget.searchQuery.trim() != oldWidget.searchQuery.trim()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _maybeAutoFocusSearch();
      });
    }
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _cameraAnimCtrl.dispose();
    super.dispose();
  }

  double _xyScaleOf(Matrix4 m) =>
      math.sqrt(m.storage[0] * m.storage[0] + m.storage[1] * m.storage[1]);

  bool _isMatrixAtDefault(Matrix4 current, Matrix4 target) {
    final sCur = _xyScaleOf(current);
    final sTar = _xyScaleOf(target);
    final tCur = current.getTranslation();
    final tTar = target.getTranslation();
    return (sCur - sTar).abs() <= 0.025 &&
        (tCur.x - tTar.x).abs() <= 5.0 &&
        (tCur.y - tTar.y).abs() <= 5.0;
  }

  void _onTransformChanged() {
    if (_suppressTransformEvents) return;
    final nextDefault = _isMatrixAtDefault(_transformCtrl.value, _fitMatrix);
    if (nextDefault != _isDefaultView && mounted) {
      setState(() => _isDefaultView = nextDefault);
    }
  }

  void _animateToMatrix(Matrix4 target) {
    _cameraAnimCtrl.stop();
    final duration = mounted ? AppMotion.of(context, AppMotion.normal) : AppMotion.normal;
    if (duration == Duration.zero) {
      _transformCtrl.value = target.clone();
      return;
    }
    _cameraAnimCtrl.duration = duration;
    _cameraAnimation = Matrix4Tween(
      begin: _transformCtrl.value.clone(),
      end: target.clone(),
    ).animate(
      CurvedAnimation(parent: _cameraAnimCtrl, curve: Curves.easeOutCubic),
    );
    _cameraAnimCtrl.forward(from: 0.0);
  }

  void _syncFitMatrix({
    required Size viewportSize,
    required _SeatGridGeometry geometry,
    required String geometryKey,
    required bool isLandscape,
  }) {
    _lastViewportSize = viewportSize;
    _lastGeometry = geometry;

    final orientationFlipped = _lastWasLandscape != null && _lastWasLandscape != isLandscape;
    final geometryChanged = _lastGeometryKey.isNotEmpty && _lastGeometryKey != geometryKey;
    _lastWasLandscape = isLandscape;
    _lastGeometryKey = geometryKey;

    final sig =
        '$geometryKey|${viewportSize.width.round()}x${viewportSize.height.round()}|'
        '${geometry.contentWidth.round()}x${geometry.contentHeight.round()}';
    if (sig == _lastFitSignature && !orientationFlipped && !geometryChanged) return;
    _lastFitSignature = sig;

    if (viewportSize.width <= 0 || viewportSize.height <= 0) return;

    final scaleX = viewportSize.width / geometry.contentWidth;
    final scaleY = viewportSize.height / geometry.contentHeight;
    final fitScale = math.min(scaleX, scaleY).clamp(0.25, 1.0);
    final scaledW = geometry.contentWidth * fitScale;
    final scaledH = geometry.contentHeight * fitScale;
    final tx = (viewportSize.width - scaledW) / 2.0;
    final ty = (viewportSize.height - scaledH) / 2.0;

    final nextFit = Matrix4.identity()
      ..translateByDouble(tx, ty, 0.0, 1.0)
      ..scaleByDouble(fitScale, fitScale, 1.0, 1.0);

    final shouldRefit = _isDefaultView || orientationFlipped || geometryChanged;
    _fitMatrix = nextFit;

    if (!_hasInitialFit) {
      // Apply the initial centered fit synchronously BEFORE InteractiveViewer
      // mounts so frame 1 renders in place immediately with zero jump or shift.
      _hasInitialFit = true;
      _isDefaultView = true;
      _suppressTransformEvents = true;
      _transformCtrl.value = nextFit.clone();
      _suppressTransformEvents = false;
      return;
    }

    if (shouldRefit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _suppressTransformEvents = true;
        _transformCtrl.value = _fitMatrix.clone();
        _suppressTransformEvents = false;
        if (!_isDefaultView) {
          setState(() => _isDefaultView = true);
        }
      });
    }
  }

  void _maybeAutoFocusSearch() {
    final query = widget.searchQuery.trim();
    if (query == _lastFocusQuery) return;
    _lastFocusQuery = query;

    final geometry = _lastGeometry;
    if (geometry == null ||
        _lastViewportSize.width <= 0 ||
        _lastViewportSize.height <= 0) {
      return;
    }

    if (query.isEmpty) {
      _resetView();
      return;
    }

    final matchedCoords = <(int row, int col)>[];
    for (var r = 0; r < geometry.rows; r++) {
      final rowLabel = seatRowLabel(r);
      for (var c = 0; c < geometry.cols; c++) {
        final code = '$rowLabel${c + 1}';
        if (_isHighlighted(code, widget.bySeat[code])) {
          matchedCoords.add((r, c));
        }
      }
    }

    if (matchedCoords.isEmpty) return;

    var sumX = 0.0;
    var sumY = 0.0;
    for (final (r, c) in matchedCoords) {
      final center = geometry.seatCenter(r, c);
      sumX += center.dx;
      sumY += center.dy;
    }
    final avgX = sumX / matchedCoords.length;
    final avgY = sumY / matchedCoords.length;

    final fitScale = _xyScaleOf(_fitMatrix);
    final targetScale = matchedCoords.length == 1
        ? math.max(fitScale, 1.25).clamp(0.25, 2.2)
        : math.max(fitScale, 1.0).clamp(0.25, 1.6);

    final tx = (_lastViewportSize.width / 2.0) - (avgX * targetScale);
    final ty = (_lastViewportSize.height / 2.0) - (avgY * targetScale);

    final targetMatrix = Matrix4.identity()
      ..translateByDouble(tx, ty, 0.0, 1.0)
      ..scaleByDouble(targetScale, targetScale, 1.0, 1.0);
    _animateToMatrix(targetMatrix);
  }

  void _resetView() {
    _animateToMatrix(_fitMatrix);
  }

  bool _isHighlighted(String seatCode, ExamAttendance? occupant) {
    return SeatSearchMatcher.isSeatHighlighted(
      seatCode: seatCode,
      occupant: occupant,
      highlightedSeatCode: widget.highlightedSeatCode,
      searchQuery: widget.searchQuery,
    );
  }

  @override
  Widget build(BuildContext context) {
    final venue = widget.venue;
    final bySeat = widget.bySeat;
    final selectedSeats = widget.readOnly ? const <String>[] : widget.selectedSeats;
    final rows = math.max(1, venue.row);
    final cols = math.max(1, venue.column);
    final aisleOffsets = venue.effectiveAisles;
    final rowWalkways = venue.effectiveRowWalkways.toSet();
    final isLectureHall = venue.type == VenueType.lectureHall;
    final selectedSet = selectedSeats.toSet();

    final singleEmptySelected = widget.showEmptySeatMoveHint &&
        !widget.readOnly &&
        selectedSeats.length == 1 &&
        !bySeat.containsKey(selectedSeats.first);

    final hasHeaderContent = widget.showVenueChip || widget.showInlineLegend || singleEmptySelected;

    final geometry = _SeatGridGeometry(
      rows: rows,
      cols: cols,
      chairSize: isLectureHall ? 38.0 : 44.0,
      chairGap: isLectureHall ? 7.0 : 10.0,
      aisleGap: isLectureHall ? 18.0 : 22.0,
      aisleOffsets: aisleOffsets,
      rowWalkways: rowWalkways,
      frontStageHeight: isLectureHall ? 38.0 : 32.0,
    );

    final headerSection = !hasHeaderContent
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.showVenueChip) ...[
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.divider),
                        ),
                        child: Text(
                          venue.type.displayLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.showInlineLegend || singleEmptySelected)
                    const SizedBox(height: Gap.sm),
                ],
                if (widget.showInlineLegend) ...[
                  _SeatMapLegend(showSelected: !widget.readOnly),
                  if (singleEmptySelected) const SizedBox(height: Gap.sm),
                ],
                if (singleEmptySelected)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.infoBg,
                      borderRadius: BorderRadius.circular(Radii.input),
                    ),
                    child: Text(
                      'Empty seat ${selectedSeats.first} selected — tap an occupied seat to move a student here.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.blue,
                      ),
                    ),
                  ),
              ],
            ),
          );

    final motionDuration = AppMotion.of(context, const Duration(milliseconds: 180));

    final mapViewport = LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (viewportSize.width <= 0 || viewportSize.height <= 0) {
          return const SizedBox.shrink();
        }
        _syncFitMatrix(
          viewportSize: viewportSize,
          geometry: geometry,
          geometryKey:
              '${venue.type.wireValue}:$rows:$cols:${aisleOffsets.join(",")}:${rowWalkways.join(",")}',
          isLandscape: MediaQuery.orientationOf(context) == Orientation.landscape,
        );

        final fitScale = _xyScaleOf(_fitMatrix);
        final effectiveMinScale = math.min(0.45, fitScale);
        final marginX = math.max(80.0, viewportSize.width * 0.65);
        final marginY = math.max(80.0, viewportSize.height * 0.65);

        return Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: _transformCtrl,
                constrained: false,
                minScale: effectiveMinScale,
                maxScale: 2.6,
                boundaryMargin: EdgeInsets.symmetric(
                  horizontal: marginX,
                  vertical: marginY,
                ),
                child: SizedBox(
                  width: geometry.contentWidth,
                  height: geometry.contentHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: _SeatGridGeometry.horizontalPad,
                      vertical: _SeatGridGeometry.verticalPad,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // In-map Whiteboard · Invigilator Desk / Lectern indicator
                        SizedBox(
                          width: geometry.seatRowsWidth,
                          height: geometry.frontStageHeight,
                          child: _FrontStageIndicator(isLectureHall: isLectureHall),
                        ),
                        const SizedBox(height: _SeatGridGeometry.frontStageGap),
                        // Column number indexers
                        SizedBox(
                          height: _SeatGridGeometry.colHeaderHeight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: _SeatGridGeometry.rowLabelWidth +
                                    _SeatGridGeometry.rowLabelGap,
                              ),
                              for (var c = 0; c < cols; c++) ...[
                                if (aisleOffsets.contains(c))
                                  SizedBox(width: geometry.aisleGap),
                                if (c > 0 && !aisleOffsets.contains(c))
                                  SizedBox(width: geometry.chairGap),
                                SizedBox(
                                  width: geometry.chairSize,
                                  child: Text(
                                    '${c + 1}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.grayTertiary,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(
                                width: _SeatGridGeometry.rowLabelWidth +
                                    _SeatGridGeometry.rowLabelGap,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: _SeatGridGeometry.colHeaderGap),
                        for (var r = 0; r < rows; r++) ...[
                          if (rowWalkways.contains(r))
                            SizedBox(
                              height: _SeatGridGeometry.walkwayHeight,
                              child: Center(
                                child: SizedBox(
                                  width: geometry.seatRowsWidth,
                                  child: const Divider(
                                    color: AppColors.divider,
                                    height: 1,
                                  ),
                                ),
                              ),
                            )
                          else if (r > 0)
                            SizedBox(height: geometry.chairGap),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: _SeatGridGeometry.rowLabelWidth,
                                child: Text(
                                  seatRowLabel(r),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.grayTertiary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: _SeatGridGeometry.rowLabelGap),
                              for (var c = 0; c < cols; c++) ...[
                                if (aisleOffsets.contains(c))
                                  SizedBox(width: geometry.aisleGap),
                                if (c > 0 && !aisleOffsets.contains(c))
                                  SizedBox(width: geometry.chairGap),
                                Builder(
                                  builder: (_) {
                                    final code = '${seatRowLabel(r)}${c + 1}';
                                    final occ = bySeat[code];
                                    return _CinemaSeatButton(
                                      seatCode: code,
                                      occupant: occ,
                                      size: geometry.chairSize,
                                      isSelected: selectedSet.contains(code),
                                      isSearchMatch: _isHighlighted(code, occ),
                                      onTap: widget.readOnly
                                          ? null
                                          : () => widget.onSeatTap(code),
                                      onLongPress: widget.readOnly ||
                                              widget.onSeatLongPress == null
                                          ? null
                                          : () => widget.onSeatLongPress!(code),
                                    );
                                  },
                                ),
                              ],
                              const SizedBox(
                                width: _SeatGridGeometry.rowLabelWidth +
                                    _SeatGridGeometry.rowLabelGap,
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Recenter floating button (shown only after panning/zooming)
            Positioned(
              top: 8,
              right: 8,
              child: IgnorePointer(
                ignoring: _isDefaultView,
                child: AnimatedOpacity(
                  opacity: _isDefaultView ? 0.0 : 1.0,
                  duration: motionDuration,
                  child: AnimatedScale(
                    scale: _isDefaultView ? 0.88 : 1.0,
                    duration: motionDuration,
                    curve: Curves.easeOutCubic,
                    child: Semantics(
                      button: true,
                      label: 'Recenter seat map view',
                      child: InkWell(
                        key: const ValueKey('seatmap-reset-view-btn'),
                        customBorder: const CircleBorder(),
                        onTap: _resetView,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppColors.white.withValues(alpha: 0.94),
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.divider),
                                boxShadow: Shadows.level2,
                              ),
                              child: const SizedBox(
                                width: 40,
                                height: 40,
                                child: Icon(
                                  Icons.center_focus_strong_rounded,
                                  size: 20,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    // Keep the outer LayoutBuilder -> Column -> Expanded structure constant so
    // toggling helper banners never unmounts/remounts InteractiveViewer.
    return LayoutBuilder(
      builder: (context, outerConstraints) {
        if (hasHeaderContent && outerConstraints.maxHeight < 180) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                headerSection,
                SizedBox(
                  height: math.max(160.0, outerConstraints.maxHeight),
                  child: mapViewport,
                ),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasHeaderContent) headerSection,
            Expanded(child: mapViewport),
          ],
        );
      },
    );
  }
}

class _SeatGridGeometry {
  const _SeatGridGeometry({
    required this.rows,
    required this.cols,
    required this.chairSize,
    required this.chairGap,
    required this.aisleGap,
    required this.aisleOffsets,
    required this.rowWalkways,
    required this.frontStageHeight,
  });

  static const double horizontalPad = 20.0;
  static const double verticalPad = 18.0;
  static const double frontStageGap = 14.0;
  static const double rowLabelWidth = 22.0;
  static const double rowLabelGap = 6.0;
  static const double colHeaderHeight = 16.0;
  static const double colHeaderGap = 6.0;
  static const double walkwayHeight = 17.0;

  final int rows;
  final int cols;
  final double chairSize;
  final double chairGap;
  final double aisleGap;
  final List<int> aisleOffsets;
  final Set<int> rowWalkways;
  final double frontStageHeight;

  int get _activeAisleCount => aisleOffsets.where((a) => a > 0 && a < cols).length;
  int get _activeWalkwayCount => rowWalkways.where((w) => w > 0 && w < rows).length;

  double get seatRowsWidth {
    final standardGaps = math.max(0, cols - 1 - _activeAisleCount);
    return cols * chairSize + standardGaps * chairGap + _activeAisleCount * aisleGap;
  }

  double get contentWidth =>
      horizontalPad * 2 + (rowLabelWidth + rowLabelGap) * 2 + seatRowsWidth;

  double get contentHeight {
    final standardRowGaps = math.max(0, rows - 1 - _activeWalkwayCount);
    final gridH = frontStageHeight +
        frontStageGap +
        colHeaderHeight +
        colHeaderGap +
        rows * chairSize +
        standardRowGaps * chairGap +
        _activeWalkwayCount * walkwayHeight;
    return verticalPad * 2 + gridH;
  }

  Offset seatCenter(int row, int col) {
    var x = horizontalPad + rowLabelWidth + rowLabelGap;
    for (var c = 0; c < col; c++) {
      x += chairSize;
      x += aisleOffsets.contains(c + 1) ? aisleGap : chairGap;
    }
    x += chairSize / 2.0;

    var y = verticalPad +
        frontStageHeight +
        frontStageGap +
        colHeaderHeight +
        colHeaderGap;
    for (var r = 0; r < row; r++) {
      y += chairSize;
      y += rowWalkways.contains(r + 1) ? walkwayHeight : chairGap;
    }
    y += chairSize / 2.0;
    return Offset(x, y);
  }
}

enum ChairVisualState { empty, occupied, selected, checkedOut }

enum MapLegendMode { currentExam, allocateSeats }

/// Dedicated full-screen modal page showing the seat map legend and venue
/// orientation guide, dismissed via the upper-left cross (`×`) icon.
class MapLegendModalPage extends StatelessWidget {
  const MapLegendModalPage({
    super.key,
    required this.mode,
    this.venue,
  });

  final MapLegendMode mode;
  final Venue? venue;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final isCurrentExam = mode == MapLegendMode.currentExam;
    final isLectureHall = venue?.type == VenueType.lectureHall;

    final statusItems = <({ChairVisualState state, String title, String desc})>[
      (
        state: ChairVisualState.occupied,
        title: isCurrentExam ? 'Occupied' : 'Planned',
        desc: isCurrentExam ? 'Checked in' : 'Planned in manual map',
      ),
      (
        state: ChairVisualState.selected,
        title: 'Selected',
        desc: 'Selected for action',
      ),
      if (isCurrentExam)
        (
          state: ChairVisualState.checkedOut,
          title: 'Checked Out',
          desc: 'Submitted and exited',
        ),
      (
        state: ChairVisualState.empty,
        title: 'Empty',
        desc: 'Available seat',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          key: const ValueKey('map-legend-close-btn'),
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Map Legend'),
      ),
      body: SafeArea(
        child: ReadableContent(
          child: ListView(
            padding: const EdgeInsets.all(Gap.xl),
            children: [
              if (venue != null) ...[
                AppCard(
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(Radii.input),
                        ),
                        child: Icon(
                          isLectureHall
                              ? Icons.stadium_outlined
                              : Icons.meeting_room_outlined,
                          size: 20,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(venue!.hall, style: t.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              '${venue!.type.displayLabel} · ${venue!.row} rows × ${venue!.column} columns',
                              style: t.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.xl),
              ],
              const SectionLabel('Seat Status'),
              const SizedBox(height: Gap.sm),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
                child: Column(
                  children: [
                    for (var i = 0; i < statusItems.length; i++) ...[
                      if (i > 0) const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Gap.md),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 34,
                              height: 34,
                              child: CustomPaint(
                                painter: CinemaChairPainter(state: statusItems[i].state),
                              ),
                            ),
                            const SizedBox(width: Gap.lg),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    statusItems[i].title,
                                    style: t.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(statusItems[i].desc, style: t.bodySmall),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isCurrentExam) ...[
                const SizedBox(height: Gap.xl),
                const SectionLabel('Indicators'),
                const SizedBox(height: Gap.sm),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Gap.md),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 34,
                              height: 34,
                              child: Center(
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: const BoxDecoration(
                                    color: AppColors.success,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    size: 14,
                                    color: AppColors.white,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: Gap.lg),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Verified Seat',
                                    style: t.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Identity verified',
                                    style: t.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Gap.md),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 34,
                              height: 34,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(Radii.card),
                                  border: Border.all(color: AppColors.action, width: 2),
                                ),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: CustomPaint(
                                    painter: CinemaChairPainter(
                                      state: ChairVisualState.occupied,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: Gap.lg),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Search Highlight',
                                    style: t.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Matches search or ticket',
                                    style: t.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Gap.xl),
              const SectionLabel('Hall Orientation'),
              const SizedBox(height: Gap.sm),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _FrontStageIndicator(isLectureHall: isLectureHall),
                    const SizedBox(height: Gap.md),
                    Text(
                      'Front of hall · Pinch to zoom · Rotate for full view',
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeatMapLegend extends StatelessWidget {
  const _SeatMapLegend({this.showSelected = true});

  final bool showSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        const _LegendChairItem(label: 'Occupied', state: ChairVisualState.occupied),
        if (showSelected)
          const _LegendChairItem(label: 'Selected', state: ChairVisualState.selected),
        const _LegendChairItem(label: 'Checked Out', state: ChairVisualState.checkedOut),
        const _LegendChairItem(label: 'Empty', state: ChairVisualState.empty),
      ],
    );
  }
}

class _LegendChairItem extends StatelessWidget {
  const _LegendChairItem({required this.label, required this.state});

  final String label;
  final ChairVisualState state;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 15,
          height: 15,
          child: CustomPaint(painter: CinemaChairPainter(state: state)),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.gray),
        ),
      ],
    );
  }
}

class _FrontStageIndicator extends StatelessWidget {
  const _FrontStageIndicator({required this.isLectureHall});
  final bool isLectureHall;

  @override
  Widget build(BuildContext context) {
    if (isLectureHall) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 18,
            width: double.infinity,
            child: CustomPaint(painter: _LectureStageArcPainter()),
          ),
          const SizedBox(height: 2),
          const Text(
            'LECTERN · FRONT STAGE',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.9,
              color: AppColors.grayTertiary,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.input),
        border: Border.all(color: AppColors.divider),
      ),
      alignment: Alignment.center,
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'WHITEBOARD · INVIGILATOR DESK',
          maxLines: 1,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.9,
            color: AppColors.gray,
          ),
        ),
      ),
    );
  }
}

class _LectureStageArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(16, size.height - 3)
      ..quadraticBezierTo(size.width / 2, 2, size.width - 16, size.height - 3);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CinemaSeatButton extends StatelessWidget {
  const _CinemaSeatButton({
    required this.seatCode,
    required this.occupant,
    required this.size,
    required this.isSelected,
    required this.isSearchMatch,
    required this.onTap,
    this.onLongPress,
  });

  final String seatCode;
  final ExamAttendance? occupant;
  final double size;
  final bool isSelected;
  final bool isSearchMatch;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final isOccupied = occupant != null;
    final isCheckedOut = occupant?.isCheckedOut ?? false;
    final isVerified = occupant?.isVerified ?? false;

    final visualState = isSelected
        ? ChairVisualState.selected
        : isCheckedOut
            ? ChairVisualState.checkedOut
            : isOccupied
                ? ChairVisualState.occupied
                : ChairVisualState.empty;

    final labelColor = switch (visualState) {
      ChairVisualState.selected || ChairVisualState.occupied => AppColors.white,
      ChairVisualState.checkedOut => AppColors.seatCheckedOutLabel,
      ChairVisualState.empty => AppColors.gray,
    };

    final statusLabel = !isOccupied
        ? 'Empty'
        : isCheckedOut
            ? 'Checked Out'
            : 'Occupied';

    final ringColor = isSearchMatch
        ? AppColors.action
        : (isSelected ? AppColors.blue.withValues(alpha: 0.45) : null);

    return Semantics(
      button: onTap != null || onLongPress != null,
      selected: isSelected,
      label: 'Seat $seatCode, $statusLabel${isVerified ? ', Verified' : ''}${isSearchMatch ? ', Highlighted' : ''}',
      child: GestureDetector(
        key: ValueKey('seat-$seatCode'),
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedScale(
          scale: isSelected ? 1.05 : 1.0,
          duration: AppMotion.of(context, const Duration(milliseconds: 140)),
          curve: Curves.easeOutCubic,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (ringColor != null)
                  Positioned(
                    left: -3,
                    right: -3,
                    top: -3,
                    bottom: -3,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: isSearchMatch ? ValueKey('seat-highlight-$seatCode') : null,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(Radii.card),
                          border: Border.all(color: ringColor, width: 2),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: CustomPaint(painter: CinemaChairPainter(state: visualState)),
                ),
                Padding(
                  padding: EdgeInsets.only(bottom: size * 0.24),
                  child: Text(
                    seatCode,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      fontSize: size <= 38 ? 9.5 : 10.5,
                      fontWeight: FontWeight.w600,
                      color: labelColor,
                      height: 1.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (isVerified)
                  Positioned(
                    top: 0,
                    right: 1,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 1.5),
                      ),
                      child: const Icon(Icons.check, size: 7, color: AppColors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders a crisp cinema-style chair silhouette (rounded backrest, seat cushion,
/// and twin side armrests) using semantic [AppColors] tokens.
class CinemaChairPainter extends CustomPainter {
  const CinemaChairPainter({required this.state});

  final ChairVisualState state;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 44.0;
    final sy = size.height / 44.0;

    final (backFill, armFill, seatFill, strokeColor) = switch (state) {
      ChairVisualState.empty => (
          AppColors.seatEmptyBack,
          AppColors.seatEmptyArm,
          AppColors.seatEmptySeat,
          AppColors.seatEmptyStroke,
        ),
      ChairVisualState.occupied => (
          AppColors.ink,
          AppColors.seatOccupiedArm,
          AppColors.seatOccupiedSeat,
          null,
        ),
      ChairVisualState.selected => (
          AppColors.blue,
          AppColors.seatSelectedArm,
          AppColors.seatSelectedSeat,
          null,
        ),
      ChairVisualState.checkedOut => (
          AppColors.successBg,
          AppColors.seatCheckedOutArm,
          AppColors.seatCheckedOutSeat,
          AppColors.success,
        ),
    };

    void drawPart(RRect rrect, Color fill, {double strokeWidth = 1.4}) {
      canvas.drawRRect(rrect, Paint()..color = fill);
      if (strokeColor != null) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = strokeColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth * math.min(sx, sy),
        );
      }
    }

    // Backrest
    drawPart(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(8 * sx, 4 * sy, 28 * sx, 24 * sy),
        Radius.circular(6.5 * sx),
      ),
      backFill,
      strokeWidth: 1.5,
    );

    // Left & right armrests
    drawPart(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2.5 * sx, 17 * sy, 5 * sx, 17 * sy),
        Radius.circular(2.5 * sx),
      ),
      armFill,
      strokeWidth: 1.2,
    );
    drawPart(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(36.5 * sx, 17 * sy, 5 * sx, 17 * sy),
        Radius.circular(2.5 * sx),
      ),
      armFill,
      strokeWidth: 1.2,
    );

    // Seat cushion
    drawPart(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(8 * sx, 30 * sy, 28 * sx, 8.5 * sy),
        Radius.circular(4 * sx),
      ),
      seatFill,
      strokeWidth: 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant CinemaChairPainter oldDelegate) => oldDelegate.state != state;
}
