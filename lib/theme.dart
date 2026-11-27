import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'models/category.dart';

/// The look of the app: "Cal Stamp" neobrutalism on warm paper. The rules
/// are in DESIGN.md; every colour, text style, border and shadow is defined
/// here, so a change in this file reaches every screen.
///
/// Colours are named as in DESIGN.md. Never write a hex value in a widget.
class AppColors {
  // ---- Chrome: on every screen -------------------------------------------
  /// The screen background only. Never inside a card.
  static const background = Color(0xFFF2EDE1);

  /// Cards, inputs, chips and bars.
  static const surface = Color(0xFFFFFFFF);

  /// Main text, and the colour of every border and shadow.
  static const onSurface = Color(0xFF0A1230);

  /// The only secondary text colour.
  static const onSurfaceVariant = Color(0xFF545B70);
  static const border = Color(0xFF0A1230);
  static const shadow = Color(0xFF0A1230);

  /// Dashed dividers inside cards.
  static const divider = Color(0xFFE3E1DA);

  // ---- Brand ---------------------------------------------------------------
  /// California Gold: the one main action on a screen. Text on it is
  /// [onPrimary] (navy), never white.
  static const primary = Color(0xFFFDB515);
  static const onPrimary = Color(0xFF0A1230);
  static const primaryPressed = Color(0xFFE09C00);

  /// Deep navy: the highlight card, active tabs, active time chips and an
  /// outing card under the mouse.
  static const secondary = Color(0xFF0A1A40);
  static const onSecondary = Color(0xFFFFFFFF);
  static const onSecondaryMuted = Color(0xFFB9C2DA);
  static const secondaryTrack = Color(0xFF26375F);

  /// Links and small informational icons only.
  static const accent = Color(0xFF3B7EA1);
  static const avatarFill = Color(0xFFE6EAF3);

  // ---- Map -----------------------------------------------------------------
  static const mapLand = Color(0xFFECE8DC);
  static const mapRoad = Color(0xFFFFFFFF);
  static const mapWater = Color(0xFFC7DDF0);

  // ---- Status --------------------------------------------------------------
  static const success = Color(0xFF16994A);
  static const error = Color(0xFFCC2121);

  // ---- Categories: only to tell categories apart --------------------------
  static const catFood = Color(0xFFE4572E);
  static const onCatFood = Color(0xFF0A1230);
  static const catErrands = Color(0xFF336F8E);
  static const onCatErrands = Color(0xFFFFFFFF);
  static const catTrips = Color(0xFF4C9A5B);
  static const onCatTrips = Color(0xFF0A1230);
  static const catStudy = Color(0xFFFDB515);
  static const onCatStudy = Color(0xFF0A1230);
  static const catActive = Color(0xFF7A4FD0);
  static const onCatActive = Color(0xFFFFFFFF);
  static const catSocial = Color(0xFFB8407A);
  static const onCatSocial = Color(0xFFFFFFFF);
  static const catEvents = Color(0xFF2A9D9A);
  static const onCatEvents = Color(0xFF0A1230);
  static const catOther = Color(0xFF9CA3AF);
  static const onCatOther = Color(0xFF0A1230);
}

/// Each category's colour and the text colour that goes on it. Always use
/// them as a pair, so tags and chips can't drift apart.
extension CategoryColors on Category {
  Color get color => switch (this) {
        Category.food => AppColors.catFood,
        Category.errands => AppColors.catErrands,
        Category.trips => AppColors.catTrips,
        Category.study => AppColors.catStudy,
        Category.active => AppColors.catActive,
        Category.social => AppColors.catSocial,
        Category.events => AppColors.catEvents,
        Category.other => AppColors.catOther,
      };

  Color get onColor => switch (this) {
        Category.food => AppColors.onCatFood,
        Category.errands => AppColors.onCatErrands,
        Category.trips => AppColors.onCatTrips,
        Category.study => AppColors.onCatStudy,
        Category.active => AppColors.onCatActive,
        Category.social => AppColors.onCatSocial,
        Category.events => AppColors.onCatEvents,
        Category.other => AppColors.onCatOther,
      };
}

