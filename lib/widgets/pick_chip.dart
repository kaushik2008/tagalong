import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Figma Chip/Default and Chip/Selected.
class PickChip extends StatelessWidget {
  const PickChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.gold : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? AppColors.gold : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: AppText.chip.copyWith(
              color: selected ? AppColors.navy : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// One horizontally scrolling line of chips (feed and map filters).
/// Scrolls edge to edge while lining up with the 20 px page margin.
class ChipScroller extends StatelessWidget {
  const ChipScroller({super.key, required this.children, this.inset = 20});

  final List<Widget> children;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Figma Category Tag.
class CategoryTag extends StatelessWidget {
  const CategoryTag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: const ShapeDecoration(
        color: AppColors.goldTint,
        shape: StadiumBorder(),
      ),
      child: Text(label, style: AppText.tag),
    );
  }
}
