import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Colors from the Figma variables ("Cal remix").
/// Change a value here and every screen follows, the same as in Figma.
class AppColors {
  static const navy = Color(0xFF0B1F3A); // brand/navy, text/primary
  static const gold = Color(0xFFFDB515); // brand/gold
  static const blue = Color(0xFF3B7EA1); // brand/blue
  static const goldTint = Color(0xFFDCEBF3); // brand/gold-tint
  static const navyTint = Color(0xFFDCEBF3); // brand/navy-tint
  static const textPrimary = Color(0xFF0B1F3A); // text/primary
  static const textMuted = Color(0xFF5E6B7D); // text/muted
  static const onBrand = Color(0xFFFFFFFF); // text/on-brand
  static const surface = Color(0xFFFFFAEB); // bg/surface
  static const page = Color(0xFFFAF9F6); // bg/page
  static const border = Color(0xFFEADFC4); // border/default
  static const iconMuted = Color(0xFF6B7280); // stroke of the grey icons
  static const danger = Color(0xFFCC2121); // status/danger
  static const mapLand = Color(0xFFE7ECE4); // map/land
  static const mapWater = Color(0xFFC7DDF0); // map/water
}

/// Text styles used in the Figma frames (Inter, line height 1.3).
class AppText {
  static TextStyle _inter(double size, FontWeight weight, Color color,
          {double? letterSpacing}) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.3,
        letterSpacing: letterSpacing,
      );

  static TextStyle display = _inter(34, FontWeight.w700, AppColors.navy);
  static TextStyle h1 = _inter(24, FontWeight.w700, AppColors.textPrimary);
  static TextStyle h2 = _inter(22, FontWeight.w700, AppColors.textPrimary);
  static TextStyle topBar = _inter(18, FontWeight.w600, AppColors.textPrimary);
  static TextStyle cardTitle =
      _inter(17, FontWeight.w600, AppColors.textPrimary);
  static TextStyle button = _inter(16, FontWeight.w600, AppColors.navy);
  static TextStyle section = _inter(15, FontWeight.w600, AppColors.textPrimary);
  static TextStyle body = _inter(15, FontWeight.w400, AppColors.textPrimary);
  static TextStyle link = _inter(15, FontWeight.w500, AppColors.navy);
  static TextStyle chip = _inter(14, FontWeight.w500, AppColors.textPrimary);
  static TextStyle small = _inter(14, FontWeight.w400, AppColors.textMuted);
  static TextStyle smallStrong =
      _inter(14, FontWeight.w600, AppColors.textPrimary);
  static TextStyle meta = _inter(13, FontWeight.w500, AppColors.textMuted);
  static TextStyle caption = _inter(13, FontWeight.w400, AppColors.textMuted);
  static TextStyle label = _inter(13, FontWeight.w600, AppColors.textMuted);
  static TextStyle tag = _inter(12, FontWeight.w600, AppColors.navy);
  static TextStyle nav = _inter(11, FontWeight.w500, AppColors.textMuted);
  static TextStyle code =
      _inter(28, FontWeight.w700, AppColors.navy, letterSpacing: 3.36);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.navy,
      primary: AppColors.navy,
      secondary: AppColors.gold,
      surface: AppColors.surface,
      error: AppColors.danger,
    ),
    scaffoldBackgroundColor: AppColors.page,
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    ),
    dividerColor: AppColors.border,
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.navy,
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.page,
      showDragHandle: true,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: AppColors.page),
  );
}
