import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// Animated Uiverse Radar Loader (`mrhyddenn/giant-lion-34`, MIT License)
/// rendered on the 3 mode-specific `Scan NFC` screens.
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
    return !bindingName.contains('Test');
  }

  @override
  void initState() {
    super.initState();
    if (_shouldAnimate) {
      _controller.repeat();
    } else {
      _controller.value = 0.125; // 45° static pose matching prototype preview
    }
  }

  @override
  void didUpdateWidget(covariant RadarLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldAnimate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!_shouldAnimate && _controller.isAnimating) {
      _controller.stop();
    }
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
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return CustomPaint(
                painter: _RadarPainter(progress: _controller.value),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter({required this.progress});

  final double progress;

  static const _seagreen = Color(0xFF2E8B57);
  static const _emitterGreen = Color(0xFF3FD07D);
  static const _ringColor = Color(0xFF4A5058);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2;
    final bounds = Rect.fromCircle(center: center, radius: radius);

    canvas.save();
    canvas.clipPath(Path()..addOval(bounds));

    // 1. Subtle dark radial vignette
    final vignettePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          _seagreen.withValues(alpha: 0.24),
          const Color(0xFF0A0D10).withValues(alpha: 0.82),
        ],
      ).createShader(bounds);
    canvas.drawCircle(center, radius, vignettePaint);

    // 2. Dashed outer & inner radar rings
    _drawDashedCircle(canvas, center, radius * (70 / 90), dash: 4, gap: 4);
    _drawDashedCircle(canvas, center, radius * (30 / 90), dash: 3, gap: 3);

    // 3. Crosshair axes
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

    // 4. Rotating seagreen angular sweep
    final leadingAngle = -math.pi / 2 + (progress * 2 * math.pi);
    final sweepPaint = Paint()
      ..shader = SweepGradient(
        colors: [
          _seagreen.withValues(alpha: 0.0),
          _seagreen.withValues(alpha: 0.0),
          _seagreen.withValues(alpha: 0.36),
          _seagreen.withValues(alpha: 0.85),
        ],
        stops: const [0.0, 0.68, 0.88, 1.0],
        transform: GradientRotation(leadingAngle),
      ).createShader(bounds);
    canvas.drawCircle(center, radius, sweepPaint);

    // 5. Dashed white radar sweep needle along the leading edge
    final tip = Offset(
      center.dx + radius * math.cos(leadingAngle),
      center.dy + radius * math.sin(leadingAngle),
    );
    _drawDashedLine(canvas, center, tip, dash: 4, gap: 3);

    canvas.restore();

    // 6. Outer border stroke
    final borderPaint = Paint()
      ..color = const Color(0xFF333333)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius, borderPaint);

    // 7. Glowing center emitter dot
    final glowPaint = Paint()
      ..color = _emitterGreen.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, 7, glowPaint);
    canvas.drawCircle(center, 5, Paint()..color = _emitterGreen);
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
      ..color = _ringColor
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
  bool shouldRepaint(covariant _RadarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
