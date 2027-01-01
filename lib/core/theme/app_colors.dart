import 'package:material_ui/material_ui.dart';

/// App color palette. `action` (coral) is reserved for primary CTAs,
/// active navigation indicators, unread badges, and seat search highlights.
abstract final class AppColors {
  static const ink = Color(0xFF222222); // Hof Dark — primary text
  static const black = Color(0xFF000000); // Reserved for dark media viewer backdrop only
  static const action = Color(0xFFFF5A5F); // Rausch Coral — primary CTA
  static const actionPressed = Color(0xFFE04E52); // Primary hover/pressed
  static const blue = Color(0xFF00A699); // Kazan Teal — secondary accent
  static const secondary = blue;
  static const error = Color(0xFFC13515);
  static const success = Color(0xFF008A05);
  static const warning = Color(0xFFE07912);

  static const gray = Color(0xFF717171); // Text Secondary
  static const grayTertiary = Color(0xFF767676); // Foggy Gray — neutral
  static const border = Color(0xFFDDDDDD); // Babu Light Gray
  static const divider = Color(0xFFDDDDDD);

  static const white = Color(0xFFFFFFFF);
  static const canvas = Color(0xFFFFFFFF); // Clean, open primary page background
  static const offWhite = Color(0xFFF7F7F7); // Surface
  static const surfaceMuted = Color(0xFFF7F7F7); // Surface

  static const successBg = Color(0xFFE6F4E7);
  static const infoBg = Color(0xFFE6F6F5); // Soft Kazan Teal tint
  static const warningBg = Color(0xFFFDF1E5);
  static const errorBg = Color(0xFFFDECE8);

  // Warm-neutral cinema-chair seat map tokens
  static const seatEmptyBack = Color(0xFFF7F7F7);
  static const seatEmptyArm = Color(0xFFECECEC);
  static const seatEmptySeat = Color(0xFFF0F0F0);
  static const seatEmptyStroke = Color(0xFFDDDDDD);
  static const seatOccupiedArm = Color(0xFF3A3A3A);
  static const seatOccupiedSeat = Color(0xFF2E2E2E);
  static const seatSelectedArm = Color(0xFF26B8AC);
  static const seatSelectedSeat = Color(0xFF008B80);
  static const seatCheckedOutArm = Color(0xFFC8E9CA);
  static const seatCheckedOutSeat = Color(0xFFD2EED4);
  static const seatCheckedOutLabel = Color(0xFF006B04);

  // Radar loader tokens
  static const radarGreen = Color(0xFF2E8B57);
  static const radarEmitter = Color(0xFF3FD07D);
  static const radarRing = Color(0xFF4A5058);
  static const radarVignette = Color(0xFF0A0D10);
  static const radarBorder = Color(0xFF333333);
}
