import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The two-way switch from the feed (Explore / Friends & Groups) and the
/// profile (Hosted / Joined): a white track with a navy pill on the active
/// side.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.verticalPadding = 10,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: stampDecoration(radius: 12, shadow: AppShadows.sm),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: EdgeInsets.symmetric(vertical: verticalPadding),
                  decoration: BoxDecoration(
                    color: i == selected
                        ? AppColors.secondary
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    AppText.caps(labels[i]),
                    semanticsLabel: labels[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.chip.copyWith(
                      color: i == selected
                          ? AppColors.onSecondary
                          : AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
