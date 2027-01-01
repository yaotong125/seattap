import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Bespoke SeatTap logo mark: minimal seat silhouette paired with NFC tap waves
/// on an ink tile.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'SeatTap logo',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(size * 0.24),
        ),
        child: CustomPaint(
          painter: const _SeatTapEmblemPainter(),
          size: Size.square(size),
        ),
      ),
    );
  }
}

class _SeatTapEmblemPainter extends CustomPainter {
  const _SeatTapEmblemPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 56.0;
    final whiteFill = Paint()..color = AppColors.white;

    // Seat backrest (shifted slightly left-down to balance NFC wave arcs)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(13 * s, 19 * s, 21 * s, 16 * s),
        Radius.circular(5 * s),
      ),
      whiteFill,
    );

    // Side armrests
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(8.5 * s, 27.5 * s, 3.5 * s, 11.5 * s),
        Radius.circular(1.8 * s),
      ),
      whiteFill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(35 * s, 27.5 * s, 3.5 * s, 11.5 * s),
        Radius.circular(1.8 * s),
      ),
      whiteFill,
    );

    // Seat cushion
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(13 * s, 36.5 * s, 21 * s, 5.5 * s),
        Radius.circular(2.8 * s),
      ),
      whiteFill,
    );

    // Warm vermilion NFC tap wave arcs (top-right)
    final wavePaint = Paint()
      ..color = AppColors.action
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6 * s
      ..strokeCap = StrokeCap.round;

    final origin = Offset(34.5 * s, 19.5 * s);
    canvas.drawArc(
      Rect.fromCircle(center: origin, radius: 6.2 * s),
      -math.pi * 0.48,
      math.pi * 0.46,
      false,
      wavePaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: origin, radius: 11.0 * s),
      -math.pi * 0.48,
      math.pi * 0.46,
      false,
      wavePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
