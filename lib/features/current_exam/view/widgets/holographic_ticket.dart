import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../model/scan_outcome_data.dart';
import '../../model/sprint2_models.dart';

/// Scalloped & side-notched Uiverse Holographic Seat Ticket
/// (`dexter-st/slippery-bird-76`, MIT License) rendered on `Ticket Info`.
class HolographicTicket extends StatelessWidget {
  const HolographicTicket({super.key, required this.ticket});

  final TicketInfoArgs ticket;

  static const double _width = 264;
  static const double _height = 420;
  static const double _cutoutY = 92;

  static final _dateFormat = DateFormat('MMM d, yyyy');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dateLine =
        '${_dateFormat.format(ticket.startTime)} · ${Fmt.timeRange(ticket.startTime, ticket.endTime)}';

    return Semantics(
      label: 'Seat Pass for ${ticket.studentName}, Seat ${ticket.seatCode}',
      child: SizedBox(
        width: _width,
        height: _height,
        child: CustomPaint(
          painter: const _TicketShadowAndBorderPainter(),
          child: ClipPath(
            clipper: const _ScallopedTicketClipper(cutoutY: _cutoutY),
            child: Stack(
              children: [
                // 1. Multi-layer holographic foil surface
                const Positioned.fill(child: _HolographicFoilBackground()),

                // 2. Top header ("TICKET" + scissors + dashed tear perforation)
                Positioned(
                  left: 12,
                  right: 12,
                  top: 24,
                  child: Text(
                    'TICKET',
                    textAlign: TextAlign.center,
                    style: t.headlineMedium?.copyWith(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4,
                      color: AppColors.ink.withValues(alpha: 0.86),
                    ),
                  ),
                ),
                Positioned(
                  right: 18,
                  top: _cutoutY - 22,
                  child: Text(
                    '\u2701',
                    style: TextStyle(
                      fontSize: 16,
                      color: AppColors.ink.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                const Positioned(
                  left: 18,
                  right: 18,
                  top: _cutoutY - 1,
                  height: 2,
                  child: CustomPaint(painter: _TearLinePainter()),
                ),

                // 3. Frosted glass student & exam details card
                Positioned(
                  left: 18,
                  right: 18,
                  top: _cutoutY + 18,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.white.withValues(alpha: 0.82),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'SEAT PASS · ${ticket.courseCode}'
                          '${ticket.section.isEmpty ? '' : ' · ${formatSectionLabel(ticket.section).toUpperCase()}'}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: AppColors.ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          ticket.studentName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.black,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Matric ID: ${ticket.matricId}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          dateLine,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.gray,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ticket.venueDisplay,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.gray,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),

                // 4. Assigned Seat Number + Barcode
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 92,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      const Text(
                        'Seat',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w400,
                          color: AppColors.black,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ticket.seatCode,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: AppColors.black,
                        ),
                      ),
                    ],
                  ),
                ),
                const Positioned(
                  left: 55,
                  right: 55,
                  bottom: 34,
                  height: 42,
                  child: CustomPaint(painter: _BarcodePainter()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HolographicFoilBackground extends StatelessWidget {
  const _HolographicFoilBackground();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: SweepGradient(
              colors: [
                Color(0xFFD9DEE8),
                Color(0xFFFF85FC),
                Color(0xFF40FAF7),
                Color(0xFFE8E8ED),
                Color(0xFF52A8FF),
                Color(0xFFF2F5C7),
                Color(0xFF59ADFF),
                Color(0xFFFF8CFA),
                Color(0xFFD9DEE8),
              ],
              stops: [0.0, 0.12, 0.25, 0.37, 0.50, 0.63, 0.75, 0.87, 1.0],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFFFFF5B3).withValues(alpha: 0.42),
                AppColors.white.withValues(alpha: 0.48),
                const Color(0xFFEBF5FF).withValues(alpha: 0.38),
                const Color(0xFF262E40).withValues(alpha: 0.12),
              ],
              stops: const [0.0, 0.45, 0.85, 1.0],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: const Alignment(-0.9, -0.6),
              end: const Alignment(0.9, 0.6),
              colors: [
                AppColors.white.withValues(alpha: 0.0),
                AppColors.white.withValues(alpha: 0.0),
                AppColors.white.withValues(alpha: 0.52),
                AppColors.white.withValues(alpha: 0.0),
                AppColors.white.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 0.42, 0.50, 0.58, 1.0],
            ),
          ),
        ),
      ],
    );
  }
}

Path _buildTicketPath(Size size, double cutoutY) {
  const r = 5.0;
  const step = 20.0;
  const sideR = 10.0;
  final w = size.width;
  final h = size.height;

  final path = Path()..moveTo(0, 0);

  // Top scalloped edge
  for (var x = 14.0; x <= w - 24.0; x += step) {
    path.lineTo(x, 0);
    path.arcToPoint(
      Offset(x + r * 2, 0),
      radius: const Radius.circular(r),
      clockwise: false,
    );
  }
  path.lineTo(w, 0);

  // Right edge semicircular notch
  path.lineTo(w, cutoutY - sideR);
  path.arcToPoint(
    Offset(w, cutoutY + sideR),
    radius: const Radius.circular(sideR),
    clockwise: false,
  );
  path.lineTo(w, h);

  // Bottom scalloped edge
  for (var x = w - 14.0; x >= 24.0; x -= step) {
    path.lineTo(x, h);
    path.arcToPoint(
      Offset(x - r * 2, h),
      radius: const Radius.circular(r),
      clockwise: false,
    );
  }
  path.lineTo(0, h);

  // Left edge semicircular notch
  path.lineTo(0, cutoutY + sideR);
  path.arcToPoint(
    Offset(0, cutoutY - sideR),
    radius: const Radius.circular(sideR),
    clockwise: false,
  );
  path.close();
  return path;
}

class _ScallopedTicketClipper extends CustomClipper<Path> {
  const _ScallopedTicketClipper({required this.cutoutY});
  final double cutoutY;

  @override
  Path getClip(Size size) => _buildTicketPath(size, cutoutY);

  @override
  bool shouldReclip(covariant _ScallopedTicketClipper oldClipper) =>
      oldClipper.cutoutY != cutoutY;
}

class _TicketShadowAndBorderPainter extends CustomPainter {
  const _TicketShadowAndBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildTicketPath(size, 92);
    canvas.drawShadow(path, const Color(0x40000000), 16, true);
    final stroke = Paint()
      ..color = AppColors.border.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TearLinePainter extends CustomPainter {
  const _TearLinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.35)
      ..strokeWidth = 1.5;
    var x = 0.0;
    while (x < size.width) {
      final end = math.min(x + 6.0, size.width);
      canvas.drawLine(Offset(x, size.height / 2), Offset(end, size.height / 2), paint);
      x += 11.0;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter();

  static const List<int> _offsets = [
    0, 5, 7, 11, 15, 16, 22, 27, 30, 35, 36, 39, 43, 47, 50, 55, 59, 60, 64, 69, 70, 74,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.black;
    final scaleX = size.width / 154.0;
    final barW = 3.0 * scaleX;
    for (final offset in _offsets) {
      final x = (offset * 2.0) * scaleX;
      canvas.drawRect(Rect.fromLTWH(x, 0, barW, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