/// The one depth effect: a solid navy shadow, down and to the right, with no
/// blur. Small for chips, inputs and small buttons; medium for cards and
/// primary buttons.
class AppShadows {
  static const sm = [BoxShadow(color: AppColors.shadow, offset: Offset(2, 2))];
  static const md = [BoxShadow(color: AppColors.shadow, offset: Offset(4, 4))];
}

/// Every border is 2 px navy.
const appBorderSide = BorderSide(color: AppColors.border, width: 2);
const appBorder = Border.fromBorderSide(appBorderSide);

/// A white, bordered box with a hard shadow: the base of every card.
BoxDecoration stampDecoration({
  Color color = AppColors.surface,
  double radius = 16,
  List<BoxShadow>? shadow = AppShadows.md,
}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: appBorder,
      boxShadow: shadow,
    );

/// Text styles. Two typefaces: Fraunces (serif) for headings, names and
/// numbers that should carry weight; Inter for everything functional.
///
/// The styles marked "label" are meant for UPPERCASE text: pass the string
/// through [AppText.caps], or use a widget that does (buttons, chips, tags).
class AppText {
  static TextStyle _fraunces(double size, Color color,
          {double? height, double? letterSpacing}) =>
      GoogleFonts.fraunces(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: height ?? 1.3,
        letterSpacing: letterSpacing,
      );

  static TextStyle _inter(double size, FontWeight weight, Color color,
          {double? letterSpacing}) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.3,
        letterSpacing: letterSpacing,
      );

  /// Uppercase, for the label styles.
  static String caps(String text) => text.toUpperCase();

  // ---- Fraunces: headings --------------------------------------------------
  /// "TagAlong" on the sign-in screen.
  static TextStyle display = _fraunces(34, AppColors.secondary,
      height: 1.18, letterSpacing: -0.34);

  /// Screen titles ("What's happening", "Friends") and the outing's name.
  static TextStyle h1 = _fraunces(24, AppColors.onSurface,
      height: 1.18, letterSpacing: -0.24);

  /// A person's name on their profile.
  static TextStyle h2 = _fraunces(22, AppColors.onSurface);

  /// The title beside the back arrow.
  static TextStyle topBar = _fraunces(18, AppColors.onSurface);

  /// The name of an outing on its card.
  static TextStyle cardTitle =
      _fraunces(18, AppColors.onSurface, height: 22 / 18);

  /// Section headings ("Tonight near you"), names in request cards, and
  /// numbers that carry weight ("2 spots left" in the action bar).
  static TextStyle section = _fraunces(17, AppColors.onSurface);

  /// Titles in list rows.
  static TextStyle rowTitle =
      _fraunces(16, AppColors.onSurface, height: 19 / 16);

  /// The numbers on a profile ("9 hosted").
  static TextStyle numeral = _fraunces(20, AppColors.secondary);

  // ---- Inter: functional text ----------------------------------------------
  static TextStyle body = _inter(15, FontWeight.w400, AppColors.onSurface);
  static TextStyle bodyMedium =
      _inter(15, FontWeight.w500, AppColors.onSurface);
  static TextStyle small =
      _inter(14, FontWeight.w400, AppColors.onSurfaceVariant);
  static TextStyle smallStrong =
      _inter(14, FontWeight.w600, AppColors.onSurface);
  static TextStyle meta =
      _inter(13, FontWeight.w500, AppColors.onSurfaceVariant);
  static TextStyle caption =
      _inter(13, FontWeight.w400, AppColors.onSurfaceVariant);

  // ---- Inter: labels (uppercase, spaced out) -------------------------------
  /// Large buttons.
  static TextStyle button =
      _inter(13, FontWeight.w700, AppColors.onPrimary, letterSpacing: 0.78);

  /// Chips, small buttons and segmented tabs.
  static TextStyle chip =
      _inter(12, FontWeight.w700, AppColors.onSurface, letterSpacing: 0.72);

  /// Field labels and kickers ("HI, KAUSHIK").
  static TextStyle label = _inter(10, FontWeight.w700,
      AppColors.onSurfaceVariant,
      letterSpacing: 0.8);

  /// Category tags, card metadata ("2 SPOTS LEFT") and trailing words in
  /// rows ("VIEW").
  static TextStyle tag =
      _inter(10, FontWeight.w700, AppColors.onSurface, letterSpacing: 0.8);

  /// Bottom tab labels.
  static TextStyle nav = _inter(10, FontWeight.w700,
      AppColors.onSurfaceVariant,
      letterSpacing: 0.8);

  /// Text actions in the top bar ("SHARE", "CANCEL").
  static TextStyle link =
      _inter(11, FontWeight.w700, AppColors.secondary, letterSpacing: 0.88);

  /// Invite codes.
  static TextStyle code =
      _inter(30, FontWeight.w700, AppColors.secondary, letterSpacing: 3.6);
}

