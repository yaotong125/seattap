import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// SeatTap logo mark: an ink tile with a seat glyph.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(size * 0.22),
      ),
      child: Icon(Icons.event_seat_rounded, color: AppColors.white, size: size * 0.52),
    );
  }
}
