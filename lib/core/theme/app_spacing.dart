import 'package:material_ui/material_ui.dart';

/// 8px-based minimal spacing scale.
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

/// Consistent border radius tokens applied across all screens.
abstract final class Radii {
  static const input = 8.0;
  static const button = 8.0;
  static const card = 10.0;
  static const dialog = 12.0;
  static const sheet = 16.0;
}

abstract final class Shadows {
  static const level1 = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2)),
  ];
}
