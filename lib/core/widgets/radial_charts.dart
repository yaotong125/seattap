import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'common_widgets.dart';

/// Traffic-light semantic color mapping for progress charts & indicators
/// strictly using Coral Stay palette tokens:
/// - Red (`AppColors.error` `#C13515`): < 50%
/// - Yellow/Amber (`AppColors.warning` `#E07912`): 50% – 79%
/// - Green (`AppColors.success` `#008A05`): >= 80%
abstract final class TrafficLightProgress {
  static Color colorForRatio(double ratio) {
    final r = ratio.clamp(0.0, 1.0);
    if (r < 0.50) return AppColors.error;
    if (r < 0.80) return AppColors.warning;
    return AppColors.success;
  }

  static BadgeTone badgeToneForRatio(
    double ratio, {
    bool neutralWhenZero = false,
  }) {
    final r = ratio.clamp(0.0, 1.0);
    if (neutralWhenZero && r <= 0) return BadgeTone.neutral;
    if (r < 0.50) return BadgeTone.error;
    if (r < 0.80) return BadgeTone.warning;
    return BadgeTone.success;
  }
}

/// Drives an incremental entrance animation (`0 -> target`) after an optional
/// [initialDelay] (so route transitions can settle first) and smoothly
/// interpolates live updates without resetting back to zero.
class IncrementalRadialTween extends StatefulWidget {
  const IncrementalRadialTween({
    super.key,
    required this.value,
    required this.total,
    required this.builder,
    this.initialDelay = const Duration(milliseconds: 220),
    this.duration = const Duration(milliseconds: 850),
    this.updateDuration = const Duration(milliseconds: 450),
    this.curve = Curves.easeOutCubic,
  });

  final int value;
  final int total;
  final Duration initialDelay;
  final Duration duration;
  final Duration updateDuration;
  final Curve curve;
  final Widget Function(
    BuildContext context,
    double ratio,
    int animatedValue,
    int animatedPercentage,
  ) builder;

  double get targetRatio => total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);

  @override
  State<IncrementalRadialTween> createState() => _IncrementalRadialTweenState();
}

class _IncrementalRadialTweenState extends State<IncrementalRadialTween>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _fromRatio;
  late double _toRatio;
  late int _fromValue;
  late int _toValue;
  late Curve _activeCurve;

  @override
  void initState() {
    super.initState();
    _fromRatio = 0.0;
    _toRatio = widget.targetRatio;
    _fromValue = 0;
    _toValue = widget.value;

    final delayMs = math.max(0, widget.initialDelay.inMilliseconds);
    final sweepMs = math.max(1, widget.duration.inMilliseconds);
    final totalMs = delayMs + sweepMs;
    final delayFraction = delayMs / totalMs;

    _activeCurve = delayMs > 0
        ? Interval(delayFraction, 1.0, curve: widget.curve)
        : widget.curve;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    )..forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && _controller.value < 1.0) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant IncrementalRadialTween oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value || oldWidget.total != widget.total) {
      final disableAnim = MediaQuery.disableAnimationsOf(context);
      if (disableAnim) {
        _fromRatio = widget.targetRatio;
        _toRatio = widget.targetRatio;
        _fromValue = widget.value;
        _toValue = widget.value;
        _controller.value = 1.0;
        return;
      }
      final t = _activeCurve.transform(_controller.value);
      _fromRatio = lerpDouble(_fromRatio, _toRatio, t) ?? _toRatio;
      _fromValue = (_fromValue + (_toValue - _fromValue) * t).round();
      _toRatio = widget.targetRatio;
      _toValue = widget.value;
      _activeCurve = widget.curve;
      _controller
        ..duration = widget.updateDuration
        ..forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _activeCurve.transform(_controller.value);
        final ratio = (lerpDouble(_fromRatio, _toRatio, t) ?? _toRatio).clamp(0.0, 1.0);
        final animatedValue = (_fromValue + (_toValue - _fromValue) * t).round();
        final animatedPercentage = (ratio * 100).round();
        return widget.builder(context, ratio, animatedValue, animatedPercentage);
      },
    );
  }
}

/// Radial progress arc for overall attendance on Attendance and Exam Details.
class RadialChartShape extends StatelessWidget {
  const RadialChartShape({
    super.key,
    required this.value,
    required this.total,
    required this.label,
    this.size = 210,
    this.barColor,
    this.trackColor = AppColors.surfaceMuted,
    this.initialDelay = const Duration(milliseconds: 220),
    this.duration = const Duration(milliseconds: 850),
  });

