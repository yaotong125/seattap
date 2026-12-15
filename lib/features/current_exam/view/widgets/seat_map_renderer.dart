import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../model/sprint2_models.dart';
import 'seatchart_webview.dart';

/// Renders the visual exam hall seat map.
///
/// - On Android / iOS, mounts [SeatchartWebView] (`webview_flutter`) pointing to
///   SeatTap's redesigned TypeScript `seatchart` webpage deployed on Vercel and syncs
///   seat selections bidirectionally.
/// - Automatically falls back to the matching local cinema-chair renderer
///   ([_CinemaChairFallbackGrid]) when offline or in headless widget test environments.
class SeatMapRenderer extends StatefulWidget {
  const SeatMapRenderer({
    super.key,
    required this.venue,
    required this.bySeat,
    required this.selectedSeats,
    required this.onSeatTap,
    this.onExternalSelectionChanged,
    this.searchQuery = '',
    this.examId,
    this.preferWebView = true,
  });

  final Venue venue;
  final Map<String, ExamAttendance> bySeat;
  final List<String> selectedSeats;
  final ValueChanged<String> onSeatTap;
  final ValueChanged<List<String>>? onExternalSelectionChanged;
  final String searchQuery;
  final String? examId;
  final bool preferWebView;

  @override
  State<SeatMapRenderer> createState() => _SeatMapRendererState();
}

class _SeatMapRendererState extends State<SeatMapRenderer> {
  bool _webViewFailed = false;

  @override
  void didUpdateWidget(covariant SeatMapRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.venue.seatMapWebUrl != widget.venue.seatMapWebUrl) {
      _webViewFailed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final canUseWebView =
        widget.preferWebView && !_webViewFailed && SeatchartWebView.isPlatformSupported;

    if (canUseWebView) {
      final resolvedUrl = (widget.venue.seatMapWebUrl != null &&
              widget.venue.seatMapWebUrl!.trim().isNotEmpty)
          ? widget.venue.seatMapWebUrl!.trim()
          : kDefaultSeatMapWebUrl;

      return SeatchartWebView(
        venue: widget.venue,
        bySeat: widget.bySeat,
        selectedSeats: widget.selectedSeats,
        searchQuery: widget.searchQuery,
        examId: widget.examId,
        baseUrl: resolvedUrl,
        onSeatTap: widget.onSeatTap,
        onSelectionChanged: widget.onExternalSelectionChanged,
        onLoadFailed: () {
          if (mounted) setState(() => _webViewFailed = true);
        },
      );
    }

    return _CinemaChairFallbackGrid(
      venue: widget.venue,
      bySeat: widget.bySeat,
      selectedSeats: widget.selectedSeats,
      onSeatTap: widget.onSeatTap,
      searchQuery: widget.searchQuery,
    );
  }
}

enum ChairVisualState { empty, occupied, selected, checkedOut }

class _SeatMapLegend extends StatelessWidget {
  const _SeatMapLegend();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        _LegendChairItem(label: 'Occupied', state: ChairVisualState.occupied),
        _LegendChairItem(label: 'Selected', state: ChairVisualState.selected),
        _LegendChairItem(label: 'Checked Out', state: ChairVisualState.checkedOut),
        _LegendChairItem(label: 'Empty', state: ChairVisualState.empty),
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

class _CinemaChairFallbackGrid extends StatefulWidget {
  const _CinemaChairFallbackGrid({
    required this.venue,
    required this.bySeat,
    required this.selectedSeats,
    required this.onSeatTap,
    required this.searchQuery,
  });

  final Venue venue;
  final Map<String, ExamAttendance> bySeat;
  final List<String> selectedSeats;
  final ValueChanged<String> onSeatTap;
  final String searchQuery;

