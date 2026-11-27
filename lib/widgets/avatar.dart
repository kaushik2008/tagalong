import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Figma Avatar: initials on a tinted tile with a surface-colored ring.
class Avatar extends StatelessWidget {
  const Avatar(this.initials, {super.key, this.size = 32, this.radius = 16});

  final String initials;
  final double size;

  /// 16 in lists and stacks, half the size for the round profile avatar.
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.navyTint,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.surface, width: 2),
      ),
      child: Text(
        initials,
        style: AppText.tag.copyWith(fontSize: size >= 80 ? 28 : 12),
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
