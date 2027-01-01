import 'package:material_ui/material_ui.dart';

/// 8px spacing scale.
abstract final class Gap {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;

  /// Horizontal page padding on mobile.
  static const page = EdgeInsets.symmetric(horizontal: xl);
}

/// Coral Stay border radius tokens applied across all screens.
abstract final class Radii {
  static const tag = 4.0;
  static const input = 8.0;
  static const button = 8.0;
  static const card = 12.0;
  static const dialog = 12.0;
  static const sheet = 16.0;
  static const pill = 9999.0;
}

/// Subtle, warm Coral Stay 3-level elevation tokens.
abstract final class Shadows {
  static const level1 = [
    BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0D000000), blurRadius: 12, offset: Offset(0, 4)),
  ];

  static const level2 = [
    BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 8)),
  ];

  static const level3 = [
    BoxShadow(color: Color(0x1F000000), blurRadius: 20, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x29000000), blurRadius: 40, offset: Offset(0, 16)),
  ];
}

/// Shared motion tokens that automatically respect system reduced-motion settings.
abstract final class AppMotion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 300);

  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}
