import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// One icon exported from the Figma file, at the size it is used in the
/// design. [left]/[top]/[width]/[height] place the artwork inside its
/// [size] x [size] box exactly as Figma does.
class AppIconData {
  const AppIconData(
    this.name,
    this.size,
    this.left,
    this.top,
    this.width,
    this.height,
  );

  final String name;
  final double size;
  final double left;
  final double top;
  final double width;
  final double height;

  String get asset => 'assets/icons/$name.svg';
}

/// The icon set from the Figma file (assets/icons/*.svg, unmodified exports).
abstract final class AppIcons {
  static const pin14 = AppIconData('pin_14', 14, 1.33, 0.17, 11.3333, 13.6667);
  static const pin18 = AppIconData('pin_18', 18, 2.00, 0.50, 14, 17);
  static const pin20 = AppIconData('pin_20', 20, 2.33, 0.67, 15.3333, 18.6667);
  static const pin22 = AppIconData('pin_22', 22, 2.67, 0.83, 16.6667, 20.3333);
  static const map = AppIconData('map_20', 20, -0.17, 0.67, 20.3333, 18.6667);
  static const home = AppIconData('home_22', 22, 1.75, 0.83, 18.5, 20.3333);
  static const users22 = AppIconData('users_22', 22, -0.08, 1.75, 22.1667, 18.5);
  static const users18 = AppIconData('users_18', 18, -0.25, 1.25, 18.5, 15.5);
  static const plus = AppIconData('plus_24', 24, 4, 4, 16, 16);
  static const userPlus =
      AppIconData('userplus_22', 22, 0.83, 1.75, 20.3333, 18.5);
  static const user = AppIconData('user_22', 22, 2.67, 1.75, 16.6667, 18.5);
  static const chevronLeft = AppIconData('chevron_left_24', 24, 8, 5, 8, 14);
  static const clock = AppIconData('clock_18', 18, 0.5, 0.5, 17, 17);
  static const dollar = AppIconData('dollar_18', 18, 3.5, -0.25, 11, 18.5);
  static const check = AppIconData('check_14', 14, 1.33, 2.5, 11.3333, 8.41667);
  static const repeat = AppIconData('repeat_16', 16, 1, -0.33, 14, 16.6667);
  static const search = AppIconData('search_18', 18, 1.25, 1.25, 15.5, 15.5);
  static const list = AppIconData('list_16', 16, 1, 3, 14, 10);

  /// Not in the Figma file (it has no notifications screen). Drawn to match
  /// the others: the same line-icon family, 2 px strokes, navy.
  static const bell = AppIconData('bell_20', 20, 0, 0, 20, 20);
}

/// Draws an [AppIconData]. Leave [color] null to keep the color the icon has
/// in Figma; pass one to recolor it (e.g. the active bottom-nav item).
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.color});

  final AppIconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: icon.size,
      height: icon.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: icon.left,
            top: icon.top,
            width: icon.width,
            height: icon.height,
            child: SvgPicture.asset(
              icon.asset,
              fit: BoxFit.fill,
              colorFilter: color == null
                  ? null
                  : ColorFilter.mode(color!, BlendMode.srcIn),
            ),
          ),
        ],
      ),
    );
  }
}
