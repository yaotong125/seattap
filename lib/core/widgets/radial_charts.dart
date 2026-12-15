import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'common_widgets.dart';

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
  void didUpdateWidget(covariant IncrementalRadialTween oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value || oldWidget.total != widget.total) {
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

/// Minimal Brex-styled translation of `temp/components/radical_chart-shape.txt`
/// (`ChartRadialShape`) used for **Overall Attendance** on the Attendance and
/// Exam Details screens.
///
/// Renders a subtle circular `PolarGrid` ring (`polarRadius: [86, 74]`) behind a
/// thicker protruding `RadialBar` arc (`innerRadius: 65, outerRadius: 95`), with
/// the bold attendee count and subtitle centered inside, loading incrementally.
class RadialChartShape extends StatelessWidget {
  const RadialChartShape({
    super.key,
    required this.value,
    required this.total,
    required this.label,
    this.size = 210,
    this.barColor = AppColors.ink,
    this.trackColor = AppColors.surfaceMuted,
    this.initialDelay = const Duration(milliseconds: 220),
    this.duration = const Duration(milliseconds: 850),
  });

  final int value;
  final int total;
  final String label;
  final double size;
  final Color barColor;
  final Color trackColor;
  final Duration initialDelay;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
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
                barColor: barColor,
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
                        color: AppColors.black,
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

/// Minimal Brex-styled translation of `temp/components/radical_chart-text.txt`
/// (`ChartRadialText`) used for **Section Attendance** on the Attendance screen.
///
/// Renders a sleek uniform ring (`innerRadius: 80, outerRadius: 90`) with rounded
/// stroke caps (`cornerRadius: 10`) and centered count + caption text, loading incrementally.
class RadialChartText extends StatelessWidget {
  const RadialChartText({
    super.key,
    required this.value,
    required this.total,
    required this.label,
    this.size = 132,
    this.barColor = AppColors.blue,
    this.trackColor = AppColors.surfaceMuted,
    this.initialDelay = const Duration(milliseconds: 280),
    this.duration = const Duration(milliseconds: 780),
  });

  final int value;
  final int total;
  final String label;
  final double size;
  final Color barColor;
  final Color trackColor;
  final Duration initialDelay;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final valueFontSize = (size * 0.21).clamp(20.0, 32.0);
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
                barColor: barColor,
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

/// Brex-styled card wrapping [RadialChartShape] (`ChartRadialShape`) for displaying
/// exam attendance incrementally on `ExamDetailsPage`.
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

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: AppColors.divider),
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
                    tone: checkedIn > 0 ? BadgeTone.success : BadgeTone.neutral,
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
              barColor: AppColors.ink,
              initialDelay: initialDelay,
              duration: duration,
            ),
            const SizedBox(height: Gap.lg),
            const Divider(),
            const SizedBox(height: Gap.md),
            Text(
              subtitle ?? '$checkedIn of $safeTotal seats checked in · $remaining remaining',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }
}