  @override
  State<_CinemaChairFallbackGrid> createState() => _CinemaChairFallbackGridState();
}

class _CinemaChairFallbackGridState extends State<_CinemaChairFallbackGrid>
    with SingleTickerProviderStateMixin {
  final TransformationController _transformCtrl = TransformationController();
  late final AnimationController _resetAnimCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<Matrix4>? _resetAnimation;
  Matrix4 _fitMatrix = Matrix4.identity();
  bool _isDefaultView = true;
  String _lastFitSignature = '';

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_onTransformChanged);
    _resetAnimCtrl.addListener(() {
      final anim = _resetAnimation;
      if (anim != null) {
        _transformCtrl.value = anim.value;
      }
    });
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _resetAnimCtrl.dispose();
    super.dispose();
  }

  bool _isMatrixAtDefault(Matrix4 current, Matrix4 target) {
    final sCur = current.getMaxScaleOnAxis();
    final sTar = target.getMaxScaleOnAxis();
    final tCur = current.getTranslation();
    final tTar = target.getTranslation();
    return (sCur - sTar).abs() <= 0.025 &&
        (tCur.x - tTar.x).abs() <= 5.0 &&
        (tCur.y - tTar.y).abs() <= 5.0;
  }

  void _onTransformChanged() {
    final nextDefault = _isMatrixAtDefault(_transformCtrl.value, _fitMatrix);
    if (nextDefault != _isDefaultView && mounted) {
      setState(() => _isDefaultView = nextDefault);
    }
  }

  void _syncFitMatrix({
    required double viewportWidth,
    required double canvasWidth,
    required String geometryKey,
  }) {
    final sig = '$geometryKey|${viewportWidth.round()}|${canvasWidth.round()}';
    if (sig == _lastFitSignature) return;
    _lastFitSignature = sig;

    final fitScale = canvasWidth > viewportWidth
        ? (viewportWidth / canvasWidth).clamp(0.45, 1.0)
        : 1.0;
    final scaledW = canvasWidth * fitScale;
    final tx = math.max(0.0, (viewportWidth - scaledW) / 2);
    final nextFit = Matrix4.identity()
      ..translateByDouble(tx, 0.0, 0.0, 1.0)
      ..scaleByDouble(fitScale, fitScale, 1.0, 1.0);
    final wasDefault = _isDefaultView;
    _fitMatrix = nextFit;

    if (wasDefault) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _transformCtrl.value = _fitMatrix.clone();
      });
    }
  }

  void _resetView() {
    _resetAnimCtrl.stop();
    _resetAnimation = Matrix4Tween(
      begin: _transformCtrl.value.clone(),
      end: _fitMatrix.clone(),
    ).animate(
      CurvedAnimation(parent: _resetAnimCtrl, curve: Curves.easeOutCubic),
    );
    _resetAnimCtrl.forward(from: 0.0);
  }

  bool _matchesQuery(String seatCode, ExamAttendance? occupant) {
    final q = widget.searchQuery.trim().toLowerCase();
    if (q.isEmpty) return false;
    if (seatCode.toLowerCase().contains(q)) return true;
    if (occupant == null) return false;
    return occupant.studentName.toLowerCase().contains(q) ||
        occupant.matricId.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final venue = widget.venue;
    final bySeat = widget.bySeat;
    final selectedSeats = widget.selectedSeats;
    final rows = math.max(1, venue.row);
    final cols = math.max(1, venue.column);
    final aisleOffsets = venue.effectiveAisles;
    final rowWalkways = venue.effectiveRowWalkways.toSet();
    final isLectureHall = venue.type == VenueType.lectureHall;
    final selectedSet = selectedSeats.toSet();

    final singleEmptySelected =
        selectedSeats.length == 1 && !bySeat.containsKey(selectedSeats.first);

    final chairSize = isLectureHall ? 38.0 : 44.0;
    final chairGap = isLectureHall ? 7.0 : 10.0;
    final aisleGap = isLectureHall ? 18.0 : 22.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              const SizedBox(height: Gap.sm),
              const _SeatMapLegend(),
              const SizedBox(height: Gap.md),
              _FrontStageIndicator(isLectureHall: isLectureHall),
              if (singleEmptySelected) ...[
                const SizedBox(height: Gap.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const rowLabelWidth = 22.0;
              final naturalWidth = rowLabelWidth +
                  6 +
                  cols * chairSize +
                  (cols - 1) * chairGap +
                  aisleOffsets.length * aisleGap +
                  Gap.xl * 2;
              final canvasWidth = math.max(constraints.maxWidth, naturalWidth);
              _syncFitMatrix(
                viewportWidth: constraints.maxWidth,
                canvasWidth: canvasWidth,
                geometryKey: '${venue.type.wireValue}:$rows:$cols:${aisleOffsets.join(",")}',
              );

              return Stack(
                children: [
                  Positioned.fill(
                    child: InteractiveViewer(
                      transformationController: _transformCtrl,
                      constrained: false,
                      minScale: 0.45,
                      maxScale: 2.6,
                      boundaryMargin: const EdgeInsets.all(48),
                      child: SizedBox(
                        width: canvasWidth,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(Gap.xl, 6, Gap.xl, 220),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              // Column number indexers
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(width: rowLabelWidth + 6),
                                  for (var c = 0; c < cols; c++) ...[
                                    if (aisleOffsets.contains(c)) SizedBox(width: aisleGap),
                                    if (c > 0 && !aisleOffsets.contains(c))
                                      SizedBox(width: chairGap),
                                    SizedBox(
                                      width: chairSize,
                                      child: Text(
                                        '${c + 1}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.grayTertiary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              for (var r = 0; r < rows; r++) ...[
                                if (rowWalkways.contains(r))
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    child: SizedBox(
                                      width: naturalWidth - Gap.xl * 2,
                                      child: const Divider(color: AppColors.divider, height: 1),
                                    ),
                                  )
                                else if (r > 0)
                                  SizedBox(height: chairGap),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: rowLabelWidth,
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
                                    const SizedBox(width: 6),
                                    for (var c = 0; c < cols; c++) ...[
                                      if (aisleOffsets.contains(c)) SizedBox(width: aisleGap),
                                      if (c > 0 && !aisleOffsets.contains(c))
                                        SizedBox(width: chairGap),
                                      Builder(
                                        builder: (_) {
                                          final code = '${seatRowLabel(r)}${c + 1}';
                                          final occ = bySeat[code];
                                          return _CinemaSeatButton(
                                            seatCode: code,
                                            occupant: occ,
                                            size: chairSize,
                                            isSelected: selectedSet.contains(code),
                                            isSearchMatch: _matchesQuery(code, occ),
                                            onTap: () => widget.onSeatTap(code),
                                          );
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Option A (Smart Reveal) Reset View Floating Button
                  Positioned(
                    top: 10,
                    right: 12,
                    child: IgnorePointer(
                      ignoring: _isDefaultView,
                      child: AnimatedOpacity(
                        opacity: _isDefaultView ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        child: AnimatedScale(
                          scale: _isDefaultView ? 0.88 : 1.0,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          child: Semantics(
                            button: true,
                            label: 'Reset seat map view',
                            child: Material(
                              color: AppColors.white.withValues(alpha: 0.86),
                              shape: const CircleBorder(
                                side: BorderSide(color: AppColors.divider),
                              ),
                              elevation: 2,
                              shadowColor: const Color(0x1A15191E),
                              child: InkWell(
                                key: const ValueKey('seatmap-reset-view-btn'),
                                customBorder: const CircleBorder(),
                                onTap: _resetView,
                                child: const SizedBox(
                                  width: 38,
                                  height: 38,
                                  child: Icon(
                                    Icons.center_focus_strong_rounded,
                                    size: 18,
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
                ],
              );
            },
          ),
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
        children: [
          SizedBox(
            height: 18,
            width: double.infinity,
            child: CustomPaint(painter: _LectureStageArcPainter()),
          ),
          const Text(
            'LECTERN · FRONT STAGE',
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
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.input),
        border: Border.all(color: AppColors.divider),
      ),
      alignment: Alignment.center,
      child: const Text(
        'WHITEBOARD · INVIGILATOR DESK',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
          color: AppColors.gray,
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
  });

  final String seatCode;
  final ExamAttendance? occupant;
  final double size;
  final bool isSelected;
  final bool isSearchMatch;
  final VoidCallback onTap;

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
      ChairVisualState.checkedOut => const Color(0xFF0A7A1E),
      ChairVisualState.empty => AppColors.gray,
    };

    final statusLabel = !isOccupied
        ? 'Empty'
        : isCheckedOut
            ? 'Checked Out'
            : 'Occupied';

    final ringColor = isSearchMatch
        ? AppColors.action
        : (isSelected ? AppColors.blue.withValues(alpha: 0.35) : null);

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Seat $seatCode, $statusLabel',
      child: GestureDetector(
        key: ValueKey('seat-$seatCode'),
        onTap: onTap,
        child: AnimatedScale(
          scale: isSelected ? 1.05 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: Container(
            width: size,
            height: size,
            decoration: ringColor == null
                ? null
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(Radii.card),
                    border: Border.all(color: ringColor, width: 2),
                  ),
            child: Stack(
              alignment: Alignment.center,
              children: [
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
/// and twin side armrests) mirroring SeatTap's TypeScript `seatchart` SVG chairs.
class CinemaChairPainter extends CustomPainter {
  const CinemaChairPainter({required this.state});

  final ChairVisualState state;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 44.0;
    final sy = size.height / 44.0;

    final (backFill, armFill, seatFill, strokeColor) = switch (state) {
      ChairVisualState.empty => (
          const Color(0xFFF5F6F9),
          const Color(0xFFE8EAF0),
          const Color(0xFFECEEF3),
          const Color(0xFFC4C6D0),
        ),
      ChairVisualState.occupied => (
          AppColors.ink,
          const Color(0xFF333942),
          const Color(0xFF232830),
          null,
        ),
      ChairVisualState.selected => (
          AppColors.blue,
          const Color(0xFF388DF7),
          const Color(0xFF0058C7),
          null,
        ),
      ChairVisualState.checkedOut => (
          AppColors.successBg,
          const Color(0xFFB7ECBA),
          const Color(0xFFBCEEC0),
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
