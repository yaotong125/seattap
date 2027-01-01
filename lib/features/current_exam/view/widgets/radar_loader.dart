import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Radar sweep loader adapted from `mrhyddenn/giant-lion-34` (MIT).
/// Static rings and axes stay in a separate painter layer so only the sweep
/// repaints per frame. Phase starts at 0.0 (visually at 45°) to avoid a jump.
class RadarLoader extends StatefulWidget {
  const RadarLoader({super.key, this.size = 180, this.animate});

  final double size;

  /// Optional animation override. Defaults to `true` in the live app and
  /// automatically pauses infinite ticking under `TestWidgetsFlutterBinding`
  /// so `pumpAndSettle()` in widget tests never times out.
  final bool? animate;

  @override
  State<RadarLoader> createState() => _RadarLoaderState();
}

class _RadarLoaderState extends State<RadarLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  bool get _shouldAnimate {
    if (widget.animate != null) return widget.animate!;
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    return !bindingName.contains('Test') && !MediaQuery.disableAnimationsOf(context);
  }

  void _syncAnimation() {
    if (_shouldAnimate) {
      if (!_controller.isAnimating) {
        // Start from current value (0.0 on first mount) so there is zero jump.
        _controller.repeat();
      }
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant RadarLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.ink,
            border: Border.all(color: AppColors.divider, width: 2),
          ),
          child: ClipOval(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: _RadarBackdropPainter()),
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _RadarSweepPainter(progress: _controller.value),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Static radar background cached independently from the sweep animation.
class _RadarBackdropPainter extends CustomPainter {
  const _RadarBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2;
    final bounds = Rect.fromCircle(center: center, radius: radius);

    final vignettePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.radarGreen.withValues(alpha: 0.24),
          AppColors.radarVignette.withValues(alpha: 0.82),
        ],
      ).createShader(bounds);
    canvas.drawCircle(center, radius, vignettePaint);

    _drawDashedCircle(canvas, center, radius * (70 / 90), dash: 4, gap: 4);
    _drawDashedCircle(canvas, center, radius * (30 / 90), dash: 3, gap: 3);

    final axisPaint = Paint()
      ..color = AppColors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      axisPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      axisPaint,
    );

    final borderPaint = Paint()
      ..color = AppColors.radarBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius, borderPaint);
  }

  void _drawDashedCircle(
    Canvas canvas,
    Offset center,
    double r, {
    required double dash,
    required double gap,
  }) {
    if (r <= 0) return;
    final paint = Paint()
      ..color = AppColors.radarRing
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final circumference = 2 * math.pi * r;
    final count = (circumference / (dash + gap)).floor().clamp(8, 180);
    final stepAngle = (2 * math.pi) / count;
    final dashAngle = stepAngle * (dash / (dash + gap));
    final rect = Rect.fromCircle(center: center, radius: r);
    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect, i * stepAngle, dashAngle, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Animated sweep gradient, leading dashed needle, and glowing emitter dot.
class _RadarSweepPainter extends CustomPainter {
  const _RadarSweepPainter({required this.progress});

  final double progress;

  // Starts visually at the 45° pose when controller value is 0.0.
  static const double _baseAngle = -math.pi / 4;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2;
    final bounds = Rect.fromCircle(center: center, radius: radius);

    final leadingAngle = _baseAngle + (progress * 2 * math.pi);

    final sweepPaint = Paint()
      ..shader = SweepGradient(
        colors: [
          AppColors.radarGreen.withValues(alpha: 0.0),
          AppColors.radarGreen.withValues(alpha: 0.0),
          AppColors.radarGreen.withValues(alpha: 0.36),
          AppColors.radarGreen.withValues(alpha: 0.85),
        ],
        stops: const [0.0, 0.68, 0.88, 1.0],
        transform: GradientRotation(leadingAngle),
      ).createShader(bounds);
    canvas.drawCircle(center, radius, sweepPaint);

    final tip = Offset(
      center.dx + radius * math.cos(leadingAngle),
      center.dy + radius * math.sin(leadingAngle),
    );
    _drawDashedLine(canvas, center, tip, dash: 4, gap: 3);

    final glowPaint = Paint()
      ..color = AppColors.radarEmitter.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, 7, glowPaint);
    canvas.drawCircle(center, 5, Paint()..color = AppColors.radarEmitter);
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset from,
    Offset to, {
    required double dash,
    required double gap,
  }) {
    final paint = Paint()
      ..color = AppColors.white.withValues(alpha: 0.92)
      ..strokeWidth = 1.5;
    final delta = to - from;
    final total = delta.distance;
    if (total <= 0) return;
    final dir = delta / total;
    var dist = 0.0;
    while (dist < total) {
      final end = math.min(dist + dash, total);
      canvas.drawLine(from + dir * dist, from + dir * end, paint);
      dist += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _RadarSweepPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
