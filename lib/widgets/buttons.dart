import 'package:material_ui/material_ui.dart';

import '../theme.dart';

enum _Kind { primary, secondary, danger, smallPrimary, smallSecondary }

/// The five Figma button components:
/// Button/Primary, Button/Secondary, Button/Danger,
/// Button/Small Primary and Button/Small Secondary.
class AppButton extends StatelessWidget {
  const AppButton.primary(this.label, {super.key, this.onPressed, this.expand = true})
      : _kind = _Kind.primary;
  const AppButton.secondary(this.label, {super.key, this.onPressed, this.expand = true})
      : _kind = _Kind.secondary;
  const AppButton.danger(this.label, {super.key, this.onPressed, this.expand = true})
      : _kind = _Kind.danger;
  const AppButton.smallPrimary(this.label, {super.key, this.onPressed, this.expand = false})
      : _kind = _Kind.smallPrimary;
  const AppButton.smallSecondary(this.label, {super.key, this.onPressed, this.expand = false})
      : _kind = _Kind.smallSecondary;

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;

  /// Fill the available width.
  final bool expand;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    final small = _kind == _Kind.smallPrimary || _kind == _Kind.smallSecondary;
    final filled = _kind == _Kind.primary || _kind == _Kind.smallPrimary;
    final background = filled ? AppColors.gold : AppColors.surface;
    final borderColor = switch (_kind) {
      _Kind.primary || _Kind.smallPrimary => AppColors.gold,
      _Kind.danger => AppColors.danger,
      _ => AppColors.border,
    };
    final textColor = switch (_kind) {
      _Kind.danger => AppColors.danger,
      _Kind.smallSecondary => AppColors.textPrimary,
      _ => AppColors.navy,
    };
    final radius = BorderRadius.circular(small ? 10 : 12);

    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Container(
            // Full width when expanded; never taller than the label needs.
            width: expand ? double.infinity : null,
            padding: small
                ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: (small ? AppText.smallStrong : AppText.button)
                  .copyWith(color: textColor),
            ),
          ),
        ),
      ),
    );
  }
}

/// Plain text action used in top bars ("Cancel", "Share", "Leave", "Report").
class TextAction extends StatelessWidget {
  const TextAction(this.label, {super.key, required this.onPressed, this.style});

  final String label;
  final VoidCallback onPressed;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(label, style: style ?? AppText.link),
      ),
    );
  }
}
