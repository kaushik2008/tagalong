import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'app_icon.dart';
import 'stamp.dart';

enum _Kind { primary, secondary, danger, smallPrimary, smallSecondary }

/// The five Figma button components:
/// Button/Primary, Button/Secondary, Button/Danger,
/// Button/Small Primary and Button/Small Secondary.
///
/// Labels are shown in uppercase; write them in normal case.
/// Use one gold primary button per screen.
class AppButton extends StatelessWidget {
  const AppButton.primary(this.label, {super.key, this.onPressed, this.expand = true})
      : _kind = _Kind.primary,
        tall = false;
  const AppButton.secondary(this.label, {super.key, this.onPressed, this.expand = true})
      : _kind = _Kind.secondary,
        tall = false;
  const AppButton.danger(this.label, {super.key, this.onPressed, this.expand = true})
      : _kind = _Kind.danger,
        tall = false;
  const AppButton.smallPrimary(this.label,
      {super.key, this.onPressed, this.expand = false, this.tall = false})
      : _kind = _Kind.smallPrimary;
  const AppButton.smallSecondary(this.label,
      {super.key, this.onPressed, this.expand = false, this.tall = false})
      : _kind = _Kind.smallSecondary;

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;

  /// Fill the available width.
  final bool expand;

  /// A small button made 44 px tall, the least a finger needs. (The big
  /// buttons are taller than that already.)
  final bool tall;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    final small = _kind == _Kind.smallPrimary || _kind == _Kind.smallSecondary;
    final gold = _kind == _Kind.primary || _kind == _Kind.smallPrimary;
    // Text on gold is always navy, never white.
    final ink = _kind == _Kind.danger ? AppColors.error : AppColors.onPrimary;

    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: Stamp(
        onTap: onPressed,
        color: gold ? AppColors.primary : AppColors.surface,
        pressedColor: gold ? AppColors.primaryPressed : null,
        radius: small ? 10 : 12,
        // Only the big gold button gets the deeper shadow.
        depth: _kind == _Kind.primary ? 4 : 2,
        width: expand ? double.infinity : null,
        padding: small
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: _tallEnough(
          Text(
            AppText.caps(label),
            semanticsLabel: label,
            maxLines: 1,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: (small ? AppText.chip : AppText.button).copyWith(color: ink),
          ),
        ),
      ),
    );
  }

  /// With [tall], the label sits in the middle of a 24 px line: with the
  /// button's 8 px padding and 2 px border above and below, 44 px in all.
  Widget _tallEnough(Widget text) => !tall
      ? text
      : SizedBox(height: 24, child: Center(widthFactor: 1, child: text));
}

/// A square button holding just an icon (the map and bell on the feed).
class IconStampButton extends StatelessWidget {
  const IconStampButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.showDot = false,
  });

  final AppIconData icon;

  /// Read out by screen readers; the button has no text of its own.
  final String label;
  final VoidCallback onPressed;

  /// A gold dot in the corner: there is something new.
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Stamp(
      onTap: onPressed,
      semanticLabel: label,
      radius: 12,
      depth: 2,
      width: 44,
      height: 44,
      alignment: Alignment.center,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AppIcon(icon),
          if (showDot)
            Positioned(
              top: -5,
              right: -6,
              child: Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: appBorder,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Plain text action used in top bars ("Cancel", "Share", "Leave", "Report").
/// Shown as an uppercase label unless given a [style] of its own.
class TextAction extends StatelessWidget {
  const TextAction(this.label, {super.key, required this.onPressed, this.style});

  final String label;
  final VoidCallback onPressed;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          style == null ? AppText.caps(label) : label,
          semanticsLabel: label,
          style: style ?? AppText.link,
        ),
      ),
    );
  }
}
