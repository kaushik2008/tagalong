import 'package:flutter/widgets.dart';

import '../theme.dart';

/// One icon at the size it is used in the design.
class AppIconData {
  const AppIconData(this.icon, this.size);

  final IconData icon;
  final double size;
}

/// The app's icons, from the Phosphor set (DESIGN.md): the regular weight
/// when idle, the filled one for the active tab, bold for a few small marks.
///
/// The icons are fonts in assets/fonts. (The phosphor_flutter package named
/// in DESIGN.md doesn't compile on this version of Flutter, so the same
/// fonts are used directly.) To add an icon, look up its name at
/// https://phosphoricons.com, find its code in the table at
/// https://github.com/phosphor-icons/flutter (lib/src/phosphor_icons_regular.dart)
/// and add a line below.
abstract final class AppIcons {
  static const _regular = 'PhosphorRegular';
  static const _fill = 'PhosphorFill';
  static const _bold = 'PhosphorBold';

  // The same code is the same icon in every weight.
  static const _pin = IconData(0xe316, fontFamily: _regular); // map-pin
  static const _house = 0xe2c2;
  static const _users = 0xe4d6;
  static const _userPlus = 0xe4d0;
  static const _user = 0xe4c2;

  static const pin14 = AppIconData(_pin, 15);
  static const pin18 = AppIconData(_pin, 18);
  static const pin20 = AppIconData(_pin, 20);
  static const pin22 = AppIconData(_pin, 22);
  static const map =
      AppIconData(IconData(0xe31a, fontFamily: _regular), 22); // map-trifold
  static const bell = AppIconData(IconData(0xe0ce, fontFamily: _regular), 22);
  static const bellActive =
      AppIconData(IconData(0xe0ce, fontFamily: _fill), 22);
  static const gear = AppIconData(IconData(0xe270, fontFamily: _regular), 22);
  static const gearActive =
      AppIconData(IconData(0xe270, fontFamily: _fill), 22);

  // Bottom tabs: outlined when idle, filled when active.
  static const home = AppIconData(IconData(_house, fontFamily: _regular), 22);
  static const homeActive =
      AppIconData(IconData(_house, fontFamily: _fill), 22);
  static const users22 =
      AppIconData(IconData(_users, fontFamily: _regular), 22);
  static const usersActive =
      AppIconData(IconData(_users, fontFamily: _fill), 22);
  static const userPlus =
      AppIconData(IconData(_userPlus, fontFamily: _regular), 22);
  static const userPlusActive =
      AppIconData(IconData(_userPlus, fontFamily: _fill), 22);
  static const user = AppIconData(IconData(_user, fontFamily: _regular), 22);
  static const userActive =
      AppIconData(IconData(_user, fontFamily: _fill), 22);
  static const plus = AppIconData(IconData(0xe3d4, fontFamily: _bold), 24);

  static const chevronLeft = AppIconData(
      IconData(0xe138, fontFamily: _bold, matchTextDirection: true),
      20); // caret-left
  static const chevronRight = AppIconData(
      IconData(0xe13a, fontFamily: _bold, matchTextDirection: true),
      20); // caret-right
  static const chevronDown =
      AppIconData(IconData(0xe136, fontFamily: _bold), 20); // caret-down
  static const users18 =
      AppIconData(IconData(_users, fontFamily: _regular), 18);
  static const clock = AppIconData(IconData(0xe19a, fontFamily: _regular), 18);
  static const dollar =
      AppIconData(IconData(0xe550, fontFamily: _regular), 18); // currency-dollar
  static const check = AppIconData(IconData(0xe182, fontFamily: _bold), 14);
  static const approve =
      AppIconData(IconData(0xe606, fontFamily: _regular), 18); // seal-check
  static const repeat = AppIconData(IconData(0xe3f6, fontFamily: _regular), 16);
  static const search = AppIconData(
      IconData(0xe30c, fontFamily: _regular), 18); // magnifying-glass
  static const list =
      AppIconData(IconData(0xe2f2, fontFamily: _regular), 16); // list-bullets
  static const camera = AppIconData(IconData(0xe10e, fontFamily: _regular), 16);

  // Where else to find someone (profile and Settings).
  static const instagram =
      AppIconData(IconData(0xe2d0, fontFamily: _regular), 18); // instagram-logo
  static const linkedin =
      AppIconData(IconData(0xe2ee, fontFamily: _regular), 18); // linkedin-logo
  static const tiktok =
      AppIconData(IconData(0xeaf2, fontFamily: _regular), 18); // tiktok-logo
  static const xTwitter =
      AppIconData(IconData(0xe4bc, fontFamily: _regular), 18); // x-logo
  static const threads =
      AppIconData(IconData(0xed9e, fontFamily: _regular), 18); // threads-logo
  static const facebook =
      AppIconData(IconData(0xe226, fontFamily: _regular), 18); // facebook-logo
  static const link = AppIconData(IconData(0xe2e2, fontFamily: _regular), 18);
}

/// Draws an [AppIconData]. The colour matches the text beside it: navy on
/// white (the default), white on navy, navy on gold, muted when idle.
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.color});

  final AppIconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Icon(
      icon.icon,
      size: icon.size,
      color: color ?? AppColors.onSurface,
    );
  }
}
