import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_spacing.dart';

abstract final class AppTheme {
  static ThemeData light() {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.light);
    final text = GoogleFonts.interTextTheme(base.textTheme).copyWith(
      headlineMedium: GoogleFonts.inter(
          fontSize: 28, fontWeight: FontWeight.w500, height: 1.2, color: AppColors.black),
      headlineSmall: GoogleFonts.inter(
          fontSize: 24, fontWeight: FontWeight.w500, height: 1.2, color: AppColors.black),
      titleLarge: GoogleFonts.inter(
          fontSize: 20, fontWeight: FontWeight.w500, height: 1.25, color: AppColors.ink),
      titleMedium: GoogleFonts.inter(
          fontSize: 16, fontWeight: FontWeight.w500, height: 1.45, color: AppColors.ink),
      bodyLarge: GoogleFonts.inter(fontSize: 16, height: 1.5, color: AppColors.ink),
      bodyMedium: GoogleFonts.inter(fontSize: 14, height: 1.5, color: AppColors.ink),
      bodySmall: GoogleFonts.inter(fontSize: 12, height: 1.5, color: AppColors.gray),
      labelLarge: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w500),
      labelMedium: GoogleFonts.inter(
          fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.gray),
    );

    const scheme = ColorScheme.light(
      primary: AppColors.blue,
      onPrimary: AppColors.white,
      secondary: AppColors.ink,
      onSecondary: AppColors.white,
      error: AppColors.error,
      onError: AppColors.white,
      surface: AppColors.white,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.gray,
      outline: AppColors.border,
      outlineVariant: AppColors.divider,
      surfaceContainerHighest: AppColors.surfaceMuted,
    );

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: c, width: w),
        );

    final buttonShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button));
    const buttonSize = Size.fromHeight(48);

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.white,
      textTheme: text,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleMedium,
        shape: const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.action,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.border.withValues(alpha: 0.5),
          disabledForegroundColor: AppColors.grayTertiary,
          minimumSize: buttonSize,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: buttonShape,
          textStyle: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w500),
        ).copyWith(
          overlayColor: const WidgetStatePropertyAll(Color(0x1F000000)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: buttonSize,
          shape: buttonShape,
          side: const BorderSide(color: AppColors.border),
          textStyle: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.blue,
          minimumSize: const Size(48, 44),
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: GoogleFonts.inter(fontSize: 14, color: AppColors.grayTertiary),
        labelStyle: GoogleFonts.inter(fontSize: 14, color: AppColors.gray),
        floatingLabelBehavior: FloatingLabelBehavior.never,
        border: border(AppColors.border),
        enabledBorder: border(AppColors.border),
        focusedBorder: border(AppColors.blue, 2),
        errorBorder: border(AppColors.error),
        focusedErrorBorder: border(AppColors.error, 2),
        disabledBorder: border(AppColors.divider),
        errorStyle: GoogleFonts.inter(fontSize: 12, color: AppColors.error),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.divider, space: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.action.withValues(alpha: 0.12),
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? AppColors.action : AppColors.gray)),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => GoogleFonts.inter(
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
              color: s.contains(WidgetState.selected) ? AppColors.ink : AppColors.gray,
            )),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.dialog),
          side: const BorderSide(color: AppColors.divider),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.gray),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: AppColors.ink,
        contentTextStyle: GoogleFonts.inter(fontSize: 14, color: AppColors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.ink),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.ink,
        textColor: AppColors.ink,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: Gap.xl),
        minVerticalPadding: Gap.md,
      ),
    );
  }
}