/// A heading whose last word is set in italic Fraunces: "What's *happening*",
/// "Boba run on *Telegraph*". One-word headings stay as they are.
class Flourish extends StatelessWidget {
  const Flourish(this.text, {super.key, required this.style, this.maxLines});

  final String text;
  final TextStyle style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final trimmed = text.trimRight();
    final cut = trimmed.lastIndexOf(' ');
    if (cut < 0) {
      return Text(trimmed,
          style: style, maxLines: maxLines, overflow: _overflow);
    }
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: trimmed.substring(0, cut + 1)),
          TextSpan(text: trimmed.substring(cut + 1), style: italic(style)),
        ],
      ),
      maxLines: maxLines,
      overflow: _overflow,
    );
  }

  TextOverflow? get _overflow =>
      maxLines == null ? null : TextOverflow.ellipsis;

  /// The italic, regular-weight Fraunces that goes with [style].
  static TextStyle italic(TextStyle style) => GoogleFonts.fraunces(
        textStyle: style,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w400,
      );
}

/// Pages appear at once, with no zoom or slide. Used when the website is
/// wide, where the side menu stays put and only the page beside it changes.
class _InstantPages extends PageTransitionsBuilder {
  const _InstantPages();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      child;
}

/// [wide] is the website in a laptop-sized window (lib/widgets/wide.dart).
ThemeData buildTheme({bool wide = false}) {
  final base = ThemeData(
    useMaterial3: true,
    pageTransitionsTheme: wide
        ? PageTransitionsTheme(builders: {
            for (final platform in TargetPlatform.values)
              platform: const _InstantPages(),
          })
        : null,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.secondary,
      primary: AppColors.secondary,
      secondary: AppColors.primary,
      surface: AppColors.surface,
      error: AppColors.error,
    ),
    scaffoldBackgroundColor: AppColors.background,
  );
  const sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    side: appBorderSide,
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: AppColors.onSurface,
      displayColor: AppColors.onSurface,
    ),
    dividerColor: AppColors.divider,
    // No blur and no soft elevation anywhere: depth is the hard shadow.
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.secondary,
      contentTextStyle: AppText.smallStrong.copyWith(
        color: AppColors.onSecondary,
        fontWeight: FontWeight.w500,
      ),
      behavior: SnackBarBehavior.floating,
      // On a laptop a message is a compact box, not a bar across the window.
      width: wide ? 440 : null,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: appBorderSide,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.background,
      showDragHandle: true,
      dragHandleColor: AppColors.onSurface,
      elevation: 0,
      shape: sheetShape,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.background,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: appBorderSide,
      ),
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: AppColors.surface,
      elevation: 0,
    ),
    timePickerTheme: const TimePickerThemeData(
      backgroundColor: AppColors.surface,
      elevation: 0,
    ),
  );
}
