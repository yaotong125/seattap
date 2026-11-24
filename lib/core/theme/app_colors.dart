import 'package:material_ui/material_ui.dart';

/// Brex-inspired palette (see References/brex.DESIGN.md §2).
/// Orange is reserved for primary calls-to-action only.
abstract final class AppColors {
  static const ink = Color(0xFF15191E);
  static const black = Color(0xFF000000);
  static const action = Color(0xFFFF5900);
  static const actionPressed = Color(0xFFCC4400);
  static const blue = Color(0xFF006EF5);
  static const error = Color(0xFFFF3D00);
  static const success = Color(0xFF0D9926);

  static const gray = Color(0xFF60646C);
  static const grayTertiary = Color(0xFF8B8D98);
  static const border = Color(0xFFB9BBC6);
  static const divider = Color(0xFFE4E5EA);

  static const white = Color(0xFFFFFFFF);
  static const offWhite = Color(0xFFFCFCFD);
  static const surfaceMuted = Color(0xFFF3F3F7);

  static const successBg = Color(0xFFD1F4D2);
  static const infoBg = Color(0xFFD5E8FB);
  static const errorBg = Color(0x1FFF3D00);
}