  final int value;
  final int total;
  final String label;
  final double size;
  final Color? barColor;
  final Color trackColor;
  final Duration initialDelay;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final targetRatio = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);
    final resolvedBarColor = barColor ?? TrafficLightProgress.colorForRatio(targetRatio);
    return Semantics(
      label: '$label: $value of $total',
      child: SizedBox(
        width: size,
        height: size,
        child: IncrementalRadialTween(
          value: value,
          total: total,
          initialDelay: initialDelay,
          duration: duration,
          builder: (context, animatedRatio, animatedValue, _) {
            return CustomPaint(
              painter: _RadialShapePainter(
                ratio: animatedRatio,
                barColor: resolvedBarColor,
                trackColor: trackColor,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$animatedValue',
                      style: t.headlineMedium?.copyWith(
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                        height: 1.05,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      style: t.bodySmall?.copyWith(
                        color: AppColors.gray,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RadialShapePainter extends CustomPainter {
  const _RadialShapePainter({
    required this.ratio,
    required this.barColor,
    required this.trackColor,
  });

  final double ratio;
  final Color barColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // Reference coordinate scale: outer bound = 100 units (outerRadius 95, innerRadius 65,
    // polarRadius [86, 74] -> mean radius 80).
    final scale = (math.min(size.width, size.height) / 2) / 100.0;
    final meanRadius = 80.0 * scale;
    final polarTrackWidth = (86.0 - 74.0) * scale; // 12 units
    final shapeBarWidth = (95.0 - 65.0) * scale; // 30 units

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = polarTrackWidth;

    canvas.drawCircle(center, meanRadius, trackPaint);

    if (ratio <= 0) return;

    final barPaint = Paint()
      ..color = barColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = shapeBarWidth
      ..strokeCap = StrokeCap.butt;

    final sweepAngle = 2 * math.pi * ratio.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: meanRadius),
      -math.pi / 2,
      sweepAngle,
      false,
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadialShapePainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.barColor != barColor ||
      oldDelegate.trackColor != trackColor;
}

/// Compact radial ring for per-section attendance cards.
class RadialChartText extends StatelessWidget {
  const RadialChartText({
    super.key,
    required this.value,
    required this.total,
    required this.label,
    this.size = 132,
    this.barColor,
    this.trackColor = AppColors.surfaceMuted,
    this.initialDelay = const Duration(milliseconds: 280),
    this.duration = const Duration(milliseconds: 780),
  });

  final int value;
  final int total;
  final String label;
  final double size;
  final Color? barColor;
  final Color trackColor;
  final Duration initialDelay;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final valueFontSize = (size * 0.21).clamp(20.0, 32.0);
    final targetRatio = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);
    final resolvedBarColor = barColor ?? TrafficLightProgress.colorForRatio(targetRatio);
    return Semantics(
      label: '$label: $value of $total',
      child: SizedBox(
        width: size,
        height: size,
        child: IncrementalRadialTween(
          value: value,
          total: total,
          initialDelay: initialDelay,
          duration: duration,
          builder: (context, animatedRatio, animatedValue, _) {
            return CustomPaint(
              painter: _RadialTextPainter(
                ratio: animatedRatio,
                barColor: resolvedBarColor,
                trackColor: trackColor,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$animatedValue',
                      style: t.headlineSmall?.copyWith(
                        fontSize: valueFontSize,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                        height: 1.05,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: t.bodySmall?.copyWith(
                        fontSize: 11,
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RadialTextPainter extends CustomPainter {
  const _RadialTextPainter({
    required this.ratio,
    required this.barColor,
    required this.trackColor,
  });

  final double ratio;
  final Color barColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // Reference coordinate scale: outerRadius 90, innerRadius 80 -> mean 85, width 10.
    final scale = (math.min(size.width, size.height) / 2) / 96.0;
    final meanRadius = 85.0 * scale;
    final ringWidth = (90.0 - 80.0) * scale;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth;

    canvas.drawCircle(center, meanRadius, trackPaint);

    if (ratio <= 0) return;

    final barPaint = Paint()
      ..color = barColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth
      ..strokeCap = StrokeCap.round;

    final sweepAngle = 2 * math.pi * ratio.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: meanRadius),
      -math.pi / 2,
      sweepAngle,
      false,
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadialTextPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.barColor != barColor ||
      oldDelegate.trackColor != trackColor;
}

/// Card wrapping [RadialChartShape] for the Exam Details screen.
class ExamAttendanceRadialCard extends StatelessWidget {
  const ExamAttendanceRadialCard({
    super.key,
    required this.checkedIn,
    required this.totalSeats,
    this.subtitle,
    this.initialDelay = const Duration(milliseconds: 220),
    this.duration = const Duration(milliseconds: 850),
  });

  final int checkedIn;
  final int totalSeats;
  final String? subtitle;
  final Duration initialDelay;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final safeTotal = math.max(totalSeats, checkedIn);
    final remaining = (safeTotal - checkedIn).clamp(0, safeTotal);
    final ratio = safeTotal <= 0 ? 0.0 : (checkedIn / safeTotal).clamp(0.0, 1.0);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: AppColors.border),
        boxShadow: Shadows.level1,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SectionLabel('Attendance'),
                IncrementalRadialTween(
                  value: checkedIn,
                  total: safeTotal,
                  initialDelay: initialDelay,
                  duration: duration,
                  builder: (_, _, _, animatedPercentage) => StatusBadge(
                    label: '$animatedPercentage% Checked In',
                    tone: TrafficLightProgress.badgeToneForRatio(
                      ratio,
                      neutralWhenZero: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.lg),
            RadialChartShape(
              value: checkedIn,
              total: safeTotal,
              label: 'Attendees',
              size: 188,
              barColor: TrafficLightProgress.colorForRatio(ratio),
              initialDelay: initialDelay,
              duration: duration,
            ),
            const SizedBox(height: Gap.lg),
            const Divider(),
            const SizedBox(height: Gap.md),
            Text(
              subtitle ?? '$checkedIn / $safeTotal seats · $remaining left',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }
}
