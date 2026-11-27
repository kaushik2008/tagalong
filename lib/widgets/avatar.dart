import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Figma Avatar: initials on a pale tile with a navy outline.
///
/// Avatars are rounded squares. The only round one is the big avatar at the
/// top of a profile, which passes [radius] as half its size.
class Avatar extends StatelessWidget {
  const Avatar(this.initials, {super.key, this.size = 32, this.radius});

  final String initials;
  final double size;

  /// Corner rounding. By default 8 for small avatars and 12 for larger ones.
  final double? radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.avatarFill,
        borderRadius: BorderRadius.circular(radius ?? (size >= 48 ? 12 : 8)),
        border: appBorder,
      ),
      child: Text(
        initials,
        style: AppText.smallStrong.copyWith(
          fontSize: size >= 80 ? 28 : 12,
          fontWeight: FontWeight.w700,
          color: AppColors.secondary,
        ),
      ),
    );
  }
}

/// Overlapping row of avatars (outing cards, who's going, group members).
class AvatarStack extends StatelessWidget {
  const AvatarStack(this.initials, {super.key, this.size = 32, this.overlap = 8});

  final List<String> initials;
  final double size;
  final double overlap;

  @override
  Widget build(BuildContext context) {
    if (initials.isEmpty) return const SizedBox.shrink();
    final step = size - overlap;
    return SizedBox(
      width: size + step * (initials.length - 1),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < initials.length; i++)
            Positioned(
              left: step * i,
              child: Avatar(initials[i], size: size),
            ),
        ],
      ),
    );
  }
}
